import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from db_config import connection_options


class DatabaseConfigTests(unittest.TestCase):
    def test_connection_credentials_come_from_files(self):
        with tempfile.TemporaryDirectory() as directory:
            username = Path(directory) / "user"
            password = Path(directory) / "password"
            username.write_text("test-user\n", encoding="utf-8")
            password.write_text("test-password\n", encoding="utf-8")
            settings = {
                "DB_HOST": "mysql",
                "DB_NAME": "pulsesurvey_db",
                "DB_USER_FILE": str(username),
                "DB_PASSWORD_FILE": str(password),
            }
            with patch.dict(os.environ, settings, clear=True):
                options = connection_options()
                self.assertEqual(options["user"], "test-user")
                self.assertEqual(options["password"], "test-password")

                password.write_text("\n", encoding="utf-8")
                with self.assertRaisesRegex(RuntimeError, "Empty credential file"):
                    connection_options()

                password.unlink()
                with self.assertRaisesRegex(RuntimeError, "Missing credential file"):
                    connection_options()
