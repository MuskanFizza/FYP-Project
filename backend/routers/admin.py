from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from pydantic import BaseModel, field_validator
from database import get_db, row_to_dict, rows_to_dicts
from app.security import require_admin
from routers.materials import index_material_file
from app.services.material_pipeline import process_material_resources

router = APIRouter(
    prefix="/admin",
    tags=["Admin Oversight"],
    dependencies=[Depends(require_admin)],
)


class UserStatusPayload(BaseModel):
    status: str  # active | suspended

    @field_validator("status")
    @classmethod
    def validate_status(cls, value: str) -> str:
        normalized = value.lower()
        if normalized not in ("active", "suspended"):
            raise ValueError("Status must be active or suspended.")
        return normalized


@router.get("/dashboard")
def get_admin_dashboard(db=Depends(get_db)):
    cur = db.cursor()
    cur.execute("SELECT COUNT(*) FROM users WHERE role = 'student' AND status = 'active'")
    students = cur.fetchone()[0]
    cur.execute("SELECT COUNT(*) FROM users WHERE role = 'teacher' AND status = 'active'")
    teachers = cur.fetchone()[0]
    cur.execute("SELECT COUNT(*) FROM materials")
    materials = cur.fetchone()[0]
    cur.execute("SELECT COUNT(*) FROM materials WHERE processing_status = 'failed'")
    failed_materials = cur.fetchone()[0]

    return {
        "active_students": students,
        "active_teachers": teachers,
        "total_materials": materials,
        "failed_materials": failed_materials,
    }


@router.get("/users")
def list_all_users(db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT u.user_id, u.email, u.role, u.status,
               COALESCE(s.sname, t.tname, a.aname) AS full_name,
               COALESCE(s.roll_number, t.employee_id, a.access_level) AS identifier
        FROM users u
        LEFT JOIN students s ON s.student_id = u.user_id
        LEFT JOIN teachers t ON t.teacher_id = u.user_id
        LEFT JOIN admins a ON a.admin_id = u.user_id
        ORDER BY u.role, u.user_id
        """
    )
    return {"users": rows_to_dicts(cur)}


@router.patch("/users/{user_id}/status")
def toggle_user_status(user_id: int, payload: UserStatusPayload, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute("UPDATE users SET status = ? WHERE user_id = ?", (payload.status, user_id))
    if cur.rowcount == 0:
        raise HTTPException(status_code=404, detail="User not found.")
    db.commit()
    return {"message": f"User {user_id} status updated to {payload.status}"}


@router.get("/allocations")
def list_all_allocations(db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT a.allocation_id, c.course_code, c.course_name, a.section_name,
               t.tname AS teacher_name, t.employee_id
        FROM allocations a
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        LEFT JOIN teachers t ON t.teacher_id = a.teacher_id
        ORDER BY c.course_code, a.section_name
        """
    )
    return {"allocations": rows_to_dicts(cur)}


@router.get("/materials")
def list_all_materials_diagnostics(db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT m.material_id, m.title, m.file_type, m.visibility,
               m.processing_status, m.total_pages, m.upload_date,
               c.course_code, a.section_name
        FROM materials m
        JOIN allocations a ON a.allocation_id = m.allocation_id
        JOIN offered_courses oc ON oc.offered_id = a.offered_id
        JOIN courses c ON c.course_id = oc.course_id
        ORDER BY m.upload_date DESC
        """
    )
    return {"materials": rows_to_dicts(cur)}


@router.post("/materials/{material_id}/reindex")
def reindex_material(
    material_id: int,
    background_tasks: BackgroundTasks,
    db=Depends(get_db),
):
    cur = db.cursor()
    cur.execute(
        """
        SELECT material_id, allocation_id, file_url, file_type, visibility, week_no
        FROM materials WHERE material_id = ?
        """,
        (material_id,),
    )
    mat = row_to_dict(cur)
    if not mat:
        raise HTTPException(status_code=404, detail="Material not found")
    if mat["week_no"] is None:
        raise HTTPException(
            status_code=400,
            detail="Please provide a lecture week number before re-indexing this material.",
        )

    index_material_file(
        db=db,
        material_id=mat["material_id"],
        allocation_id=mat["allocation_id"],
        file_path=mat["file_url"],
        db_file_type=mat["file_type"],
        visibility=mat["visibility"],
        week_no=mat["week_no"],
    )
    background_tasks.add_task(process_material_resources, material_id)
    return {"message": "Material re-indexed successfully", "processing_status": "indexed"}