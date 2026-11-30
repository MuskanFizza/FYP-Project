from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app.security import CurrentUser, current_user as get_current_user
from app.services.llm import chat_json, chat_text
from app.services.material_pipeline import FLASHCARD_CATEGORIES, ensure_material_resources
from database import get_db, row_to_dict, rows_to_dicts
from routers.materials import (
    _authorize_material_access,
    _resolve_material_topic_id,
    get_chroma,
    get_embedder,
)

router = APIRouter(prefix="/ai", tags=["AI Study"])
practice_history_router = APIRouter(tags=["AI Study"])


def _practice_material_context(db, material_id: int) -> tuple[dict, list[dict]]:
    cur = db.cursor()
    cur.execute(
        """
        SELECT m.material_id, m.title, m.uploaded_by, m.week_no,
               c.course_id, c.course_code, oc.session_id
        FROM materials m
        JOIN allocations a ON a.allocation_id = m.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        WHERE m.material_id = ?
        """,
        (material_id,),
    )
    material = row_to_dict(cur)
    if not material:
        raise HTTPException(status_code=404, detail="Material not found.")
    cur.execute(
        """
        SELECT TOP 4 chunk_id, chunk_index, chunk_text, page_number,
                     section_heading, topic_id
        FROM document_chunks
        WHERE material_id = ?
        ORDER BY chunk_index
        """,
        (material_id,),
    )
    chunks = rows_to_dicts(cur)
    if not chunks:
        raise HTTPException(status_code=409, detail="This material has no indexed text to study.")
    fallback_topic_id = None
    for chunk in chunks:
        if not chunk.get("topic_id"):
            if fallback_topic_id is None:
                fallback_topic_id = _resolve_material_topic_id(db, material_id)
            chunk["topic_id"] = fallback_topic_id
            cur.execute(
                "UPDATE document_chunks SET topic_id = ? WHERE chunk_id = ?",
                (fallback_topic_id, chunk["chunk_id"]),
            )
    if any(not chunk.get("topic_id") for chunk in chunks):
        raise HTTPException(status_code=409, detail="This material is missing a valid study topic.")
    db.commit()
    return material, chunks


def _practice_context(material: dict, chunks: list[dict]) -> str:
    parts = []
    remaining = 2000
    for index, chunk in enumerate(chunks[:4]):
        text = str(chunk.get("chunk_text") or "").strip()
        if not text or remaining <= 0:
            continue
        part = (
            f"[chunk_index={index}, page={chunk.get('page_number') or 1}, "
            f"section={chunk.get('section_heading') or 'General Section'}] {text}"
        )
        part = part[:remaining]
        parts.append(part)
        remaining -= len(part)
    return f"Material: {material.get('title') or 'Study material'}\n" + "\n".join(parts)


def _chat_practice_json(prompt: str) -> dict:
    response = chat_json(
        "You create accurate study resources from lecture notes. Return valid JSON only.",
        prompt,
        keep_alive="10m",
        num_ctx=1536,
        num_predict=550,
        retries=1,
    )
    if not isinstance(response, dict):
        raise HTTPException(status_code=502, detail="The AI returned an invalid study resource.")
    return response


def _fetch_flashcards(db, material_id: int, categories: list[str] | None = None) -> list[dict]:
    cur = db.cursor()
    query = """
        SELECT f.flashcard_id, f.course_id, COALESCE(f.topic_id, dc.topic_id) AS topic_id,
               COALESCE(t.topic_name, '') AS topic_name, f.chunk_id,
               COALESCE(dc.page_number, 1) AS page_number,
               COALESCE(f.text_statement, '') AS front,
               COALESCE(f.answer, '') AS back,
               COALESCE(f.category, 'Core concepts and definitions') AS category,
               f.created_at
        FROM flashcards f
        JOIN document_chunks dc ON dc.chunk_id = f.chunk_id
        LEFT JOIN topics t ON t.topic_id = COALESCE(f.topic_id, dc.topic_id)
        WHERE dc.material_id = ?
    """
    params: list[object] = [material_id]
    if categories:
        query += " AND f.category IN ({})".format(",".join("?" for _ in categories))
        params.extend(categories)
    query += " ORDER BY f.flashcard_id DESC"
    cur.execute(query, params)
    return rows_to_dicts(cur)


def _ensure_resources(
    db,
    material_id: int,
    user_id: int | None = None,
    card_count: int = 6,
    flashcard_categories: list[str] | None = None,
):
    try:
        ensure_material_resources(
            db,
            material_id,
            summary_user_id=user_id,
            flashcard_count=card_count,
            flashcard_categories=flashcard_categories,
        )
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=503,
            detail="Study resources are not ready yet. Please try again later.",
        ) from exc


def _get_quiz(
    db,
    material_id: int,
    quiz_type: str | None = None,
    difficulty_level: str | None = None,
    num_questions: int | None = None,
) -> dict | None:
    cur = db.cursor()
    query = """
    SELECT TOP 1 quiz_id, material_id, course_code, COALESCE(title, '') AS title,
           COALESCE(total_questions, 0) AS total_questions,
           COALESCE(difficulty_level, 'Mixed') AS difficulty_level,
           COALESCE(quiz_type, 'mcq') AS quiz_type, created_at
        FROM quizzes WHERE material_id = ?
    """
    params: list[object] = [material_id]
    if quiz_type is not None:
        query += " AND quiz_type = ?"
        params.append(quiz_type)
    if difficulty_level is not None:
        query += " AND difficulty_level = ?"
        params.append(difficulty_level)
    if num_questions is not None:
        query += " AND total_questions = ?"
        params.append(num_questions)
    query += " ORDER BY created_at DESC, quiz_id DESC"
    cur.execute(query, params)
    quiz = row_to_dict(cur)
    if not quiz:
        return None
    cur.execute(
        """
        SELECT question_id, COALESCE(question_text, '') AS question_text
        FROM quiz_questions WHERE quiz_id = ? ORDER BY question_id
        """,
        (quiz["quiz_id"],),
    )
    questions = rows_to_dicts(cur)
    for question in questions:
        cur.execute(
            """
            SELECT option_id, COALESCE(option_text, '') AS option_text,
                   COALESCE(is_correct, 0) AS is_correct
            FROM quiz_options WHERE question_id = ? ORDER BY option_id
            """,
            (question["question_id"],),
        )
        question["options"] = rows_to_dicts(cur)
    quiz["questions"] = questions
    return quiz


def _get_taught_topic_ids(db, allocation_id: int) -> list[int]:
    cur = db.cursor()
    cur.execute(
        "SELECT topic_id FROM covered_topics WHERE allocation_id = ? AND is_taught = 1",
        (allocation_id,),
    )
    return [int(row[0]) for row in cur.fetchall()]


def _authorize_chat_allocation(db, allocation_id: int, user: CurrentUser) -> list[int]:
    cur = db.cursor()
    cur.execute(
        """
        SELECT oc.course_id, oc.session_id,
               CASE WHEN EXISTS (
                   SELECT 1
                   FROM enrollments e
                   JOIN allocations ea ON ea.allocation_id = e.allocation_id
                   JOIN offered_courses eco ON eco.offered_id = ea.offered_id
                   WHERE e.student_id = ?
                     AND eco.course_id = oc.course_id
                     AND eco.session_id = oc.session_id
               ) THEN 1 ELSE 0 END AS student_enrolled,
               CASE WHEN a.teacher_id = ? THEN 1 ELSE 0 END AS allocated_teacher,
               CASE WHEN EXISTS (
                   SELECT 1
                   FROM allocations ta
                   JOIN offered_courses tco ON tco.offered_id = ta.offered_id
                   WHERE ta.teacher_id = ?
                     AND tco.course_id = oc.course_id
                     AND tco.session_id = oc.session_id
               ) THEN 1 ELSE 0 END AS course_teacher,
               CASE WHEN EXISTS (
                   SELECT 1 FROM materials own
                   WHERE own.allocation_id = a.allocation_id AND own.uploaded_by = ?
               ) THEN 1 ELSE 0 END AS owns_material
        FROM allocations a
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        WHERE a.allocation_id = ?
        """,
        (user.id, user.id, user.id, user.id, allocation_id),
    )
    allocation = row_to_dict(cur)
    if not allocation:
        raise HTTPException(status_code=404, detail="Course allocation not found.")

    role = user.role.lower()
    is_admin = role == "admin"
    is_allocated_teacher = role == "teacher" and bool(allocation["allocated_teacher"])
    is_course_teacher = role == "teacher" and bool(allocation["course_teacher"])
    is_student = role == "student" and bool(allocation["student_enrolled"])
    if not (is_admin or is_allocated_teacher or is_course_teacher or is_student or bool(allocation["owns_material"])):
        raise HTTPException(status_code=403, detail="You don't have permission to access this course.")

    can_read_all = is_admin or is_allocated_teacher
    can_read_public = is_admin or is_course_teacher or is_student
    cur.execute(
        """
        SELECT material_id
        FROM materials
        WHERE allocation_id = ?
          AND (? = 1 OR uploaded_by = ? OR (visibility = 'public' AND ? = 1))
        """,
        (allocation_id, int(can_read_all), user.id, int(can_read_public)),
    )
    return [int(row[0]) for row in cur.fetchall()]


class ChatRequest(BaseModel):
    user_id: int
    allocation_id: int
    question: str = Field(..., min_length=1, max_length=4000)
    material_id: int | None = None


@router.post("/chat")
def ai_tutor_chat(
    payload: ChatRequest,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if payload.user_id != user.id:
        raise HTTPException(status_code=403, detail="You can only chat using your own account.")
    accessible_material_ids = _authorize_chat_allocation(db, payload.allocation_id, user)
    if payload.material_id is not None:
        material = _authorize_material_access(db, payload.material_id, user)
        if int(material["allocation_id"]) != payload.allocation_id:
            raise HTTPException(status_code=400, detail="The selected material is not part of this course.")
        accessible_material_ids = [payload.material_id]
    if not accessible_material_ids:
        return {
            "answer": "I couldn't find relevant notes within the topics your teacher has covered so far.",
            "sources": [],
        }

    taught_ids = _get_taught_topic_ids(db, payload.allocation_id)
    if not taught_ids:
        return {
            "answer": "Your teacher has not marked any topics as taught for this section yet.",
            "sources": [],
        }

    where_filter = {
        "$and": [
            {"allocation_id": payload.allocation_id},
            {"topic_id": {"$in": taught_ids}},
            {"material_id": {"$in": accessible_material_ids}},
        ]
    }

    query_embedding = get_embedder().encode(payload.question).tolist()
    results = get_chroma().query(
        query_embeddings=[query_embedding],
        n_results=4,
        where=where_filter,
    )
    documents = results.get("documents", [[]])[0]
    metadatas = results.get("metadatas", [[]])[0]
    if not documents:
        return {
            "answer": "I couldn't find relevant notes within the topics your teacher has covered so far.",
            "sources": [],
        }

    context = []
    sources = []
    for document, metadata in zip(documents, metadatas):
        page = metadata.get("page_number", 1)
        context.append(f"[Material #{metadata.get('material_id')}, Page {page}]: {document}")
        sources.append(
            {
                "material_id": metadata.get("material_id"),
                "page_number": page,
                "chunk_id": metadata.get("chunk_id"),
            }
        )
    answer = chat_text(
        "You are CurioCortex, an academic AI tutor. Answer only from the provided lecture excerpts. "
        "Cite page numbers like (Page X). If the answer is not in the excerpts, say so.",
        f"Lecture context:\n{chr(10).join(context)}\n\nStudent question: {payload.question}",
    )
    cur = db.cursor()
    top = metadatas[0]
    cur.execute(
        """
        INSERT INTO chat_history
            (user_id, material_id, source_chunk_id, citation_page, user_message, ai_response)
        VALUES (?, ?, ?, ?, ?, ?)
        """,
        (
            payload.user_id,
            top.get("material_id"),
            top.get("chunk_id"),
            top.get("page_number"),
            payload.question,
            answer,
        ),
    )
    db.commit()
    return {"answer": answer, "sources": sources}


class SummaryRequest(BaseModel):
    user_id: int
    material_id: int
    length_mode: str = "short"
    force_regenerate: bool = False


@router.post("/summary")
def generate_summary(
    payload: SummaryRequest,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if payload.user_id != user.id:
        raise HTTPException(status_code=403, detail="You can only generate summaries for your own account.")
    _authorize_material_access(db, payload.material_id, user)
    if payload.length_mode not in ("short", "detailed"):
        raise HTTPException(status_code=400, detail="Summary type must be 'short' or 'detailed'.")
    cur = db.cursor()
    if not payload.force_regenerate:
        cur.execute(
            """
            SELECT TOP 1 summary_id, user_id, material_id, summary_type, content
            FROM summaries
            WHERE material_id = ? AND summary_type = ?
            ORDER BY CASE WHEN user_id = ? THEN 0 ELSE 1 END,
                     generated_at DESC, summary_id DESC
            """,
            (payload.material_id, payload.length_mode, user.id),
        )
        cached = row_to_dict(cur)
        if cached and cached.get("content"):
            return {
                **cached,
                "length_mode": cached.get("summary_type") or payload.length_mode,
                "summary_type": cached.get("summary_type") or payload.length_mode,
                "content": cached.get("content") or "",
                "from_cache": True,
            }

    material, chunks = _practice_material_context(db, payload.material_id)
    prompt = (
        f"Write a {payload.length_mode} study summary using only the notes below. "
        'Return exactly {"summary":"..."} as JSON. Keep it clear and factually grounded.\n'
        f"{_practice_context(material, chunks)}"
    )
    response = _chat_practice_json(prompt)
    content = response.get("summary")
    if not isinstance(content, str) or not content.strip():
        raise HTTPException(status_code=502, detail="The AI did not return a usable summary.")
    cur.execute(
        """
        INSERT INTO summaries (user_id, material_id, summary_type, content)
        OUTPUT INSERTED.summary_id
        VALUES (?, ?, ?, ?)
        """,
        (user.id, payload.material_id, payload.length_mode, content.strip()),
    )
    summary_id = int(cur.fetchone()[0])
    db.commit()
    return {
        "summary_id": summary_id,
        "user_id": user.id,
        "material_id": payload.material_id,
        "length_mode": payload.length_mode,
        "summary_type": payload.length_mode,
        "content": content.strip(),
        "from_cache": False,
    }


class FlashcardRequest(BaseModel):
    material_id: int
    user_id: int | None = None
    count: int = Field(default=6, ge=1, le=50)
    categories: list[str] = Field(default_factory=list)
    force_regenerate: bool = False


@router.post("/flashcards")
def generate_flashcards(
    payload: FlashcardRequest,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if payload.user_id is not None and payload.user_id != user.id:
        raise HTTPException(status_code=403, detail="You can only generate flashcards for your own account.")
    _authorize_material_access(db, payload.material_id, user)
    requested_categories = payload.categories
    categories = requested_categories or list(FLASHCARD_CATEGORIES)
    if any(category not in FLASHCARD_CATEGORIES for category in categories):
        raise HTTPException(status_code=400, detail="Choose valid flashcard categories.")
    if len(set(categories)) != len(categories):
        raise HTTPException(status_code=400, detail="Flashcard categories must not be repeated.")
    if not payload.force_regenerate:
        cached = _fetch_flashcards(db, payload.material_id, requested_categories or None)
        if cached:
            return {
                "material_id": payload.material_id,
                "flashcards": cached[:payload.count],
                "from_cache": True,
            }

    material, chunks = _practice_material_context(db, payload.material_id)
    prompt = (
        f"Create exactly {payload.count} flashcards using only these notes. "
        f"Use only these categories: {categories}. For each card return front, back, "
        "category, and chunk_index (0-based source chunk). Return JSON exactly as "
        '{"flashcards":[{"front":"...","back":"...","category":"...","chunk_index":0}]}.\n'
        f"{_practice_context(material, chunks)}"
    )
    response = _chat_practice_json(prompt)
    cards = response.get("flashcards")
    if not isinstance(cards, list) or len(cards) != payload.count:
        raise HTTPException(status_code=502, detail="The AI returned an unexpected number of flashcards.")
    cur = db.cursor()
    inserted_ids = []
    for card in cards:
        if not isinstance(card, dict):
            raise HTTPException(status_code=502, detail="The AI returned an invalid flashcard.")
        front = card.get("front")
        back = card.get("back")
        category = card.get("category")
        chunk_index = card.get("chunk_index")
        if (
            not isinstance(front, str)
            or not front.strip()
            or not isinstance(back, str)
            or not back.strip()
            or category not in categories
            or isinstance(chunk_index, bool)
            or not isinstance(chunk_index, int)
            or not 0 <= chunk_index < len(chunks)
        ):
            raise HTTPException(status_code=502, detail="The AI returned an invalid flashcard.")
        chunk = chunks[chunk_index]
        cur.execute(
            """
            INSERT INTO flashcards (
                course_id, topic_id, chunk_id, text_statement, answer, category
            )
            OUTPUT INSERTED.flashcard_id
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (
                material["course_id"],
                chunk["topic_id"],
                chunk["chunk_id"],
                front.strip(),
                back.strip(),
                category,
            ),
        )
        inserted_ids.append(int(cur.fetchone()[0]))
    db.commit()
    placeholders = ",".join("?" for _ in inserted_ids)
    cur.execute(
        f"""
        SELECT f.flashcard_id, f.course_id, f.topic_id, COALESCE(t.topic_name, '') AS topic_name,
               f.chunk_id, COALESCE(dc.page_number, 1) AS page_number,
               COALESCE(f.text_statement, '') AS front, COALESCE(f.answer, '') AS back,
               COALESCE(f.category, 'Core concepts and definitions') AS category, f.created_at
        FROM flashcards f
        JOIN document_chunks dc ON dc.chunk_id = f.chunk_id
        LEFT JOIN topics t ON t.topic_id = f.topic_id
        WHERE f.flashcard_id IN ({placeholders})
        ORDER BY f.flashcard_id
        """,
        inserted_ids,
    )
    return {
        "material_id": payload.material_id,
        "flashcards": rows_to_dicts(cur),
        "from_cache": False,
    }


class GenerateQuizRequest(BaseModel):
    material_id: int
    user_id: int | None = None
    title: str = "Practice Quiz"
    num_questions: int = Field(default=5, ge=1, le=30)
    quiz_type: str = "adaptive"
    difficulty_level: str = "Mixed"
    force_regenerate: bool = False


@router.post("/quiz/generate")
def generate_quiz(
    payload: GenerateQuizRequest,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if payload.user_id is not None and payload.user_id != user.id:
        raise HTTPException(status_code=403, detail="You can only generate quizzes for your own account.")
    _authorize_material_access(db, payload.material_id, user)
    quiz_type = payload.quiz_type.strip().lower()
    difficulty_key = payload.difficulty_level.strip().lower()
    difficulty_levels = {
        "easy": "Easy",
        "medium": "Medium",
        "hard": "Hard",
        "challenging": "Hard",
        "mixed": "Mixed",
    }
    if quiz_type not in ("adaptive", "random", "topic", "mcq", "true_false", "mixed"):
        raise HTTPException(status_code=400, detail="Choose a valid quiz type.")
    if difficulty_key not in difficulty_levels:
        raise HTTPException(status_code=400, detail="Choose a valid quiz difficulty.")
    difficulty_level = difficulty_levels[difficulty_key]
    if not payload.force_regenerate:
        cached = _get_quiz(db, payload.material_id, quiz_type, difficulty_level)
        if cached:
            return {**cached, "from_cache": True}

    material, chunks = _practice_material_context(db, payload.material_id)
    option_rule = (
        "Each question must have exactly two options named True and False."
        if quiz_type == "true_false"
        else "Use a mix of two-option True/False and four-option multiple-choice questions."
        if quiz_type == "mixed"
        else "Each question must have exactly four multiple-choice options."
    )
    example_options = (
        '[{"text":"True","is_correct":true},{"text":"False","is_correct":false}]'
        if quiz_type == "true_false"
        else '[{"text":"...","is_correct":true},{"text":"...","is_correct":false},'
        '{"text":"...","is_correct":false},{"text":"...","is_correct":false}]'
    )
    prompt = (
        f"Create exactly {payload.num_questions} {quiz_type} quiz questions at "
        f"{difficulty_level} difficulty using only these notes. {option_rule} "
        'Each question must have exactly one correct option. Return JSON exactly as '
        f'{{"questions":[{{"question":"...","options":{example_options}}}]}}.\n'
        f"{_practice_context(material, chunks)}"
    )
    response = _chat_practice_json(prompt)
    questions = response.get("questions")
    if not isinstance(questions, list) or len(questions) != payload.num_questions:
        raise HTTPException(status_code=502, detail="The AI returned an unexpected number of quiz questions.")
    normalized_questions = []
    option_counts = set()
    for question in questions:
        options = question.get("options") if isinstance(question, dict) else None
        expected_lengths = (2,) if quiz_type == "true_false" else (2, 4) if quiz_type == "mixed" else (4,)
        if (
            not isinstance(question, dict)
            or not isinstance(question.get("question"), str)
            or not question["question"].strip()
            or not isinstance(options, list)
            or len(options) not in expected_lengths
        ):
            raise HTTPException(status_code=502, detail="The AI returned an invalid quiz question.")
        if any(
            not isinstance(option, dict)
            or not isinstance(option.get("text"), str)
            or not option["text"].strip()
            or not isinstance(option.get("is_correct"), bool)
            for option in options
        ) or sum(bool(option["is_correct"]) for option in options) != 1:
            raise HTTPException(status_code=502, detail="The AI returned invalid quiz options.")
        if len(options) == 2 and {
            option["text"].strip().casefold() for option in options
        } != {"true", "false"}:
            raise HTTPException(status_code=502, detail="Two-option questions must use True and False.")
        option_counts.add(len(options))
        normalized_questions.append(
            {
                "question": question["question"].strip(),
                "options": [
                    {"text": option["text"].strip(), "is_correct": option["is_correct"]}
                    for option in options
                ],
            }
        )
    if quiz_type == "mixed" and payload.num_questions > 1 and len(option_counts) < 2:
        raise HTTPException(status_code=502, detail="The AI did not return mixed question formats.")

    cur = db.cursor()
    cur.execute(
        """
        INSERT INTO quizzes (course_code, title, total_questions, difficulty_level, quiz_type, material_id)
        OUTPUT INSERTED.quiz_id
        VALUES (?, ?, ?, ?, ?, ?)
        """,
        (
            material["course_code"] or "",
            (payload.title.strip() or f"{material['title']} Practice Quiz")[:200],
            len(normalized_questions),
            difficulty_level,
            quiz_type,
            payload.material_id,
        ),
    )
    quiz_id = int(cur.fetchone()[0])
    for question in normalized_questions:
        cur.execute(
            """
            INSERT INTO quiz_questions (quiz_id, question_text)
            OUTPUT INSERTED.question_id
            VALUES (?, ?)
            """,
            (quiz_id, question["question"]),
        )
        question_id = int(cur.fetchone()[0])
        for option in question["options"]:
            cur.execute(
                "INSERT INTO quiz_options (question_id, option_text, is_correct) VALUES (?, ?, ?)",
                (question_id, option["text"], option["is_correct"]),
            )
    db.commit()
    quiz = _get_quiz(db, payload.material_id, quiz_type, difficulty_level)
    if not quiz:
        raise HTTPException(status_code=500, detail="The quiz was saved but could not be loaded.")
    return {**quiz, "from_cache": False}


class QuizAnswerItem(BaseModel):
    question_id: int
    selected_option_id: int


class SubmitQuizRequest(BaseModel):
    student_id: int
    quiz_id: int
    answers: list[QuizAnswerItem]
    time_taken_seconds: int | None = Field(default=None, ge=0)


@router.post("/quiz/submit")
def submit_quiz(
    payload: SubmitQuizRequest,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if user.role.lower() != "student" or payload.student_id != user.id:
        raise HTTPException(status_code=403, detail="You can only submit quizzes for your own student account.")
    cur = db.cursor()
    cur.execute("SELECT material_id FROM quizzes WHERE quiz_id = ?", (payload.quiz_id,))
    quiz = row_to_dict(cur)
    if not quiz:
        raise HTTPException(status_code=404, detail="Quiz not found.")
    if quiz["material_id"] is not None:
        _authorize_material_access(db, int(quiz["material_id"]), user)
    cur.execute(
        """
        INSERT INTO quiz_attempts (student_id, quiz_id, total_score, time_taken_seconds)
        OUTPUT INSERTED.attempt_id
        VALUES (?, ?, 0, ?)
        """,
        (payload.student_id, payload.quiz_id, payload.time_taken_seconds),
    )
    attempt_id = int(cur.fetchone()[0])
    correct_count = 0
    for answer in payload.answers:
        cur.execute(
            """
            INSERT INTO quiz_answers (attempt_id, question_id, selected_option_id)
            VALUES (?, ?, ?)
            """,
            (attempt_id, answer.question_id, answer.selected_option_id),
        )
        cur.execute("SELECT is_correct FROM quiz_options WHERE option_id = ?", (answer.selected_option_id,))
        row = cur.fetchone()
        if row and row[0]:
            correct_count += 1
    total = len(payload.answers)
    score = round(correct_count * 100 / total, 2) if total else 0
    cur.execute("UPDATE quiz_attempts SET total_score = ? WHERE attempt_id = ?", (score, attempt_id))
    db.commit()
    return {
        "attempt_id": attempt_id,
        "correct": correct_count,
        "total": total,
        "score_percentage": score,
        "time_taken_seconds": payload.time_taken_seconds,
    }


@router.get("/students/{student_id}/progress")
def get_student_progress(
    student_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if user.role.lower() != "student" or student_id != user.id:
        raise HTTPException(status_code=403, detail="You can only view your own student progress.")
    cur = db.cursor()
    cur.execute(
        """
        SELECT q.title, qa.total_score, qa.time_taken_seconds, qa.attempted_at
        FROM quiz_attempts qa
        JOIN quizzes q ON q.quiz_id = qa.quiz_id
        WHERE qa.student_id = ?
        ORDER BY qa.attempted_at DESC
        """,
        (student_id,),
    )
    attempts = rows_to_dicts(cur)
    average = (
        round(sum(float(attempt["total_score"]) for attempt in attempts) / len(attempts), 1)
        if attempts
        else 0
    )
    return {"average_score": average, "total_quizzes": len(attempts), "recent_attempts": attempts}


@practice_history_router.get("/students/{student_id}/practice-history")
def get_student_practice_history(
    student_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if user.role.lower() != "student" or student_id != user.id:
        raise HTTPException(status_code=403, detail="You can only view your own practice history.")

    cur = db.cursor()
    cur.execute(
        """
        SELECT m.material_id, m.title, m.file_type, m.visibility, m.processing_status,
               m.upload_date, a.allocation_id, c.course_code, c.course_name,
               s.summary_id, s.summary_type, s.content,
               q.quiz_id, q.title AS quiz_title, q.total_questions,
               q.quiz_type, q.difficulty_level, q.created_at AS quiz_created_at,
               t.topic_name
        FROM enrollments e
        JOIN allocations a ON a.allocation_id = e.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        JOIN materials m ON m.allocation_id = a.allocation_id
        LEFT JOIN summaries s
            ON s.material_id = m.material_id
           AND (s.user_id = ? OR s.user_id IS NULL)
        LEFT JOIN quizzes q ON q.material_id = m.material_id
        LEFT JOIN document_chunks dc ON dc.material_id = m.material_id
        LEFT JOIN topics t ON t.topic_id = dc.topic_id
        WHERE e.student_id = ?
          AND (m.uploaded_by = ? OR m.visibility = 'public')
        ORDER BY m.upload_date DESC, s.generated_at DESC, q.created_at DESC
        """,
        (student_id, student_id, student_id),
    )
    grouped_materials: dict[int, dict] = {}
    grouped_summaries: dict[int, dict[int, dict]] = {}
    grouped_quizzes: dict[int, dict[int, dict]] = {}
    for row in rows_to_dicts(cur):
        material_id = int(row["material_id"])
        material = grouped_materials.setdefault(
            material_id,
            {
                "material_id": material_id,
                "title": row["title"],
                "file_type": row["file_type"],
                "visibility": row["visibility"],
                "processing_status": row["processing_status"],
                "upload_date": row["upload_date"],
                "allocation_id": row["allocation_id"],
                "course_code": row["course_code"],
                "course_name": row["course_name"],
                "topic_names": [],
                "_topic_names": set(),
            },
        )
        topic_name = row.get("topic_name")
        if topic_name and topic_name not in material["_topic_names"]:
            material["_topic_names"].add(topic_name)
            material["topic_names"].append(topic_name)

        if row.get("summary_id") is not None:
            summaries = grouped_summaries.setdefault(material_id, {})
            summary_id = int(row["summary_id"])
            summaries.setdefault(
                summary_id,
                {
                    "summary_id": summary_id,
                    "summary_type": row["summary_type"],
                    "content": row["content"],
                    "type": "summary",
                    "material_id": material_id,
                    "title": row["title"],
                    "subtitle": f"{row['summary_type'] or 'Saved'} summary",
                    "overview": row["content"] or "",
                },
            )
        if row.get("quiz_id") is not None:
            quizzes = grouped_quizzes.setdefault(material_id, {})
            quiz_id = int(row["quiz_id"])
            quizzes.setdefault(
                quiz_id,
                {
                    "quiz_id": quiz_id,
                    "title": row["quiz_title"] or f"{row['title']} quiz",
                    "total_questions": row["total_questions"],
                    "quiz_type": row["quiz_type"],
                    "difficulty_level": row["difficulty_level"],
                    "created_at": row["quiz_created_at"],
                    "type": "quiz",
                    "material_id": material_id,
                    "subtitle": "Saved quiz",
                },
            )

    materials = []
    history = []
    for material_id, material in grouped_materials.items():
        material.pop("_topic_names", None)
        materials.append(material)
        history.extend(grouped_summaries.get(material_id, {}).values())
        history.extend(grouped_quizzes.get(material_id, {}).values())
    return {"materials": materials, "history": history}
