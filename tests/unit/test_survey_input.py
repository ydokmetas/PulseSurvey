import unittest
from unittest.mock import patch

from pydantic import ValidationError

# Loading the app creates an SQS client. Unit tests run without AWS credentials.
with patch("boto3.client"):
    from app.main import SurveyInput


class SurveyInputTests(unittest.TestCase):
    def test_accepts_text_at_database_limits(self):
        survey = SurveyInput(department="é" * 50, score=5, comment="é" * 255)

        self.assertEqual(len(survey.department), 50)
        self.assertEqual(len(survey.comment), 255)

    def test_rejects_text_above_database_limits(self):
        valid = {"department": "Engineering", "score": 5}
        for field, limit in (("department", 50), ("comment", 255)):
            with self.subTest(field=field):
                with self.assertRaises(ValidationError) as error:
                    SurveyInput.model_validate({**valid, field: "é" * (limit + 1)})

                details = error.exception.errors()
                self.assertEqual(len(details), 1)
                self.assertEqual(details[0]["loc"], (field,))
                self.assertEqual(details[0]["type"], "string_too_long")

    def test_preserves_optional_comment(self):
        self.assertIsNone(SurveyInput(department="Engineering", score=5).comment)
