from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app.config import DAILY_STREAK_GOAL_SECONDS
from app.security import CurrentUser, current_user as get_current_user
from database import get_db, row_to_dict, rows_to_dicts
from routers.materials import _authorize_material_access

router = APIRouter(tags=["Academic"])


class ToggleTopicRequest(BaseModel):
    allocation_id: int
    topic_id: int
    is_taught: bool


class BulkToggleModuleRequest(BaseModel):
    allocation_id: int
    topic_ids: list[int]
    is_taught: bool


class StudyTimeSyncRequest(BaseModel):
    added_seconds: int = Field(..., ge=0, le=3600)


def _sync_study_time(db, student_id: int, added_seconds: int):
    cur = db.cursor()
    cur.execute("SELECT student_id FROM students WHERE student_id = ?", (student_id,))
    if not cur.fetchone():
        raise HTTPException(status_code=404, detail="Student not found.")
    cur.execute(
        """
        EXEC dbo.sp_sync_study_time
            @student_id = ?, @added_seconds = ?, @goal_seconds = ?
        """,
        (student_id, added_seconds, DAILY_STREAK_GOAL_SECONDS),
    )
    row = cur.fetchone()
    db.commit()
    return row


@router.get("/students/{student_id}/courses")
def get_student_courses(student_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT a.allocation_id, c.course_id, c.course_code, c.course_name,
               a.section_name, t.tname AS instructor_name,
               (SELECT COUNT(*) FROM materials m
                WHERE m.allocation_id = a.allocation_id AND m.visibility = 'public') AS materials_count,
               (SELECT COUNT(*) FROM topics tp
                WHERE tp.course_id = c.course_id AND tp.session_id = oc.session_id) AS total_topics,
               (SELECT COUNT(*) FROM covered_topics ct
                WHERE ct.allocation_id = a.allocation_id AND ct.is_taught = 1) AS taught_topics
        FROM enrollments e
        JOIN allocations a ON a.allocation_id = e.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        LEFT JOIN teachers t ON t.teacher_id = a.teacher_id
        WHERE e.student_id = ?
        ORDER BY c.course_code
        """,
        (student_id,),
    )
    return {"courses": rows_to_dicts(cur)}


@router.get("/teachers/{teacher_id}/allocations")
def get_teacher_allocations(teacher_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT a.allocation_id, c.course_id, c.course_code, c.course_name,
               oc.session_id, a.section_name,
               (SELECT COUNT(*) FROM materials m WHERE m.allocation_id = a.allocation_id) AS materials_count,
               (SELECT COUNT(*) FROM topics tp
                WHERE tp.course_id = c.course_id AND tp.session_id = oc.session_id) AS total_topics,
               (SELECT COUNT(*) FROM covered_topics ct
                WHERE ct.allocation_id = a.allocation_id AND ct.is_taught = 1) AS taught_topics
        FROM allocations a
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        WHERE a.teacher_id = ?
        ORDER BY c.course_code, a.section_name
        """,
        (teacher_id,),
    )
    allocations = rows_to_dicts(cur)
    for allocation in allocations:
        total = allocation["total_topics"] or 0
        taught = allocation["taught_topics"] or 0
        allocation["taught_percentage"] = round(taught * 100 / total) if total else 0
    return {"allocations": allocations}


@router.get("/allocations/{allocation_id}/topics")
def get_allocation_topics(allocation_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT tp.topic_id, tp.course_id, tp.session_id, tp.topic_name AS title,
               tp.week_no, CAST(ISNULL(ct.is_taught, 0) AS BIT) AS is_taught,
               ct.covered_at AS taught_at
        FROM allocations a
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN topics tp ON tp.course_id = oc.course_id AND tp.session_id = oc.session_id
        LEFT JOIN covered_topics ct
            ON ct.topic_id = tp.topic_id AND ct.allocation_id = a.allocation_id
        WHERE a.allocation_id = ?
        ORDER BY tp.week_no, tp.topic_id
        """,
        (allocation_id,),
    )
    return {"topics": rows_to_dicts(cur)}


def _set_topic_status(db, allocation_id: int, topic_id: int, is_taught: bool) -> None:
    cur = db.cursor()
    cur.execute(
        """
        SELECT 1
        FROM allocations a
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN topics tp ON tp.course_id = oc.course_id AND tp.session_id = oc.session_id
        WHERE a.allocation_id = ? AND tp.topic_id = ?
        """,
        (allocation_id, topic_id),
    )
    if not cur.fetchone():
        raise HTTPException(status_code=404, detail="Topic not found for this course allocation.")
    taught_bit = int(is_taught)
    cur.execute(
        """
        MERGE covered_topics AS target
        USING (SELECT ? AS topic_id, ? AS allocation_id) AS source
        ON target.topic_id = source.topic_id AND target.allocation_id = source.allocation_id
        WHEN MATCHED THEN
            UPDATE SET is_taught = ?, covered_at = CASE WHEN ? = 1 THEN GETDATE() ELSE NULL END
        WHEN NOT MATCHED THEN
            INSERT (topic_id, allocation_id, is_taught, covered_at)
            VALUES (?, ?, ?, CASE WHEN ? = 1 THEN GETDATE() ELSE NULL END);
        """,
        (
            topic_id,
            allocation_id,
            taught_bit,
            taught_bit,
            topic_id,
            allocation_id,
            taught_bit,
            taught_bit,
        ),
    )


@router.post("/topics/toggle")
def toggle_topic(payload: ToggleTopicRequest, db=Depends(get_db)):
    _set_topic_status(db, payload.allocation_id, payload.topic_id, payload.is_taught)
    db.commit()
    return {
        "message": "Topic status updated.",
        "allocation_id": payload.allocation_id,
        "topic_id": payload.topic_id,
        "is_taught": payload.is_taught,
    }


@router.post("/topics/toggle-bulk")
def toggle_topics_bulk(payload: BulkToggleModuleRequest, db=Depends(get_db)):
    try:
        for topic_id in payload.topic_ids:
            _set_topic_status(db, payload.allocation_id, topic_id, payload.is_taught)
        db.commit()
    except Exception:
        db.rollback()
        raise
    return {"message": f"Updated {len(payload.topic_ids)} topics."}


@router.get("/students/{student_id}/dashboard")
def get_student_dashboard(student_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT TOP 1 session_id, session_name, start_date, end_date
        FROM sessions WHERE is_active = 1
        ORDER BY session_id DESC
        """
    )
    session = row_to_dict(cur)
    cur.execute(
        """
        SELECT TOP 1 a.allocation_id, c.course_id, c.course_code, c.course_name,
               a.section_name, tp.topic_name AS latest_topic_name, tp.week_no
        FROM enrollments e
        JOIN allocations a ON a.allocation_id = e.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        LEFT JOIN covered_topics ct ON ct.allocation_id = a.allocation_id AND ct.is_taught = 1
        LEFT JOIN topics tp ON tp.topic_id = ct.topic_id
        WHERE e.student_id = ?
        ORDER BY ct.covered_at DESC, c.course_code
        """,
        (student_id,),
    )
    continue_learning = row_to_dict(cur)
    cur.execute(
        """
        SELECT AVG(CAST(total_score AS FLOAT))
        FROM quiz_attempts WHERE student_id = ?
        """,
        (student_id,),
    )
    quiz_row = cur.fetchone()
    quiz_average = round(float(quiz_row[0]), 1) if quiz_row and quiz_row[0] is not None else None
    cur.execute(
        "SELECT COALESCE(SUM(active_seconds), 0) FROM daily_study_logs WHERE student_id = ?",
        (student_id,),
    )
    active_seconds = int(cur.fetchone()[0])
    cur.execute(
        """
        SELECT TOP 5 m.material_id, m.title, m.file_type, m.total_pages,
               m.upload_date, c.course_code, c.course_name
        FROM materials m
        JOIN allocations a ON a.allocation_id = m.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        JOIN enrollments e ON e.allocation_id = a.allocation_id
        WHERE e.student_id = ? AND (m.visibility = 'public' OR m.uploaded_by = ?)
        ORDER BY m.upload_date DESC
        """,
        (student_id, student_id),
    )
    return {
        "session": session,
        "continue_learning": continue_learning,
        "quiz_average": quiz_average,
        "total_active_study_seconds": active_seconds,
        "recent_materials": rows_to_dicts(cur),
    }


@router.get("/students/{student_id}/profile")
def get_student_profile(student_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT u.user_id, u.email, s.sname AS full_name, s.roll_number,
               s.semester_no, s.section_name, d.dept_name AS department
        FROM users u
        JOIN students s ON s.student_id = u.user_id
        LEFT JOIN departments d ON d.dept_id = s.dept_id
        WHERE u.user_id = ?
        """,
        (student_id,),
    )
    profile = row_to_dict(cur)
    if not profile:
        raise HTTPException(status_code=404, detail="Student profile not found.")
    streak = _sync_study_time(db, student_id, 0)
    cur.execute(
        "SELECT COALESCE(SUM(active_seconds), 0) FROM daily_study_logs WHERE student_id = ?",
        (student_id,),
    )
    total_active_seconds = int(cur.fetchone()[0])
    return {
        "profile": profile,
        "stats": {
            "total_active_study_seconds": total_active_seconds,
            "streak_days": int(streak[4]) if streak else 0,
        },
    }


@router.get("/students/{student_id}/study-time")
def get_student_study_time(student_id: int, db=Depends(get_db)):
    streak = _sync_study_time(db, student_id, 0)
    cur = db.cursor()
    cur.execute(
        """
        SELECT CAST(study_date AS VARCHAR(10)) AS study_date,
               DATENAME(WEEKDAY, study_date) AS day_name,
               active_seconds, goal_met
        FROM daily_study_logs
        WHERE student_id = ?
          AND study_date >= DATEADD(DAY, -6, CAST(GETDATE() AS DATE))
        ORDER BY study_date
        """,
        (student_id,),
    )
    logs = [
        {
            "date": row[0],
            "day": row[1][:3],
            "active_seconds": int(row[2]),
            "goal_met": bool(row[3]),
        }
        for row in cur.fetchall()
    ]
    cur.execute(
        "SELECT AVG(CAST(quiz_average AS FLOAT)) FROM student_progress WHERE student_id = ?",
        (student_id,),
    )
    quiz = cur.fetchone()
    return {
        "today_study_seconds": int(streak[2]) if streak else 0,
        "weekly_study_seconds": sum(log["active_seconds"] for log in logs),
        "streak_days": int(streak[4]) if streak else 0,
        "daily_study_bars": logs,
        "quiz_average": round(float(quiz[0]), 1) if quiz and quiz[0] is not None else 0.0,
        "goal_seconds": DAILY_STREAK_GOAL_SECONDS,
        "daily_goal_seconds": DAILY_STREAK_GOAL_SECONDS,
    }


@router.post("/students/{student_id}/study-time/sync")
def sync_student_study_time(
    student_id: int,
    payload: StudyTimeSyncRequest,
    db=Depends(get_db),
):
    row = _sync_study_time(db, student_id, payload.added_seconds)
    if not row:
        raise HTTPException(status_code=404, detail="Student study log was not found.")
    return {
        "student_id": row[0],
        "study_date": str(row[1]),
        "today_seconds": int(row[2]),
        "goal_met": bool(row[3]),
        "current_streak": int(row[4]),
        "goal_seconds": DAILY_STREAK_GOAL_SECONDS,
        "daily_goal_seconds": DAILY_STREAK_GOAL_SECONDS,
    }


@router.get("/students/{student_id}/progress")
def get_student_progress(student_id: int, db=Depends(get_db)):
    return get_student_study_time(student_id, db)


@router.get("/materials/{material_id}")
def get_material_detail(
    material_id: int,
    user: CurrentUser = Depends(get_current_user),
    db=Depends(get_db),
):
    _authorize_material_access(db, material_id, user)
    cur = db.cursor()
    cur.execute(
        """
        SELECT m.material_id, m.allocation_id, m.uploaded_by, m.title,
               m.file_type, m.total_pages, m.week_no,
               m.processing_status, m.error_message, m.visibility, m.upload_date,
               c.course_code, c.course_name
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
        raise HTTPException(status_code=404, detail="Material not found.")
    cur.execute(
        """
        SELECT page_number, chunk_text
        FROM document_chunks
        WHERE material_id = ?
        ORDER BY page_number, chunk_index
        """,
        (material_id,),
    )
    page_text: dict[int, list[str]] = {}
    for row in cur.fetchall():
        page_text.setdefault(int(row[0] or 1), []).append(str(row[1] or ""))
    material["pages"] = [
        "\n\n".join(parts) for _, parts in sorted(page_text.items())
    ]
    material["extracted_text"] = "\n\n".join(material["pages"])
    material["download_url"] = f"/materials/{material_id}/download"
    return material
