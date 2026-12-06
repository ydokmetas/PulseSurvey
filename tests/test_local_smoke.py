"""Exercise the running API, SQS queue, worker, and database."""

import json
import os
import time
import unittest
from urllib.request import Request, urlopen
from uuid import uuid4

REMOTE_URL = os.getenv("PULSESURVEY_SMOKE_URL")
BASE_URL = REMOTE_URL or "http://127.0.0.1:8000"


def request_json(path, payload=None, *, timeout=5):
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    request = Request(
        BASE_URL + path,
        data=data,
        headers={"Content-Type": "application/json"} if data is not None else {},
    )
    with urlopen(request, timeout=timeout) as response:
        return response.status, json.load(response)


class LocalSmokeTest(unittest.TestCase):
    def test_survey_reaches_dashboard(self):
        status, health = request_json("/health")
        self.assertEqual(status, 200)
        self.assertEqual(health["database"], "connected")

        department = (
            os.environ["PULSESURVEY_SMOKE_DEPARTMENT"]
            if REMOTE_URL
            else f"Smoke-test-{uuid4().hex}"
        )
        passed = False
        try:
            status, _ = request_json("/survey", {"department": department, "score": 5})
            self.assertEqual(status, 202)

            deadline = time.monotonic() + 30
            while (remaining := deadline - time.monotonic()) > 0:
                status, dashboard = request_json(
                    "/dashboard", timeout=min(remaining, 5)
                )
                self.assertEqual(status, 200)
                row = next(
                    (
                        item
                        for item in dashboard["departments"]
                        if item["department"] == department
                    ),
                    None,
                )
                if row is not None:
                    self.assertEqual(row["total_responses"], 1)
                    self.assertEqual(row["avg_score"], 5)
                    self.assertEqual(row["positive_count"], 1)
                    self.assertEqual(row["neutral_count"], 0)
                    self.assertEqual(row["attention_count"], 0)
                    passed = True
                    return
                time.sleep(min(0.5, max(0, deadline - time.monotonic())))

            self.fail(
                f"{department} was queued but did not reach the dashboard within 30 seconds. "
                "Check the API and worker logs."
            )
        finally:
            if passed and not REMOTE_URL:
                import pymysql

                from db_config import connection_options

                with pymysql.connect(**connection_options()) as conn:
                    with conn.cursor() as cursor:
                        cursor.execute(
                            "DELETE FROM surveys WHERE department = %s", (department,)
                        )
                    conn.commit()


if __name__ == "__main__":
    unittest.main(verbosity=2)
