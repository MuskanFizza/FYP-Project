import logging
import json
import os
import re
import shutil
import threading
import uuid
from pathlib import Path

import chromadb
from fastapi import APIRouter, BackgroundTasks, Depends, File, Form, HTTPException, Query, UploadFile
from fastapi.responses import FileResponse
from PIL import Image
from pydantic import BaseModel
from pptx import Presentation
from pypdf import PdfReader
from docx import Document as DocxDocument
from docx.oxml.ns import qn
from docx.table import Table
from docx.text.paragraph import Paragraph
import pytesseract

from app.config import settings
from app.security import CurrentUser, current_user as get_current_user
from app.services.material_pipeline import (
    ensure_material_resources,
    process_material_resources,
    record_material_resource_error,
)
from database import get_db, row_to_dict, rows_to_dicts

logger = logging.getLogger("curiocortex.materials")
router = APIRouter(tags=["Materials"])

UPLOAD_DIR = settings.upload_dir
CHROMA_DIR = settings.chroma_dir
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
CHROMA_DIR.mkdir(parents=True, exist_ok=True)

_embedder = None
_embedder_lock = threading.Lock()
_chroma_collection = None
_whisper_model = None

SUPPORTED_EXTENSIONS = {
    ".pdf": "pdf",
    ".mp3": "audio",
    ".wav": "audio",
    ".m4a": "audio",
    ".ogg": "audio",
    ".aac": "audio",
    ".png": "image",
    ".jpg": "image",
    ".jpeg": "image",
    ".webp": "image",
    ".bmp": "image",
    ".txt": "text",
    ".md": "text",
    ".docx": "text",
    ".pptx": "text",
}


def get_embedder():
    global _embedder
    if _embedder is None:
        with _embedder_lock:
            if _embedder is None:
                from sentence_transformers import SentenceTransformer

                _embedder = SentenceTransformer("all-MiniLM-L6-v2", local_files_only=True)
    return _embedder


def get_chroma():
    global _chroma_collection
    if _chroma_collection is None:
        client = chromadb.PersistentClient(path=str(CHROMA_DIR))
        _chroma_collection = client.get_or_create_collection(name="curiocortex_materials")
    return _chroma_collection


def _styled_runs(paragraph: Paragraph) -> list[dict]:
    runs = []
    for run in paragraph.runs:
        if run.text:
            runs.append(
                {
                    "text": run.text,
                    "bold": bool(run.bold),
                    "italic": bool(run.italic),
                }
            )
    return runs


def _docx_paragraph_segments(paragraph: Paragraph) -> list[list[dict]]:
    segments: list[list[dict]] = [[]]

    def append_text(text: str, run: object) -> None:
        if text:
            segments[-1].append(
                {"text": text, "bold": bool(run.bold), "italic": bool(run.italic)}
            )

    for run in paragraph.runs:
        pending = []
        for node in run._r:
            if node.tag == qn("w:t"):
                pending.append(node.text or "")
            elif node.tag == qn("w:tab"):
                pending.append("\t")
            elif node.tag == qn("w:br"):
                append_text("".join(pending), run)
                pending = []
                if node.get(qn("w:type")) == "page":
                    segments.append([])
                else:
                    append_text("\n", run)
            elif node.tag == qn("w:lastRenderedPageBreak"):
                append_text("".join(pending), run)
                pending = []
                segments.append([])
        append_text("".join(pending), run)
    return segments


def _docx_paragraph_metadata(paragraph: Paragraph) -> dict:
    style_name = paragraph.style.name if paragraph.style else ""
    heading_match = re.search(r"heading\s*([1-3])", style_name, re.IGNORECASE)
    paragraph_properties = paragraph._p.pPr
    numbering = paragraph_properties.numPr if paragraph_properties is not None else None
    list_type = None
    if "bullet" in style_name.casefold():
        list_type = "bullet"
    elif "number" in style_name.casefold() or numbering is not None:
        list_type = "number"
    level = int(numbering.ilvl.val) if numbering is not None and numbering.ilvl is not None else 0
    return {
        "type": "paragraph",
        "heading_level": int(heading_match.group(1)) if heading_match else None,
        "list_type": list_type,
        "list_level": level,
    }


def _extract_docx_pages(file_path: str) -> list[dict]:
    document = DocxDocument(file_path)
    pages = [{"page_number": 1, "blocks": []}]

    def next_page() -> None:
        pages.append({"page_number": len(pages) + 1, "blocks": []})

    def add_table(table: Table) -> None:
        rows = []
        for row in table.rows:
            cells = []
            for cell in row.cells:
                cell_runs = []
                for paragraph_index, paragraph in enumerate(cell.paragraphs):
                    if paragraph_index:
                        cell_runs.append({"text": "\n", "bold": False, "italic": False})
                    cell_runs.extend(_styled_runs(paragraph))
                cells.append(cell_runs)
            rows.append(cells)
        if rows:
            pages[-1]["blocks"].append({"type": "table", "rows": rows})

    for child in document.element.body.iterchildren():
        if child.tag == qn("w:p"):
            paragraph = Paragraph(child, document)
            if paragraph.paragraph_format.page_break_before:
                next_page()
            metadata = _docx_paragraph_metadata(paragraph)
            segments = _docx_paragraph_segments(paragraph)
            for index, runs in enumerate(segments):
                if index:
                    next_page()
                if any(run["text"].strip() for run in runs):
                    pages[-1]["blocks"].append({**metadata, "runs": runs})
            properties = paragraph._p.pPr
            section = properties.sectPr if properties is not None else None
            if section is not None:
                pages[-1]["blocks"].append({"type": "section_break"})
                section_type = section.find(qn("w:type"))
                if section_type is None or section_type.get(qn("w:val"), "nextPage") != "continuous":
                    next_page()
        elif child.tag == qn("w:tbl"):
            add_table(Table(child, document))

    if len(pages) > 1 and not pages[-1]["blocks"]:
        pages.pop()
    return pages


def _docx_page_text(page: dict) -> str:
    parts = []
    for block in page["blocks"]:
        if block.get("type") == "table":
            parts.extend(
                "\t".join("".join(run["text"] for run in cell) for cell in row)
                for row in block["rows"]
            )
        elif block.get("type") == "paragraph":
            parts.append("".join(run["text"] for run in block.get("runs", [])))
            if block.get("heading_level"):
                parts[-1] = f"{'#' * block['heading_level']} {parts[-1]}"
    return "\n".join(part for part in parts if part.strip())


def normalize_db_file_type(raw_type: str | None, filename: str) -> str:
    extension = Path(filename).suffix.lower()
    file_type = SUPPORTED_EXTENSIONS.get(extension)
    if not file_type:
        raise HTTPException(
            status_code=400,
            detail="This file type is not supported. Upload a PDF, audio, image, DOCX, PPTX, or text file.",
        )
    aliases = {
        "pdf": {"pdf"},
        "audio": {"audio", "voice"},
        "image": {"image", "handwritten"},
        "text": {"text", "document"},
    }
    if raw_type and raw_type.strip().lower() not in aliases[file_type]:
        raise HTTPException(status_code=400, detail="The selected file type does not match the uploaded file.")
    return file_type


def extract_text_by_page(file_path: str, db_file_type: str) -> list[tuple[int, str]]:
    extension = Path(file_path).suffix.lower()

    if db_file_type == "pdf":
        return [
            (index, (page.extract_text() or "").strip())
            for index, page in enumerate(PdfReader(file_path).pages, start=1)
        ]

    if db_file_type == "image":
        with Image.open(file_path) as image:
            text = pytesseract.image_to_string(image).strip()
        return [(1, text)]

    if db_file_type == "audio":
        global _whisper_model
        from faster_whisper import WhisperModel

        if _whisper_model is None:
            _whisper_model = WhisperModel("base", device="cpu", compute_type="int8")
        segments, _ = _whisper_model.transcribe(file_path)
        transcript = " ".join(segment.text.strip() for segment in segments).strip()
        return [(1, transcript)]

    if extension == ".docx":
        return [
            (page["page_number"], _docx_page_text(page))
            for page in _extract_docx_pages(file_path)
        ]

    if extension == ".pptx":
        presentation = Presentation(file_path)
        slides = []
        for index, slide in enumerate(presentation.slides, start=1):
            text = "\n".join(
                shape.text_frame.text.strip()
                for shape in slide.shapes
                if shape.has_text_frame and shape.text_frame.text.strip()
            )
            slides.append((index, text))
        return slides

    with open(file_path, "r", encoding="utf-8-sig", errors="replace") as source:
        text = source.read()
    logical_pages = text.split("\f")
    return [
        (page_number, page.strip())
        for page_number, page in enumerate(logical_pages, start=1)
    ]


def _docx_chunk_blocks(pages: list[dict]) -> list[dict]:
    result = []
    current_heading = None
    for page in pages:
        for block in page["blocks"]:
            if block.get("type") == "section_break":
                current_heading = None
                continue
            if block.get("type") == "table":
                text = "\n".join(
                    "\t".join("".join(run["text"] for run in cell) for cell in row)
                    for row in block["rows"]
                )
                heading = current_heading
            else:
                text = "".join(run["text"] for run in block.get("runs", []))
                heading = current_heading
                if block.get("heading_level"):
                    current_heading = text.strip() or current_heading
                    heading = current_heading
                elif (
                    text.strip()
                    and len(text.strip()) <= 120
                    and all(run.get("bold") for run in block.get("runs", []) if run.get("text", "").strip())
                ):
                    current_heading = text.strip()
                    heading = current_heading
            if text.strip():
                result.append(
                    {
                        "text": text.strip(),
                        "heading": heading or "General Section",
                        "page": max(1, int(page.get("page_number") or 1)),
                    }
                )
    return result


def _text_chunk_blocks(pages: list[tuple[int, str]]) -> list[dict]:
    blocks = []
    current_heading = None
    for page_number, page_text in pages:
        for paragraph in re.split(r"\n\s*\n|\r?\n", page_text):
            paragraph = paragraph.strip()
            if not paragraph:
                continue
            heading_match = re.match(r"^#{1,6}\s+(.+)$", paragraph)
            if heading_match:
                current_heading = heading_match.group(1).strip()
                paragraph = current_heading
            elif re.match(r"^\d+(?:\.\d+)*[.)]?\s+\S", paragraph):
                current_heading = paragraph[:255]
            elif (
                len(paragraph) <= 120
                and len(paragraph.split()) <= 12
                and not re.search(r"[.!?;]$", paragraph)
            ):
                current_heading = paragraph
            elif (
                len(paragraph) <= 120
                and paragraph.upper() == paragraph
                and any(character.isalpha() for character in paragraph)
            ):
                current_heading = paragraph
            blocks.append(
                {
                    "text": paragraph,
                    "heading": (current_heading or "General Section")[:255],
                    "page": max(1, int(page_number or 1)),
                }
            )
    return blocks


def _split_sentences(text: str, chunk_size: int, overlap: int) -> list[str]:
    sentences = []
    for paragraph in re.split(r"\n+", text):
        for sentence in re.split(r"(?<=[.!?])\s+", paragraph.strip()):
            sentence = sentence.strip()
            while len(sentence) > chunk_size:
                cut = sentence.rfind(" ", 0, chunk_size)
                cut = cut if cut > 0 else chunk_size
                sentences.append(sentence[:cut].strip())
                sentence = sentence[max(0, cut - overlap):].strip()
            if sentence:
                sentences.append(sentence)
    return sentences


def _chunk_blocks(
    blocks: list[dict],
    chunk_size: int = 600,
    overlap: int = 100,
) -> list[dict]:
    chunks = []
    current_sentences = []
    current_size = 0
    current_page = None
    current_heading = None

    def flush(keep_overlap: bool = True) -> None:
        nonlocal current_sentences, current_size
        text = " ".join(current_sentences).strip()
        if text:
            chunks.append(
                {"text": text, "page_number": current_page, "section_heading": current_heading}
            )
        previous = current_sentences
        current_sentences = []
        current_size = 0
        if keep_overlap and previous:
            carry = []
            carried_size = 0
            for sentence in reversed(previous):
                if carried_size + len(sentence) + 1 > overlap:
                    if not carry and overlap:
                        carry = [sentence[-overlap:]]
                    break
                carry.insert(0, sentence)
                carried_size += len(sentence) + 1
            current_sentences = carry
            current_size = sum(len(sentence) + 1 for sentence in carry)

    for block in blocks:
        text = str(block.get("text") or "").strip()
        if not text:
            continue
        page_number = max(1, int(block.get("page") or 1))
        heading = str(block.get("heading") or "General Section").strip()[:255]
        if not heading:
            heading = "General Section"
        if current_sentences and (page_number != current_page or heading != current_heading):
            flush(keep_overlap=False)
        current_page = page_number
        current_heading = heading
        for sentence in _split_sentences(text, chunk_size, overlap):
            if current_sentences and current_size + len(sentence) + 1 > chunk_size:
                flush()
            current_sentences.append(sentence)
            current_size += len(sentence) + 1
    flush(keep_overlap=False)
    return chunks


def chunk_text(text: str, chunk_size: int = 600, overlap: int = 100) -> list[str]:
    blocks = _text_chunk_blocks([(1, text)])
    return [
        chunk["text"]
        for chunk in _chunk_blocks(blocks, chunk_size=chunk_size, overlap=overlap)
    ]


def _detect_week(*sources: str) -> int | None:
    week_pattern = re.compile(r"\b(?:week|wk)[\s_-]*0*(\d{1,2})\b|\bW0*(\d{1,2})\b", re.IGNORECASE)
    for source in sources:
        match = week_pattern.search(source or "")
        if match:
            return int(match.group(1) or match.group(2))
    return None


def _resolve_material_topic_id(db, material_id: int) -> int:
    cur = db.cursor()
    cur.execute(
        """
        SELECT TOP 1 topic_id
        FROM document_chunks
        WHERE material_id = ? AND topic_id IS NOT NULL
        ORDER BY chunk_index
        """,
        (material_id,),
    )
    existing = cur.fetchone()
    if existing and existing[0] is not None:
        return int(existing[0])

    cur.execute(
        """
        SELECT m.title, m.week_no, c.course_id, oc.session_id
        FROM materials m
        JOIN allocations a ON a.allocation_id = m.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        WHERE m.material_id = ?
        """,
        (material_id,),
    )
    material = row_to_dict(cur)
    if not material or not material.get("course_id") or not material.get("session_id"):
        raise ValueError("The material is not linked to an academic course and session.")
    topic_name = (str(material.get("title") or "General Section").strip() or "General Section")[:200]
    cur.execute(
        """
        SELECT topic_id, topic_name
        FROM topics WITH (UPDLOCK, HOLDLOCK)
        WHERE course_id = ? AND session_id = ?
        ORDER BY topic_id
        """,
        (material["course_id"], material["session_id"]),
    )
    found = next(
        (
            row
            for row in cur.fetchall()
            if str(row[1] or "").strip().casefold() == topic_name.casefold()
        ),
        None,
    )
    if found:
        return int(found[0])
    cur.execute(
        """
        INSERT INTO topics (course_id, session_id, parent_topic_id, week_no, topic_name)
        OUTPUT INSERTED.topic_id
        VALUES (?, ?, NULL, ?, ?)
        """,
        (
            material["course_id"],
            material["session_id"],
            material.get("week_no") or 1,
            topic_name,
        ),
    )
    return int(cur.fetchone()[0])


def index_material_file(
    db,
    material_id: int,
    allocation_id: int,
    file_path: str,
    db_file_type: str,
    visibility: str,
    week_no: int,
    topic_id: int | None = None,
    pages: list[tuple[int, str]] | None = None,
    content_blocks: list[dict] | None = None,
) -> None:
    cur = db.cursor()
    collection = get_chroma()
    try:
        topic_id = topic_id or _resolve_material_topic_id(db, material_id)
        cur.execute(
            "UPDATE materials SET processing_status = 'processing', error_message = NULL WHERE material_id = ?",
            (material_id,),
        )
        cur.execute("DELETE FROM document_chunks WHERE material_id = ?", (material_id,))
        existing_vectors = collection.get(where={"material_id": material_id})
        if existing_vectors.get("ids"):
            collection.delete(ids=existing_vectors["ids"])

        extracted_pages = pages if pages is not None else extract_text_by_page(file_path, db_file_type)
        source_blocks = content_blocks if content_blocks is not None else _text_chunk_blocks(extracted_pages)
        chunks = _chunk_blocks(source_blocks)
        if not chunks:
            raise ValueError("No readable text was found in the uploaded file.")
        embeddings = get_embedder().encode(
            [chunk["text"] for chunk in chunks],
            batch_size=32,
            show_progress_bar=False,
        ).tolist()
        vector_ids = []
        vector_metadata = []
        page_count = max(1, max((page_no for page_no, _ in extracted_pages), default=1))
        for chunk_index, chunk in enumerate(chunks):
            vector_id = f"mat_{material_id}_chunk_{chunk_index + 1}"
            cur.execute(
                """
                INSERT INTO document_chunks (
                    material_id, topic_id, chunk_index, chunk_text, page_number,
                    section_heading, token_count, embedding_id
                )
                OUTPUT INSERTED.chunk_id
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    material_id,
                    topic_id,
                    chunk_index,
                    chunk["text"],
                    max(1, int(chunk.get("page_number") or 1)),
                    (str(chunk.get("section_heading") or "General Section").strip() or "General Section")[:255],
                    max(1, len(chunk["text"].split())),
                    vector_id,
                ),
            )
            chunk_id = int(cur.fetchone()[0])
            vector_ids.append(vector_id)
            vector_metadata.append(
                {
                    "chunk_id": chunk_id,
                    "material_id": int(material_id),
                    "allocation_id": int(allocation_id),
                    "topic_id": int(topic_id),
                    "page_number": max(1, int(chunk.get("page_number") or 1)),
                    "section_heading": (str(chunk.get("section_heading") or "General Section").strip() or "General Section")[:255],
                    "week_no": int(week_no),
                    "visibility": visibility,
                }
            )
        collection.upsert(
            ids=vector_ids,
            embeddings=embeddings,
            documents=[chunk["text"] for chunk in chunks],
            metadatas=vector_metadata,
        )
        cur.execute(
            """
            UPDATE materials
            SET processing_status = 'indexed', total_pages = ?, error_message = NULL
            WHERE material_id = ?
            """,
            (page_count, material_id),
        )
        db.commit()
    except Exception:
        db.rollback()
        logger.exception("Indexing failed for material %s", material_id)
        try:
            cur.execute(
                """
                UPDATE materials
                SET processing_status = 'failed',
                    error_message = 'The uploaded file could not be indexed. Please try another file.'
                WHERE material_id = ?
                """,
                (material_id,),
            )
            db.commit()
        except Exception:
            db.rollback()
            logger.exception("Could not save indexing status for material %s", material_id)
        raise


def _authorize_material_access(db, material_id: int, user: CurrentUser) -> dict:
    cur = db.cursor()
    cur.execute(
        """
        SELECT m.material_id, m.allocation_id, m.visibility, m.uploaded_by,
               CASE WHEN a.teacher_id = ? THEN 1 ELSE 0 END AS allocated_teacher,
               CASE WHEN EXISTS (
                   SELECT 1
                   FROM enrollments e
                   JOIN allocations ea ON ea.allocation_id = e.allocation_id
                   JOIN offered_courses eco ON eco.offered_id = ea.offered_id
                   WHERE e.student_id = ?
                     AND eco.course_id = oc.course_id
                     AND eco.session_id = oc.session_id
               ) THEN 1 ELSE 0 END AS student_enrolled,
               CASE WHEN EXISTS (
                   SELECT 1
                   FROM allocations ta
                   JOIN offered_courses tco ON tco.offered_id = ta.offered_id
                   WHERE ta.teacher_id = ?
                     AND tco.course_id = oc.course_id
                     AND tco.session_id = oc.session_id
               ) THEN 1 ELSE 0 END AS course_teacher
        FROM materials m
        LEFT JOIN allocations a ON a.allocation_id = m.allocation_id
        LEFT JOIN offered_courses oc ON oc.offered_id = a.offered_id
        WHERE m.material_id = ?
        """,
        (user.id, user.id, user.id, material_id),
    )
    material = row_to_dict(cur)
    if not material:
        raise HTTPException(status_code=404, detail="Material not found.")

    role = user.role.lower()
    is_uploader = material["uploaded_by"] is not None and int(material["uploaded_by"]) == user.id
    is_allocated_teacher = role == "teacher" and bool(material["allocated_teacher"])
    is_enrolled_student = role == "student" and bool(material["student_enrolled"])
    is_course_teacher = role == "teacher" and bool(material["course_teacher"])
    if (
        role == "admin"
        or is_uploader
        or is_allocated_teacher
        or (material["visibility"] == "public" and (is_enrolled_student or is_course_teacher))
    ):
        return material
    raise HTTPException(status_code=403, detail="You don't have permission to access this material.")


@router.get("/allocations/{allocation_id}/materials")
def list_materials(
    allocation_id: int,
    student_id: int | None = Query(None),
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if student_id is not None and student_id != user.id:
        raise HTTPException(status_code=403, detail="You can only view materials for your own account.")
    cur = db.cursor()
    query = """
        SELECT m.material_id, m.allocation_id, m.title, m.file_type,
               m.visibility, m.processing_status, m.total_pages,
               m.error_message, m.upload_date, u.role AS uploader_role
        FROM materials m
        LEFT JOIN users u ON u.user_id = m.uploaded_by
        WHERE m.allocation_id = ?
    """
    query += " ORDER BY m.upload_date DESC"
    cur.execute(query, [allocation_id])
    rows = rows_to_dicts(cur)
    visible_rows = []
    for row in rows:
        try:
            _authorize_material_access(db, int(row["material_id"]), user)
        except HTTPException as exc:
            if exc.status_code != 403:
                raise
            continue
        row["download_url"] = f"/materials/{row['material_id']}/download"
        visible_rows.append(row)
    return {"materials": visible_rows}


@router.get("/materials/{material_id}/download")
def download_or_view_material(
    material_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    cur = db.cursor()
    cur.execute("SELECT title, file_url FROM materials WHERE material_id = ?", (material_id,))
    material = row_to_dict(cur)
    if not material:
        raise HTTPException(status_code=404, detail="Material not found.")

    path = Path(material["file_url"]).resolve()
    if os.path.commonpath((str(UPLOAD_DIR.resolve()), str(path))) != str(UPLOAD_DIR.resolve()):
        raise HTTPException(status_code=404, detail="The material file is not available.")
    if not path.is_file():
        raise HTTPException(status_code=404, detail="The material file is not available.")
    return FileResponse(path=str(path), filename=path.name)


def _formatted_content_pages(file_path: str) -> list[dict]:
    extension = Path(file_path).suffix.lower()
    if extension == ".docx":
        return _extract_docx_pages(file_path)
    if extension == ".pptx":
        presentation = Presentation(file_path)
        pages = []
        for page_number, slide in enumerate(presentation.slides, start=1):
            blocks = []
            for shape in slide.shapes:
                if shape.has_text_frame:
                    for paragraph in shape.text_frame.paragraphs:
                        text = paragraph.text.strip()
                        if text:
                            blocks.append(
                                {
                                    "type": "paragraph",
                                    "heading_level": 1 if shape == slide.shapes.title else None,
                                    "list_type": None,
                                    "list_level": paragraph.level,
                                    "runs": [{"text": text, "bold": False, "italic": False}],
                                }
                            )
                elif shape.has_table:
                    blocks.append(
                        {
                            "type": "table",
                            "rows": [
                                [
                                    [{"text": cell.text, "bold": False, "italic": False}]
                                    for cell in row.cells
                                ]
                                for row in shape.table.rows
                            ],
                        }
                    )
            pages.append({"page_number": page_number, "blocks": blocks})
        return pages
    if extension in (".txt", ".md"):
        with open(file_path, "r", encoding="utf-8-sig", errors="replace") as source:
            page_texts = source.read().split("\f")
        pages = []
        for page_number, page_text in enumerate(page_texts, start=1):
            blocks = []
            for paragraph in re.split(r"\n\s*\n|\r?\n", page_text):
                text = paragraph.strip()
                if not text:
                    continue
                heading_match = re.match(r"^(#{1,6})\s+(.+)$", text)
                bullet_match = re.match(r"^\s*[-*+]\s+(.+)$", text)
                number_match = re.match(r"^\s*\d+[.)]\s+(.+)$", text)
                if heading_match:
                    blocks.append(
                        {
                            "type": "paragraph",
                            "heading_level": len(heading_match.group(1)),
                            "list_type": None,
                            "list_level": 0,
                            "runs": [{"text": heading_match.group(2), "bold": False, "italic": False}],
                        }
                    )
                elif bullet_match or number_match:
                    blocks.append(
                        {
                            "type": "paragraph",
                            "heading_level": None,
                            "list_type": "bullet" if bullet_match else "number",
                            "list_level": 0,
                            "runs": [
                                {
                                    "text": (bullet_match or number_match).group(1),
                                    "bold": False,
                                    "italic": False,
                                }
                            ],
                        }
                    )
                else:
                    blocks.append(
                        {
                            "type": "paragraph",
                            "heading_level": None,
                            "list_type": None,
                            "list_level": 0,
                            "runs": [{"text": text, "bold": False, "italic": False}],
                        }
                    )
            pages.append({"page_number": page_number, "blocks": blocks})
        return pages

    return [
        {
            "page_number": page_number,
            "blocks": [
                {
                    "type": "paragraph",
                    "heading_level": None,
                    "list_type": None,
                    "list_level": 0,
                    "runs": [{"text": text, "bold": False, "italic": False}],
                }
            ] if text.strip() else [],
        }
        for page_number, text in extract_text_by_page(file_path, "pdf")
    ]


@router.get("/materials/{material_id}/formatted-content")
def get_formatted_material_content(
    material_id: int,
    page_number: int | None = Query(None, ge=1),
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    cur = db.cursor()
    cur.execute("SELECT file_url FROM materials WHERE material_id = ?", (material_id,))
    material = row_to_dict(cur)
    if not material:
        raise HTTPException(status_code=404, detail="Material not found.")
    path = Path(material["file_url"]).resolve()
    if os.path.commonpath((str(UPLOAD_DIR.resolve()), str(path))) != str(UPLOAD_DIR.resolve()):
        raise HTTPException(status_code=404, detail="The material file is not available.")
    if not path.is_file():
        raise HTTPException(status_code=404, detail="The material file is not available.")
    if path.suffix.lower() not in {".docx", ".pdf", ".pptx", ".txt", ".md"}:
        raise HTTPException(status_code=415, detail="Formatted content is not available for this file type.")

    pages = _formatted_content_pages(str(path))
    selected_pages = pages
    if page_number is not None:
        if page_number > len(pages):
            raise HTTPException(status_code=404, detail="The requested page was not found.")
        selected_pages = [pages[page_number - 1]]
    return {
        "material_id": material_id,
        "page_number": page_number,
        "page_count": len(pages),
        "pages": selected_pages,
    }


@router.post("/materials/upload", status_code=201)
def upload_material(
    background_tasks: BackgroundTasks,
    allocation_id: int = Form(...),
    uploaded_by: int = Form(...),
    title: str = Form(...),
    file_type: str | None = Form(None),
    week_no: int | None = Form(None),
    topic_id: int | None = Form(None),
    topic_ids: str | None = Form(None),
    request_public: bool = Form(False),
    file: UploadFile = File(...),
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if uploaded_by != user.id:
        raise HTTPException(status_code=403, detail="You can only upload materials for your own account.")
    if week_no is not None and week_no < 1:
        raise HTTPException(status_code=400, detail="Lecture week number must be a positive whole number.")
    if not title.strip():
        raise HTTPException(status_code=400, detail="Please provide a title for this material.")

    original_name = Path(file.filename or "upload.txt").name
    db_file_type = normalize_db_file_type(file_type, original_name)
    safe_name = f"{uuid.uuid4().hex}_{original_name}"
    saved_path = UPLOAD_DIR / safe_name

    cur = db.cursor()
    cur.execute("SELECT role FROM users WHERE user_id = ?", (uploaded_by,))
    uploader = row_to_dict(cur)
    if not uploader:
        raise HTTPException(status_code=404, detail="Uploader account not found.")
    cur.execute(
        """
        SELECT c.course_id, c.course_code, oc.session_id
        FROM allocations a
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        WHERE a.allocation_id = ?
        """,
        (allocation_id,),
    )
    allocation = row_to_dict(cur)
    if not allocation:
        raise HTTPException(status_code=404, detail="The selected course allocation was not found.")

    try:
        raw_topic_ids = json.loads(topic_ids) if topic_ids else []
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=400, detail="Selected topics are invalid.") from exc
    if not isinstance(raw_topic_ids, list) or any(
        isinstance(topic_id, bool) or not isinstance(topic_id, int) or topic_id < 1
        for topic_id in raw_topic_ids
    ):
        raise HTTPException(status_code=400, detail="Selected topics are invalid.")
    selected_topic_ids = list(dict.fromkeys(raw_topic_ids))
    if topic_id is not None and (isinstance(topic_id, bool) or topic_id < 1):
        raise HTTPException(status_code=400, detail="Selected topic is invalid.")
    if topic_id is not None and topic_id not in selected_topic_ids:
        selected_topic_ids.append(topic_id)
    topic_hints: list[str] = []
    if selected_topic_ids:
        placeholders = ",".join("?" for _ in selected_topic_ids)
        cur.execute(
            f"""
            SELECT topic_id, topic_name
            FROM topics
            WHERE course_id = ? AND session_id = ? AND topic_id IN ({placeholders})
            """,
            (
                allocation["course_id"],
                allocation["session_id"],
                *selected_topic_ids,
            ),
        )
        selected_topics = rows_to_dicts(cur)
        if len(selected_topics) != len(selected_topic_ids):
            raise HTTPException(
                status_code=400,
                detail="Choose topics from the selected course and section.",
            )
        topic_hints = [str(topic["topic_name"]) for topic in selected_topics]

    visibility = (
        "public"
        if str(uploader["role"]).lower() == "teacher"
        else "pending_approval" if request_public else "private"
    )
    try:
        with open(saved_path, "wb") as target:
            shutil.copyfileobj(file.file, target)
        if saved_path.stat().st_size > settings.max_upload_mb * 1024 * 1024:
            raise HTTPException(status_code=413, detail=f"Files must be {settings.max_upload_mb} MB or smaller.")
        if saved_path.suffix.lower() == ".docx":
            docx_pages = _extract_docx_pages(str(saved_path))
            pages = [
                (page["page_number"], _docx_page_text(page))
                for page in docx_pages
            ]
            content_blocks = _docx_chunk_blocks(docx_pages)
        else:
            pages = extract_text_by_page(str(saved_path), db_file_type)
            content_blocks = _text_chunk_blocks(pages)
        document_text = "\n".join(text for _, text in pages)
        resolved_week = week_no or _detect_week(original_name, document_text) or 1
        if resolved_week < 1:
            raise HTTPException(status_code=400, detail="Lecture week number must be positive.")
        if not document_text.strip():
            raise HTTPException(status_code=400, detail="No readable text was found in the uploaded file.")
    except Exception:
        if saved_path.exists():
            saved_path.unlink()
        raise

    try:
        cur.execute(
            """
            INSERT INTO materials (
                allocation_id, uploaded_by, title, file_type, file_url, visibility,
                processing_status, total_pages, week_no
            )
            OUTPUT INSERTED.material_id
            VALUES (?, ?, ?, ?, ?, ?, 'processing', 1, ?)
            """,
            (
                allocation_id,
                uploaded_by,
                title.strip(),
                db_file_type,
                str(saved_path),
                visibility,
                resolved_week,
            ),
        )
        material_id = int(cur.fetchone()[0])
        selected_topic_id = topic_id or (selected_topic_ids[0] if selected_topic_ids else None)
        if selected_topic_id is not None:
            primary_topic = next(
                topic for topic in selected_topics if int(topic["topic_id"]) == selected_topic_id
            )
            resolved_topic_id = int(primary_topic["topic_id"])
        else:
            primary_heading = next(
                (
                    str(block.get("heading") or "").strip()
                    for block in content_blocks
                    if str(block.get("heading") or "").strip()
                    and str(block.get("heading")).strip().casefold() != "general section"
                ),
                "",
            )
            topic_name = (primary_heading or title.strip())[:200]
            cur.execute(
                """
                SELECT topic_id, topic_name
                FROM topics WITH (UPDLOCK, HOLDLOCK)
                WHERE course_id = ? AND session_id = ?
                ORDER BY topic_id
                """,
                (allocation["course_id"], allocation["session_id"]),
            )
            matched_topic = next(
                (
                    row
                    for row in cur.fetchall()
                    if str(row[1] or "").strip().casefold() == topic_name.casefold()
                ),
                None,
            )
            if matched_topic:
                resolved_topic_id = int(matched_topic[0])
            else:
                cur.execute(
                    """
                    INSERT INTO topics (course_id, session_id, parent_topic_id, week_no, topic_name)
                    OUTPUT INSERTED.topic_id
                    VALUES (?, ?, NULL, ?, ?)
                    """,
                    (
                        allocation["course_id"],
                        allocation["session_id"],
                        resolved_week or 1,
                        topic_name,
                    ),
                )
                resolved_topic_id = int(cur.fetchone()[0])
        db.commit()
    except Exception:
        db.rollback()
        if saved_path.exists():
            saved_path.unlink()
        raise
    index_material_file(
        db=db,
        material_id=material_id,
        allocation_id=allocation_id,
        file_path=str(saved_path),
        db_file_type=db_file_type,
        visibility=visibility,
        week_no=resolved_week,
        topic_id=resolved_topic_id,
        pages=pages,
        content_blocks=content_blocks,
    )
    background_tasks.add_task(process_material_resources, material_id, topic_hints)
    return {
        "message": "Material uploaded and indexed. Study resources are being prepared.",
        "material_id": material_id,
        "visibility": visibility,
        "processing_status": "indexed",
        "week_no": resolved_week,
        "download_url": f"/materials/{material_id}/download",
    }


@router.get("/materials/{material_id}/topics")
def get_material_topics(
    material_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    cur = db.cursor()
    cur.execute(
        """
        SELECT DISTINCT t.topic_id, t.course_id, t.session_id, t.week_no, t.topic_name
        FROM topics t
        JOIN document_chunks dc ON dc.topic_id = t.topic_id
        WHERE dc.material_id = ?
        ORDER BY t.week_no, t.topic_name
        """,
        (material_id,),
    )
    return {"material_id": material_id, "topics": rows_to_dicts(cur)}


@router.get("/materials/{material_id}/keypoints")
def get_material_keypoints(
    material_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    cur = db.cursor()
    cur.execute(
        """
        SELECT k.keypoint_id, k.material_id, k.topic_id, t.topic_name,
               k.chunk_id, dc.page_number, k.content
        FROM keypoints k
        LEFT JOIN topics t ON t.topic_id = k.topic_id
        LEFT JOIN document_chunks dc ON dc.chunk_id = k.chunk_id
        WHERE k.material_id = ?
        ORDER BY k.keypoint_id
        """,
        (material_id,),
    )
    return {"material_id": material_id, "keypoints": rows_to_dicts(cur)}


@router.get("/materials/{material_id}/summaries")
def get_material_summaries(
    material_id: int,
    summary_type: str | None = Query(None),
    user_id: int | None = Query(None),
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    if summary_type is not None and summary_type not in ("short", "detailed"):
        raise HTTPException(status_code=400, detail="Summary type must be 'short' or 'detailed'.")
    cur = db.cursor()
    query = """
    SELECT summary_id, COALESCE(user_id, 0) AS user_id, material_id,
           COALESCE(summary_type, 'short') AS summary_type,
           COALESCE(content, '') AS content, generated_at
        FROM summaries WHERE material_id = ?
    """
    params = [material_id]
    if summary_type:
        query += " AND summary_type = ?"
        params.append(summary_type)
    if user_id is not None:
        query += " AND user_id = ?"
        params.append(user_id)
    query += " ORDER BY generated_at DESC, summary_id DESC"
    cur.execute(query, params)
    return {"material_id": material_id, "summaries": rows_to_dicts(cur)}


@router.get("/materials/{material_id}/flashcards")
def get_material_flashcards(
    material_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    cur = db.cursor()
    cur.execute(
        """
        SELECT f.flashcard_id, f.course_id, COALESCE(f.topic_id, dc.topic_id) AS topic_id,
               COALESCE(t.topic_name, '') AS topic_name, f.chunk_id,
               COALESCE(dc.page_number, 1) AS page_number,
               COALESCE(f.text_statement, '') AS text_statement,
               COALESCE(f.answer, '') AS answer,
               COALESCE(f.category, 'Core concepts and definitions') AS category,
               f.created_at
        FROM flashcards f
        JOIN document_chunks dc ON dc.chunk_id = f.chunk_id
        LEFT JOIN topics t ON t.topic_id = COALESCE(f.topic_id, dc.topic_id)
        WHERE dc.material_id = ?
        ORDER BY f.flashcard_id
        """,
        (material_id,),
    )
    return {"material_id": material_id, "flashcards": rows_to_dicts(cur)}


@router.get("/materials/{material_id}/quizzes")
def get_material_quizzes(
    material_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    cur = db.cursor()
    cur.execute(
        """
        SELECT quiz_id, COALESCE(course_code, '') AS course_code,
               COALESCE(title, '') AS title, COALESCE(total_questions, 0) AS total_questions,
               COALESCE(difficulty_level, 'Mixed') AS difficulty_level,
               COALESCE(quiz_type, 'mcq') AS quiz_type, created_at
        FROM quizzes WHERE material_id = ? ORDER BY created_at DESC, quiz_id DESC
        """,
        (material_id,),
    )
    quizzes = rows_to_dicts(cur)
    for quiz in quizzes:
        cur.execute(
            """
            SELECT question_id, COALESCE(question_text, '') AS question_text FROM quiz_questions
            WHERE quiz_id = ? ORDER BY question_id
            """,
            (quiz["quiz_id"],),
        )
        questions = rows_to_dicts(cur)
        for question in questions:
            cur.execute(
                """
                SELECT option_id, COALESCE(option_text, '') AS option_text,
                       COALESCE(is_correct, 0) AS is_correct FROM quiz_options
                WHERE question_id = ? ORDER BY option_id
                """,
                (question["question_id"],),
            )
            question["options"] = rows_to_dicts(cur)
        quiz["questions"] = questions
    return {"material_id": material_id, "quizzes": quizzes}


@router.post("/materials/{material_id}/generate-resources")
def generate_material_resources(
    material_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    try:
        ensure_material_resources(db, material_id, summary_user_id=user.id)
    except Exception as exc:
        db.rollback()
        logger.exception("On-demand resource generation failed for material %s", material_id)
        try:
            record_material_resource_error(db, material_id, exc)
        except Exception:
            db.rollback()
            logger.exception("Could not save material generation status for %s", material_id)
        if isinstance(exc, HTTPException):
            raise
        raise HTTPException(
            status_code=503,
            detail="The study resources could not be prepared. Please try again in a moment.",
        ) from exc
    return {
        "material_id": material_id,
        "message": "Study resources are ready.",
    }


class ReviewMaterialPayload(BaseModel):
    approve: bool
    feedback: str | None = None


@router.get("/teachers/{teacher_id}/pending-reviews")
def get_pending_reviews(
    teacher_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if user.role.lower() != "admin" and (user.role.lower() != "teacher" or user.id != teacher_id):
        raise HTTPException(status_code=403, detail="You can only view your own review queue.")
    cur = db.cursor()
    cur.execute(
        """
        SELECT m.material_id, m.title, m.file_type, m.upload_date,
               c.course_code, c.course_name, a.section_name,
               s.sname AS student_name, s.roll_number
        FROM materials m
        JOIN allocations a ON a.allocation_id = m.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        JOIN students s ON s.student_id = m.uploaded_by
        WHERE a.teacher_id = ? AND m.visibility = 'pending_approval'
        ORDER BY m.upload_date DESC
        """,
        (teacher_id,),
    )
    return {"requests": rows_to_dicts(cur)}


@router.post("/materials/{material_id}/review")
def review_student_upload(
    material_id: int,
    payload: ReviewMaterialPayload,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    material = _authorize_material_access(db, material_id, user)
    if user.role.lower() != "admin" and (
        user.role.lower() != "teacher" or not bool(material["allocated_teacher"])
    ):
        raise HTTPException(status_code=403, detail="Only the course's allocated teacher or an admin can review materials.")
    if material["visibility"] != "pending_approval":
        raise HTTPException(status_code=409, detail="This material is not waiting for approval.")

    visibility = "public" if payload.approve else "private"
    cur = db.cursor()
    cur.execute(
        "UPDATE materials SET visibility = ? WHERE material_id = ?",
        (visibility, material_id),
    )
    if cur.rowcount == 0:
        raise HTTPException(status_code=404, detail="Material not found.")
    db.commit()

    collection = get_chroma()
    existing = collection.get(where={"material_id": material_id})
    if existing.get("ids"):
        updated_metadata = []
        for metadata in existing.get("metadatas") or []:
            updated_metadata.append({**metadata, "visibility": visibility})
        collection.update(ids=existing["ids"], metadatas=updated_metadata)
    return {"message": f"Material visibility set to {visibility}.", "visibility": visibility}


@router.delete("/materials/{material_id}")
def delete_material(
    material_id: int,
    user_id: int | None = Query(None),
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    if user_id is not None and user_id != user.id:
        raise HTTPException(status_code=403, detail="You can only delete materials for your own account.")
    cur = db.cursor()
    cur.execute("SELECT uploaded_by, file_url FROM materials WHERE material_id = ?", (material_id,))
    material = row_to_dict(cur)
    if not material:
        raise HTTPException(status_code=404, detail="Material not found.")
    is_uploader = material["uploaded_by"] is not None and int(material["uploaded_by"]) == user.id
    if not is_uploader and user.role.lower() != "admin":
        raise HTTPException(status_code=403, detail="Only the uploader or an admin can delete this material.")

    cur.execute(
        "UPDATE chat_history SET material_id = NULL, source_chunk_id = NULL WHERE material_id = ?",
        (material_id,),
    )
    cur.execute("DELETE FROM summaries WHERE material_id = ?", (material_id,))
    cur.execute("DELETE FROM keypoints WHERE material_id = ?", (material_id,))
    cur.execute(
        "DELETE FROM flashcards WHERE chunk_id IN (SELECT chunk_id FROM document_chunks WHERE material_id = ?)",
        (material_id,),
    )
    cur.execute("DELETE FROM quizzes WHERE material_id = ?", (material_id,))
    cur.execute("DELETE FROM document_chunks WHERE material_id = ?", (material_id,))
    cur.execute("DELETE FROM materials WHERE material_id = ?", (material_id,))
    db.commit()

    collection = get_chroma()
    existing = collection.get(where={"material_id": material_id})
    if existing.get("ids"):
        collection.delete(ids=existing["ids"])
    path = Path(material["file_url"]).resolve()
    if os.path.commonpath((str(UPLOAD_DIR.resolve()), str(path))) == str(UPLOAD_DIR.resolve()) and path.is_file():
        path.unlink()
    return {"status": "deleted", "material_id": material_id}
