import logging
import os
from pathlib import Path

import boto3
import pymysql
from botocore.exceptions import BotoCoreError, ClientError
from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse, HTMLResponse
from pydantic import BaseModel, Field

from db_config import connection_options

app = FastAPI(title="PulseSurvey API", version="1.0.0")
logger = logging.getLogger(__name__)
PAGE_DIR = Path(__file__).resolve().parent

SQS_QUEUE_URL = os.getenv("SQS_QUEUE_URL")
SQS_ENDPOINT_URL = os.getenv("SQS_ENDPOINT_URL")  # Left empty in AWS
AWS_REGION = os.getenv("AWS_REGION", "us-east-1")

sqs = boto3.client("sqs", region_name=AWS_REGION, endpoint_url=SQS_ENDPOINT_URL)


def get_db_connection():
    return pymysql.connect(
        **connection_options(), cursorclass=pymysql.cursors.DictCursor
    )


class SurveyInput(BaseModel):
    department: str = Field(..., max_length=50, example="Engineering")
    score: int = Field(..., ge=1, le=5, example=5)
    comment: str | None = Field(
        None, max_length=255, example="Team collaboration was great this week."
    )


@app.get("/", response_class=HTMLResponse)
@app.get("/user", response_class=HTMLResponse)
def serve_survey():
    return FileResponse(PAGE_DIR / "index.html", media_type="text/html")


@app.get("/manager", response_class=HTMLResponse)
def serve_manager():
    return FileResponse(PAGE_DIR / "manager.html", media_type="text/html")


@app.get("/health")
def health_check():
    try:
        with get_db_connection() as conn, conn.cursor() as cursor:
            cursor.execute("SELECT 1")
        return {"status": "healthy", "database": "connected"}
    except pymysql.MySQLError as e:
        logger.warning("Database health check failed", exc_info=True)
        raise HTTPException(status_code=503, detail="Database unavailable") from e


@app.post("/survey", status_code=202)
def submit_survey(payload: SurveyInput):
    try:
        sqs.send_message(
            QueueUrl=SQS_QUEUE_URL,
            MessageBody=payload.model_dump_json(),
        )
        return {"message": "Survey received and queued for processing."}
    except (BotoCoreError, ClientError) as e:
        logger.warning("Survey enqueue failed", exc_info=True)
        raise HTTPException(
            status_code=503, detail="Survey submission unavailable"
        ) from e


@app.get("/dashboard")
def get_dashboard():
    conn = get_db_connection()
    try:
        with conn.cursor() as cursor:
            cursor.execute("""
                SELECT
                    department,
                    COUNT(*) as total_responses,
                    ROUND(AVG(score), 2) as avg_score,
                    SUM(CASE WHEN sentiment = 'Positive' THEN 1 ELSE 0 END) as positive_count,
                    SUM(CASE WHEN sentiment = 'Neutral' THEN 1 ELSE 0 END) as neutral_count,
                    SUM(CASE WHEN sentiment = 'Needs Attention' THEN 1 ELSE 0 END) as attention_count
                FROM surveys
                GROUP BY department
            """)
            summary = cursor.fetchall()
        return {"departments": summary}
    finally:
        conn.close()
