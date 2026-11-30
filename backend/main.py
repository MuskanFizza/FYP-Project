import os

os.environ.setdefault("HF_HUB_OFFLINE", "1")
os.environ.setdefault("TRANSFORMERS_OFFLINE", "1")


from fastapi import FastAPI, Depends
from fastapi.security import HTTPBearer

bearer_scheme = HTTPBearer(auto_error=False)
app = FastAPI(title="CurioCortex API", version= "1.0.0", dependencies=[Depends(bearer_scheme)])

import logging

import pyodbc
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from routers import auth, academic, materials, ai_study, admin

# Run with: uvicorn main:app --host 0.0.0.0 --port 8000 --workers 1

logger = logging.getLogger("curiocortex.api")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
@app.get("/health")
def health_check():
    return {"status": "ok"}


@app.exception_handler(pyodbc.Error)
async def database_error_handler(request: Request, exc: pyodbc.Error):
    logger.exception("Database request failed")
    return JSONResponse(
        status_code=503,
        content={"detail": "The database is temporarily unavailable. Please try again later."},
    )


@app.exception_handler(Exception)
async def unexpected_error_handler(request: Request, exc: Exception):
    logger.exception("Unexpected request failure")
    return JSONResponse(
        status_code=500,
        content={"detail": "Something went wrong while processing your request. Please try again later."},
    )


app.include_router(auth.router)
app.include_router(academic.router)
app.include_router(materials.router)
app.include_router(ai_study.router)
app.include_router(ai_study.practice_history_router)
app.include_router(admin.router)















