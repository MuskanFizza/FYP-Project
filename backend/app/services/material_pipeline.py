import logging
import re

from database import connect_db, row_to_dict, rows_to_dicts
from app.config import settings
from app.services.llm import chat_json

logger = logging.getLogger("curiocortex.materials")

FLASHCARD_CATEGORIES = (
    "Core concepts and definitions",
    "Formulas and notation",
    "Important examples",
    "Exam-focused facts",
    "Diagrams and processes",
)


def _clean_topic_name(value: str) -> str:
    return re.sub(r"\s+", " ", value).strip()


def _topic_key(value: str) -> str:
    return _clean_topic_name(value).casefold()


def _material_context(db, material_id: int) -> tuple[dict, list[dict]]:
    cur = db.cursor()
    cur.execute(
        """
        SELECT m.material_id, m.allocation_id, m.uploaded_by, m.title, m.file_url,
               m.file_type, m.visibility, m.week_no, c.course_id, c.course_code,
               oc.session_id
        FROM materials m
        LEFT JOIN allocations a ON a.allocation_id = m.allocation_id
        LEFT JOIN offered_courses oc ON oc.offered_id = a.offered_id
        LEFT JOIN courses c ON c.course_id = oc.course_id
        WHERE m.material_id = ?
        """,
        (material_id,),
    )
    material = row_to_dict(cur)
    if not material:
        raise ValueError(f"Material {material_id} no longer exists.")
    cur.execute(
        """
        SELECT chunk_id, chunk_index, chunk_text, page_number, section_heading, embedding_id
        FROM document_chunks
        WHERE material_id = ?
        ORDER BY chunk_index
        """,
        (material_id,),
    )
    chunks = rows_to_dicts(cur)
    if not chunks:
        raise ValueError("The material has no indexed text to generate study resources from.")
    if not material["course_id"] or not material["session_id"]:
        raise ValueError("The material is not linked to an academic course and session.")
    material["week_no"] = material.get("week_no") or 1
    return material, chunks


def _needs_generation(
    db,
    material: dict,
    summary_user_id: int | None,
    flashcard_count: int,
    quiz_count: int,
    flashcard_categories: list[str],
    quiz_type: str,
    difficulty_level: str,
) -> dict[str, bool]:
    cur = db.cursor()
    cur.execute(
        "SELECT COUNT(*) FROM document_chunks WHERE material_id = ? AND topic_id IS NULL",
        (material["material_id"],),
    )
    topics_missing = cur.fetchone()[0] > 0
    cur.execute("SELECT COUNT(*) FROM keypoints WHERE material_id = ?", (material["material_id"],))
    keypoints_missing = not cur.fetchone()[0]
    cur.execute(
        """
        SELECT COUNT(DISTINCT summary_type) FROM summaries
        WHERE material_id = ? AND (user_id = ? OR (user_id IS NULL AND ? IS NULL))
        """,
        (material["material_id"], summary_user_id, summary_user_id),
    )
    summaries_missing = cur.fetchone()[0] < 2
    cur.execute(
        """
        SELECT COUNT(*) FROM flashcards f
        JOIN document_chunks dc ON dc.chunk_id = f.chunk_id
        WHERE dc.material_id = ? AND f.category IN ({})
        """.format(",".join("?" for _ in flashcard_categories)),
        (material["material_id"], *flashcard_categories),
    )
    flashcards_missing = cur.fetchone()[0] < flashcard_count
    cur.execute(
        """
        SELECT COUNT(*) FROM quizzes
        WHERE material_id = ? AND quiz_type = ? AND difficulty_level = ?
          AND total_questions = ?
        """,
        (material["material_id"], quiz_type, difficulty_level, quiz_count),
    )
    quizzes_missing = not cur.fetchone()[0]
    return {
        "topics": topics_missing,
        "keypoints": keypoints_missing,
        "summaries": summaries_missing,
        "flashcards": flashcards_missing,
        "quizzes": quizzes_missing,
    }


def _generate_payload(
    material: dict,
    chunks: list[dict],
    flashcard_count: int,
    quiz_count: int,
    flashcard_categories: list[str],
    quiz_type: str,
    difficulty_level: str,
    topic_hints: list[str],
    needs: dict[str, bool],
) -> dict:
    max_chars = max(12000, min(settings.ollama_num_ctx * 3, 40000))
    selected_indexes = list(range(len(chunks)))
    if sum(len(chunk["chunk_text"]) for chunk in chunks) > max_chars:
        stride = max(1, (sum(len(chunk["chunk_text"]) for chunk in chunks) + max_chars - 1) // max_chars)
        selected_indexes = selected_indexes[::stride]
    context = "\n\n".join(
        f"[chunk_index={i}, page={chunks[i]['page_number'] or 'unknown'}, "
        f"section={chunks[i]['section_heading'] or 'unknown'}]\n{chunks[i]['chunk_text']}"
        for i in selected_indexes
    )
    system = "You are a careful university study-resource generator. Return valid JSON only."
    topic_summary_prompt = f"""
Using only the source material, return one compact JSON object with exactly:
{{"topics":[{{"name":"...","chunk_indexes":[0]}}],"keypoints":[{{"content":"...","topic":"...","chunk_index":0}}],"short_summary":"...","detailed_summary":"..."}}
Every source chunk should be assigned to one best topic. Each topic must reference source chunks.
Key points must use a topic name exactly as listed in topics. Do not invent facts.
Teacher topic guidance: {topic_hints}
Material: {material['title']}
Source:
{context}
"""
    topic_summary = chat_json(
        system,
        topic_summary_prompt,
    )
    if not isinstance(topic_summary, dict):
        raise ValueError("The AI returned an invalid topic and summary response.")
    topics = topic_summary.get("topics")
    topic_names_by_key = {}
    if isinstance(topics, list):
        for topic in topics:
            if isinstance(topic, dict) and isinstance(topic.get("name"), str):
                name = _clean_topic_name(topic["name"])[:200]
                if name:
                    topic_names_by_key.setdefault(_topic_key(name), name)
    topic_names = list(topic_names_by_key.values())
    if not topic_names:
        raise ValueError("The AI did not return any usable topics.")

    result = dict(topic_summary)
    if needs["flashcards"]:
        cards_prompt = f"""
Using only the source material, return one compact JSON object with exactly:
{{"flashcards":[{{"front":"...","back":"...","category":"...","topic":"...","chunk_index":0}}]}}
Return exactly {flashcard_count} flashcards.
Use only these topic names: {topic_names}
Every flashcard topic must match one listed name and link to a source chunk. Use only these categories: {flashcard_categories}
Do not invent facts.
Material: {material['title']}
Source:
{context}
"""
        cards = chat_json(system, cards_prompt)
        if not isinstance(cards, dict):
            raise ValueError("The AI returned an invalid flashcard response.")
        result["flashcards"] = cards.get("flashcards")
    if needs["quizzes"]:
        option_rule = (
            "Each question must have exactly two options: True and False, with exactly one correct option."
            if quiz_type == "true_false"
            else "Use exactly two or four options per question, with exactly one correct option. Include both formats."
            if quiz_type == "mixed"
            else "Each question must have exactly four options and exactly one correct option."
        )
        option_example = (
            '[{"text":"True","is_correct":true},{"text":"False","is_correct":false}]'
            if quiz_type == "true_false"
            else '[{"text":"...","is_correct":true},{"text":"...","is_correct":false},{"text":"...","is_correct":false},{"text":"...","is_correct":false}]'
        )
        quiz_prompt = f"""
Using only the source material, return one compact JSON object with exactly:
{{"quiz_questions":[{{"question":"...","options":{option_example}}}]}}
Return exactly {quiz_count} quiz questions. {option_rule}
Quiz type: {quiz_type}; difficulty: {difficulty_level}. Do not invent facts.
Material: {material['title']}
Source:
{context}
"""
        quiz = chat_json(system, quiz_prompt)
        if not isinstance(quiz, dict):
            raise ValueError("The AI returned an invalid quiz response.")
        result["quiz_questions"] = quiz.get("quiz_questions")
    return result


def _validate_payload(
    payload: dict,
    chunks: list[dict],
    flashcard_count: int,
    quiz_count: int,
    flashcard_categories: list[str],
    quiz_type: str,
    needs: dict[str, bool],
) -> tuple[list[dict], list[dict], list[dict], list[dict]]:
    topics = payload.get("topics")
    keypoints = payload.get("keypoints")
    flashcards = payload.get("flashcards")
    questions = payload.get("quiz_questions")
    if not isinstance(topics, list) or not topics or not isinstance(keypoints, list) or not keypoints:
        raise ValueError("The AI did not return all required study resources.")
    if needs["flashcards"] and (not isinstance(flashcards, list) or not flashcards):
        raise ValueError("The AI did not return any flashcards.")
    if needs["quizzes"] and (not isinstance(questions, list) or not questions):
        raise ValueError("The AI did not return any quiz questions.")

    def valid_index(value) -> int:
        if isinstance(value, bool) or not isinstance(value, int) or not 0 <= value < len(chunks):
            raise ValueError("The AI returned a study resource linked to an invalid source section.")
        return value

    topics_by_key: dict[str, dict] = {}
    for topic in topics:
        if not isinstance(topic, dict) or not isinstance(topic.get("name"), str):
            raise ValueError("The AI returned an invalid topic.")
        name = _clean_topic_name(topic["name"])[:200]
        indexes = topic.get("chunk_indexes")
        if not name or not isinstance(indexes, list) or not indexes:
            raise ValueError("The AI returned a topic without a source section.")
        key = _topic_key(name)
        if key not in topics_by_key:
            topics_by_key[key] = {"name": name, "chunk_indexes": []}
        topics_by_key[key]["chunk_indexes"].extend(valid_index(i) for i in indexes)

    cleaned_topics = list(topics_by_key.values())
    topic_names = set(topics_by_key)
    cleaned_keypoints = []
    for item in keypoints:
        if not isinstance(item, dict) or not isinstance(item.get("content"), str):
            raise ValueError("The AI returned an invalid key point.")
        index = valid_index(item.get("chunk_index"))
        topic_name = _topic_key(item.get("topic", ""))
        if topic_name not in topic_names:
            raise ValueError("The AI linked a key point to an unknown topic.")
        content = item["content"].strip()
        if content:
            cleaned_keypoints.append({"content": content, "topic": topic_name, "chunk_index": index})
    if not cleaned_keypoints:
        raise ValueError("The AI did not return any usable key points.")

    cleaned_cards = []
    for item in flashcards or []:
        if not isinstance(item, dict) or not isinstance(item.get("front"), str) or not isinstance(item.get("back"), str):
            raise ValueError("The AI returned an invalid flashcard.")
        index = valid_index(item.get("chunk_index"))
        topic_name = _topic_key(item.get("topic", ""))
        if topic_name not in topic_names:
            raise ValueError("The AI linked a flashcard to an unknown topic.")
        category = item.get("category")
        if category not in flashcard_categories:
            raise ValueError("The AI returned a flashcard with an unsupported category.")
        front, back = item["front"].strip(), item["back"].strip()
        if front and back:
            cleaned_cards.append(
                {
                    "front": front,
                    "back": back,
                    "category": category,
                    "topic": topic_name,
                    "chunk_index": index,
                }
            )
    if needs["flashcards"] and not cleaned_cards:
        raise ValueError("The AI did not return any usable flashcards.")
    if needs["flashcards"] and len(cleaned_cards) != flashcard_count:
        raise ValueError("The AI returned an unexpected number of flashcards.")

    cleaned_questions = []
    question_option_counts = set()
    expected_options = 2 if quiz_type == "true_false" else 4
    for question in questions or []:
        options = question.get("options") if isinstance(question, dict) else None
        valid_option_count = isinstance(options, list) and (
            len(options) == expected_options
            if quiz_type != "mixed"
            else len(options) in (2, 4)
        )
        if (
            not isinstance(question, dict)
            or not isinstance(question.get("question"), str)
            or not isinstance(options, list)
            or not valid_option_count
        ):
            raise ValueError("The AI returned an invalid quiz question.")
        if any(
            not isinstance(option, dict)
            or not isinstance(option.get("text"), str)
            or not isinstance(option.get("is_correct"), bool)
            or not option["text"].strip()
            for option in options
        ):
            raise ValueError("The AI returned invalid quiz options.")
        valid_options = [
            {"text": option["text"].strip(), "is_correct": option["is_correct"]}
            for option in options
        ]
        if len(valid_options) not in (2, 4) or sum(option["is_correct"] for option in valid_options) != 1:
            raise ValueError("The AI returned quiz options without exactly one correct answer.")
        question_option_counts.add(len(valid_options))
        question_text = question["question"].strip()
        if not question_text:
            raise ValueError("The AI returned an empty quiz question.")
        cleaned_questions.append({"question": question_text, "options": valid_options})
    if needs["quizzes"] and not cleaned_questions:
        raise ValueError("The AI did not return any usable quiz questions.")
    if needs["quizzes"] and len(cleaned_questions) != quiz_count:
        raise ValueError("The AI returned an unexpected number of quiz questions.")
    if needs["quizzes"] and quiz_type == "mixed" and quiz_count > 1 and len(question_option_counts) < 2:
        raise ValueError("The AI did not return a mix of two-option and four-option questions.")

    return cleaned_topics, cleaned_keypoints, cleaned_cards, cleaned_questions


def _get_or_create_topic(db, material: dict, name: str) -> int:
    cur = db.cursor()
    cur.execute(
        """
        SELECT topic_id, topic_name
        FROM topics WITH (UPDLOCK, HOLDLOCK)
        WHERE course_id = ? AND session_id = ?
        ORDER BY topic_id
        """,
        (material["course_id"], material["session_id"]),
    )
    key = _topic_key(name)
    for row in cur.fetchall():
        if _topic_key(row[1]) == key:
            return int(row[0])
    cur.execute(
        """
        INSERT INTO topics (course_id, session_id, parent_topic_id, week_no, topic_name)
        OUTPUT INSERTED.topic_id
        VALUES (?, ?, NULL, ?, ?)
        """,
        (material["course_id"], material["session_id"], material["week_no"], name[:200]),
    )
    return int(cur.fetchone()[0])


def _persist_resources(
    db,
    material: dict,
    chunks: list[dict],
    payload: dict,
    needs: dict[str, bool],
    summary_user_id: int | None,
    flashcard_count: int,
    quiz_count: int,
    quiz_title: str | None,
    flashcard_categories: list[str],
    quiz_type: str,
    difficulty_level: str,
) -> None:
    topics, keypoints, flashcards, questions = _validate_payload(
        payload,
        chunks,
        flashcard_count,
        quiz_count,
        flashcard_categories,
        quiz_type,
        needs,
    )
    topic_ids: dict[str, int] = {}
    chunk_topics: dict[int, int] = {}
    for topic in topics:
        key = _topic_key(topic["name"])
        topic_id = _get_or_create_topic(db, material, topic["name"])
        topic_ids[key] = topic_id
        for index in topic["chunk_indexes"]:
            chunk_topics.setdefault(index, topic_id)
    if not chunk_topics:
        raise ValueError("The AI did not associate topics with any source sections.")
    default_topic_id = next(iter(topic_ids.values()))
    for index in range(len(chunks)):
        chunk_topics.setdefault(index, default_topic_id)

    cur = db.cursor()
    _update_resource_topic_links(cur, material, chunks, chunk_topics)

    if needs["keypoints"]:
        for item in keypoints:
            index = item["chunk_index"]
            cur.execute(
                """
                INSERT INTO keypoints (material_id, topic_id, chunk_id, content)
                VALUES (?, ?, ?, ?)
                """,
                (
                    material["material_id"],
                    topic_ids[item["topic"]],
                    chunks[index]["chunk_id"],
                    item["content"],
                ),
            )

    if needs["summaries"]:
        for summary_type in ("short", "detailed"):
            content = payload.get(f"{summary_type}_summary")
            if not isinstance(content, str) or not content.strip():
                raise ValueError(f"The AI did not return a usable {summary_type} summary.")
            cur.execute(
                """
                IF NOT EXISTS (
                    SELECT 1 FROM summaries
                    WHERE material_id = ? AND summary_type = ?
                      AND ((user_id = ?) OR (user_id IS NULL AND ? IS NULL))
                )
                INSERT INTO summaries (user_id, material_id, summary_type, content)
                VALUES (?, ?, ?, ?)
                """,
                (
                    material["material_id"], summary_type, summary_user_id, summary_user_id,
                    summary_user_id, material["material_id"], summary_type, content.strip(),
                ),
            )

    if needs["flashcards"]:
        for card in flashcards:
            index = card["chunk_index"]
            cur.execute(
                """
                INSERT INTO flashcards (
                    course_id, topic_id, chunk_id, text_statement, answer, category
                )
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (
                    material["course_id"],
                    topic_ids[card["topic"]],
                    chunks[index]["chunk_id"],
                    card["front"],
                    card["back"],
                    card["category"],
                ),
            )

    if needs["quizzes"]:
        title = (quiz_title or f"{material['title']} - Practice Quiz")[:200]
        cur.execute(
            """
            INSERT INTO quizzes (course_code, title, total_questions, difficulty_level, quiz_type, material_id)
            OUTPUT INSERTED.quiz_id
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (
                material["course_code"],
                title,
                len(questions),
                difficulty_level,
                quiz_type,
                material["material_id"],
            ),
        )
        quiz_id = int(cur.fetchone()[0])
        for question in questions:
            cur.execute(
                "INSERT INTO quiz_questions (quiz_id, question_text) OUTPUT INSERTED.question_id VALUES (?, ?)",
                (quiz_id, question["question"]),
            )
            question_id = int(cur.fetchone()[0])
            for option in question["options"]:
                cur.execute(
                    "INSERT INTO quiz_options (question_id, option_text, is_correct) VALUES (?, ?, ?)",
                    (question_id, option["text"], option["is_correct"]),
                )

    db.commit()
    _update_vector_topics(chunks, chunk_topics, material["week_no"])


def _update_resource_topic_links(
    cur,
    material: dict,
    chunks: list[dict],
    chunk_topics: dict[int, int],
) -> None:
    for index, chunk in enumerate(chunks):
        cur.execute(
            "UPDATE document_chunks SET topic_id = ? WHERE chunk_id = ?",
            (chunk_topics[index], chunk["chunk_id"]),
        )
        cur.execute(
            "UPDATE keypoints SET topic_id = ? WHERE material_id = ? AND chunk_id = ?",
            (chunk_topics[index], material["material_id"], chunk["chunk_id"]),
        )
        cur.execute(
            "UPDATE flashcards SET topic_id = ? WHERE chunk_id = ?",
            (chunk_topics[index], chunk["chunk_id"]),
        )


def _update_vector_topics(chunks: list[dict], chunk_topics: dict[int, int], week_no: int) -> None:
    from routers.materials import get_chroma

    collection = get_chroma()
    ids = [chunk["embedding_id"] for chunk in chunks if chunk.get("embedding_id")]
    if not ids or len(ids) != len(chunks):
        raise RuntimeError("The indexed material has no vector identifiers.")
    existing = collection.get(ids=ids, include=["metadatas"])
    metadata_by_id = dict(zip(existing["ids"], existing.get("metadatas") or []))
    update_ids, updated_metadata = [], []
    topic_by_chunk = {chunk["chunk_id"]: chunk_topics.get(i) for i, chunk in enumerate(chunks)}
    for chunk in chunks:
        vector_id = chunk.get("embedding_id")
        if not vector_id or vector_id not in metadata_by_id:
            continue
        metadata = dict(metadata_by_id[vector_id])
        topic_id = topic_by_chunk.get(chunk["chunk_id"])
        metadata["topic_id"] = int(topic_id) if topic_id is not None else -1
        metadata["week_no"] = int(week_no)
        update_ids.append(vector_id)
        updated_metadata.append(metadata)
    if len(update_ids) != len(chunks):
        raise RuntimeError("One or more indexed sections are missing from the vector database.")
    collection.update(ids=update_ids, metadatas=updated_metadata)


def ensure_material_resources(
    db,
    material_id: int,
    summary_user_id: int | None = None,
    flashcard_count: int = 6,
    quiz_count: int = 5,
    quiz_title: str | None = None,
    flashcard_categories: list[str] | None = None,
    quiz_type: str = "adaptive",
    difficulty_level: str = "Mixed",
    topic_hints: list[str] | None = None,
) -> None:
    material, chunks = _material_context(db, material_id)
    if summary_user_id is None:
        summary_user_id = material["uploaded_by"]
    categories = flashcard_categories or list(FLASHCARD_CATEGORIES)
    hints = topic_hints or []
    needs = _needs_generation(
        db,
        material,
        summary_user_id,
        flashcard_count,
        quiz_count,
        categories,
        quiz_type,
        difficulty_level,
    )
    if not any(needs.values()):
        chunk_topics = {index: chunk["topic_id"] for index, chunk in enumerate(chunks)}
        cur = db.cursor()
        _update_resource_topic_links(cur, material, chunks, chunk_topics)
        db.commit()
        _update_vector_topics(chunks, chunk_topics, material["week_no"])
        cur = db.cursor()
        cur.execute(
            "UPDATE materials SET error_message = NULL, processing_status = 'indexed' WHERE material_id = ?",
            (material_id,),
        )
        db.commit()
        return
    payload = _generate_payload(
        material,
        chunks,
        flashcard_count,
        quiz_count,
        categories,
        quiz_type,
        difficulty_level,
        hints,
        needs,
    )
    _persist_resources(
        db,
        material,
        chunks,
        payload,
        needs,
        summary_user_id,
        flashcard_count,
        quiz_count,
        quiz_title,
        categories,
        quiz_type,
        difficulty_level,
    )
    cur = db.cursor()
    cur.execute(
        "UPDATE materials SET error_message = NULL, processing_status = 'indexed' WHERE material_id = ?",
        (material_id,),
    )
    db.commit()


def _exception_reason(exc: Exception) -> str:
    root = exc
    while root.__cause__ is not None:
        root = root.__cause__
    reason = str(root).strip()
    if not reason:
        reason = str(getattr(exc, "detail", "")).strip()
    if not reason:
        reason = type(root).__name__
    return reason[:1000]


def record_material_resource_error(db, material_id: int, exc: Exception) -> None:
    cur = db.cursor()
    cur.execute(
        "UPDATE materials SET error_message = ? WHERE material_id = ?",
        (_exception_reason(exc), material_id),
    )
    db.commit()


def process_material_resources(material_id: int, topic_hints: list[str] | None = None) -> None:
    db = connect_db()
    try:
        ensure_material_resources(db, material_id, topic_hints=topic_hints)
    except Exception as exc:
        db.rollback()
        logger.exception("AI resource generation failed for material %s", material_id)
        try:
            record_material_resource_error(db, material_id, exc)
        except Exception:
            db.rollback()
            logger.exception("Could not save material generation status for %s", material_id)
        raise
    finally:
        db.close()
