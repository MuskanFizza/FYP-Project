import unittest
from unittest.mock import patch

from app.services import llm, material_pipeline
from routers.materials import _chunk_blocks, _text_chunk_blocks


class FakeCursor:
    def __init__(self, db):
        self.db = db
        self.description = None
        self.rows = []
        self.last_inserted = None

    def execute(self, query, params=()):
        sql = " ".join(query.lower().split())
        self.rows = []
        self.description = None

        def result(columns, rows):
            self.description = [(column,) for column in columns]
            self.rows = rows

        if "from materials m" in sql and "left join allocations" in sql:
            material = self.db.material
            result(
                [
                    "material_id", "allocation_id", "uploaded_by", "title", "file_url",
                    "file_type", "visibility", "week_no", "course_id", "course_code", "session_id",
                ],
                [tuple(material[key] for key in (
                    "material_id", "allocation_id", "uploaded_by", "title", "file_url",
                    "file_type", "visibility", "week_no", "course_id", "course_code", "session_id",
                ))],
            )
        elif sql.startswith("select count(*) from document_chunks"):
            result(["count"], [(sum(chunk["topic_id"] is None for chunk in self.db.chunks),)])
        elif "from document_chunks" in sql and "order by chunk_index" in sql:
            result(
                ["chunk_id", "chunk_index", "chunk_text", "page_number", "section_heading", "embedding_id"],
                [
                    tuple(chunk[key] for key in (
                        "chunk_id", "chunk_index", "chunk_text", "page_number", "section_heading", "embedding_id",
                    ))
                    for chunk in self.db.chunks
                ],
            )
        elif sql.startswith("select count(distinct topic_id)"):
            count = len({chunk["topic_id"] for chunk in self.db.chunks if chunk["topic_id"] is not None})
            result(["count"], [(count,)])
        elif sql.startswith("select count(*) from keypoints"):
            result(["count"], [(len(self.db.keypoints),)])
        elif sql.startswith("select count(distinct summary_type)"):
            user_id = params[1]
            kinds = {
                row["summary_type"]
                for row in self.db.summaries
                if row["material_id"] == params[0] and row["user_id"] == user_id
            }
            result(["count"], [(len(kinds),)])
        elif sql.startswith("select count(*) from flashcards"):
            allowed = set(params[1:])
            count = sum(card["category"] in allowed for card in self.db.flashcards)
            result(["count"], [(count,)])
        elif sql.startswith("select count(*) from quizzes"):
            matching = [
                quiz for quiz in self.db.quizzes
                if quiz["material_id"] == params[0]
                and quiz["quiz_type"] == params[1]
                and quiz["difficulty_level"] == params[2]
                and quiz["total_questions"] == params[3]
            ]
            result(["count"], [(len(matching),)])
        elif sql.startswith("select topic_id, topic_name from topics"):
            rows = [
                (topic["topic_id"], topic["topic_name"])
                for topic in self.db.topics
                if topic["course_id"] == params[0] and topic["session_id"] == params[1]
            ]
            result(["topic_id", "topic_name"], rows)
        elif sql.startswith("insert into topics"):
            topic_id = self.db.next_topic_id
            self.db.next_topic_id += 1
            self.db.topics.append(
                {
                    "topic_id": topic_id,
                    "course_id": params[0],
                    "session_id": params[1],
                    "parent_topic_id": None,
                    "week_no": params[2],
                    "topic_name": params[3],
                }
            )
            result(["topic_id"], [(topic_id,)])
        elif sql.startswith("update document_chunks"):
            topic_id, chunk_id = params
            for chunk in self.db.chunks:
                if chunk["chunk_id"] == chunk_id:
                    chunk["topic_id"] = topic_id
        elif sql.startswith("update keypoints"):
            topic_id, material_id, chunk_id = params
            for point in self.db.keypoints:
                if point["material_id"] == material_id and point["chunk_id"] == chunk_id:
                    point["topic_id"] = topic_id
        elif sql.startswith("update flashcards"):
            topic_id, chunk_id = params
            for card in self.db.flashcards:
                if card["chunk_id"] == chunk_id:
                    card["topic_id"] = topic_id
        elif sql.startswith("insert into keypoints"):
            material_id, topic_id, chunk_id, content = params
            self.db.keypoints.append(
                {"material_id": material_id, "topic_id": topic_id, "chunk_id": chunk_id, "content": content}
            )
        elif sql.startswith("if not exists"):
            user_id, material_id, summary_type = params[4:7]
            exists = any(
                row["user_id"] == user_id
                and row["material_id"] == material_id
                and row["summary_type"] == summary_type
                for row in self.db.summaries
            )
            if not exists:
                self.db.summaries.append(
                    {"user_id": user_id, "material_id": material_id, "summary_type": summary_type, "content": params[7]}
                )
        elif sql.startswith("insert into flashcards"):
            course_id, topic_id, chunk_id, front, back, category = params
            self.db.flashcards.append(
                {
                    "course_id": course_id, "topic_id": topic_id, "chunk_id": chunk_id,
                    "front": front, "back": back, "category": category,
                }
            )
        elif sql.startswith("insert into quizzes"):
            quiz_id = self.db.next_quiz_id
            self.db.next_quiz_id += 1
            course_code, title, total_questions, difficulty, quiz_type, material_id = params
            self.db.quizzes.append(
                {
                    "quiz_id": quiz_id, "course_code": course_code, "title": title,
                    "total_questions": total_questions, "difficulty_level": difficulty,
                    "quiz_type": quiz_type, "material_id": material_id,
                }
            )
            result(["quiz_id"], [(quiz_id,)])
        elif sql.startswith("insert into quiz_questions"):
            quiz_id, question_text = params
            question_id = self.db.next_question_id
            self.db.next_question_id += 1
            self.db.questions.append(
                {"question_id": question_id, "quiz_id": quiz_id, "question_text": question_text}
            )
            result(["question_id"], [(question_id,)])
        elif sql.startswith("insert into quiz_options"):
            question_id, option_text, is_correct = params
            self.db.options.append(
                {"question_id": question_id, "option_text": option_text, "is_correct": is_correct}
            )
        elif sql.startswith("update materials set error_message = null"):
            self.db.material["error_message"] = None
            self.db.material["processing_status"] = "indexed"
        elif sql.startswith("update materials set error_message = ?"):
            self.db.material["error_message"] = params[0]
        else:
            raise AssertionError(f"Unmocked SQL in test: {sql}")
        return self

    def fetchone(self):
        return self.rows.pop(0) if self.rows else None

    def fetchall(self):
        rows, self.rows = self.rows, []
        return rows


class FakeDatabase:
    def __init__(self):
        self.material = {
            "material_id": 7,
            "allocation_id": 2,
            "uploaded_by": 23,
            "title": "Lecture notes.docx",
            "file_url": "lecture.docx",
            "file_type": "text",
            "visibility": "private",
            "week_no": None,
            "course_id": 9,
            "course_code": "BIO101",
            "session_id": 4,
            "error_message": "old failure",
            "processing_status": "indexed",
        }
        self.chunks = [
            {
                "chunk_id": 31, "chunk_index": 0, "chunk_text": "Cell membranes regulate transport.",
                "page_number": 1, "section_heading": "Membranes", "embedding_id": "vector-31", "topic_id": None,
            },
            {
                "chunk_id": 32, "chunk_index": 1, "chunk_text": "Osmosis moves water across membranes.",
                "page_number": 2, "section_heading": "Osmosis", "embedding_id": "vector-32", "topic_id": None,
            },
        ]
        self.topics = []
        self.keypoints = []
        self.summaries = []
        self.flashcards = []
        self.quizzes = []
        self.questions = []
        self.options = []
        self.next_topic_id = 1
        self.next_quiz_id = 1
        self.next_question_id = 1
        self.commits = 0

    def cursor(self):
        return FakeCursor(self)

    def commit(self):
        self.commits += 1

    def rollback(self):
        pass


class FakeCollection:
    def __init__(self):
        self.metadata = {"vector-31": {}, "vector-32": {}}
        self.updated = None

    def get(self, ids, include):
        return {"ids": ids, "metadatas": [self.metadata[vector_id] for vector_id in ids]}

    def update(self, ids, metadatas):
        self.updated = (ids, metadatas)


class MaterialPipelineTests(unittest.TestCase):
    def test_text_chunks_keep_detected_headings_pages_and_nonempty_fallback(self):
        blocks = _text_chunk_blocks(
            [
                (1, "2.1 Cell Structure\nCells are the basic units of life."),
                (2, "MITOCHONDRIA\nMitochondria produce cellular energy."),
            ]
        )
        chunks = _chunk_blocks(blocks)

        self.assertEqual(chunks[0]["section_heading"], "2.1 Cell Structure")
        self.assertEqual(chunks[0]["page_number"], 1)
        self.assertEqual(chunks[1]["section_heading"], "MITOCHONDRIA")
        self.assertEqual(chunks[1]["page_number"], 2)
        self.assertTrue(all(chunk["section_heading"] for chunk in chunks))

    def test_chat_json_passes_local_model_limits_and_keep_alive(self):
        with patch.object(
            llm._client,
            "chat",
            return_value={"message": {"content": '{"summary":"A summary"}'}},
        ) as mocked_chat:
            llm.chat_json(
                "system",
                "prompt",
                keep_alive="10m",
                num_ctx=1536,
                num_predict=550,
            )

        request = mocked_chat.call_args.kwargs
        self.assertEqual(request["keep_alive"], "10m")
        self.assertEqual(request["options"]["num_ctx"], 1536)
        self.assertEqual(request["options"]["num_predict"], 550)

    def test_docx_chunks_persist_all_study_resources_and_deduplicate_topics(self):
        db = FakeDatabase()
        collection = FakeCollection()
        topics_and_summaries = {
            "topics": [
                {"name": "Cell Membranes", "chunk_indexes": [0]},
                {"name": "  CELL   MEMBRANES ", "chunk_indexes": [1]},
            ],
            "keypoints": [
                {"content": "Membranes regulate transport.", "topic": "cell membranes", "chunk_index": 0}
            ],
            "short_summary": "Membranes regulate transport.",
            "detailed_summary": "Membranes regulate transport, including water movement by osmosis.",
        }
        cards = {
            "flashcards": [
                {
                    "front": "What does osmosis move?",
                    "back": "Water across a membrane.",
                    "category": material_pipeline.FLASHCARD_CATEGORIES[0],
                    "topic": "CELL MEMBRANES",
                    "chunk_index": 1,
                }
            ],
        }
        quiz = {
            "quiz_questions": [
                {
                    "question": "What moves by osmosis?",
                    "options": [
                        {"text": "Water", "is_correct": True},
                        {"text": "Protein", "is_correct": False},
                        {"text": "DNA", "is_correct": False},
                        {"text": "Lipids", "is_correct": False},
                    ],
                }
            ],
        }

        with patch.object(
            material_pipeline,
            "chat_json",
            side_effect=[topics_and_summaries, cards, quiz],
        ) as chat, patch("routers.materials.get_chroma", return_value=collection):
            material_pipeline.ensure_material_resources(db, 7, flashcard_count=1, quiz_count=1)

        self.assertEqual(chat.call_count, 3)
        self.assertEqual(len(db.topics), 1)
        topic = db.topics[0]
        self.assertEqual((topic["course_id"], topic["session_id"], topic["week_no"]), (9, 4, 1))
        self.assertEqual(topic["topic_name"], "Cell Membranes")
        self.assertTrue(all(chunk["topic_id"] == topic["topic_id"] for chunk in db.chunks))
        self.assertEqual(db.keypoints[0]["topic_id"], topic["topic_id"])
        self.assertEqual(db.flashcards[0]["topic_id"], topic["topic_id"])
        self.assertEqual({row["summary_type"] for row in db.summaries}, {"short", "detailed"})
        self.assertEqual(len(db.flashcards), 1)
        self.assertEqual(db.quizzes[0]["material_id"], 7)
        self.assertEqual(len(db.questions), 1)
        self.assertEqual(len(db.options), 4)
        self.assertEqual(sum(option["is_correct"] for option in db.options), 1)
        self.assertIsNone(db.material["error_message"])
        self.assertEqual(db.material["processing_status"], "indexed")
        self.assertIsNotNone(collection.updated)

    def test_chat_json_strips_fences_and_retries_invalid_json_once(self):
        responses = [
            {"message": {"content": "```json\n{broken}\n```"}},
            {"message": {"content": "Here is the result: ```json\n{\"topics\": []}\n```"}},
        ]
        with patch.object(llm._client, "chat", side_effect=responses) as mocked_chat:
            result = llm.chat_json("system", "prompt")

        self.assertEqual(result, {"topics": []})
        self.assertEqual(mocked_chat.call_count, 2)
        self.assertEqual(llm._parse_json('[{"value": 1}, {"value": 2}]'), [{"value": 1}, {"value": 2}])

    def test_resource_failure_stores_exact_bounded_reason(self):
        db = FakeDatabase()
        db.material["error_message"] = None
        reason = "The Ollama request failed because the local model is unavailable."

        material_pipeline.record_material_resource_error(db, 7, RuntimeError(reason))

        self.assertEqual(db.material["error_message"], reason)
        long_reason = "failure " * 300
        material_pipeline.record_material_resource_error(db, 7, RuntimeError(long_reason))
        self.assertEqual(db.material["error_message"], long_reason[:1000])


if __name__ == "__main__":
    unittest.main()
