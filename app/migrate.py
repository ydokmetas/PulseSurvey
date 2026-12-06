import time

import pymysql

from db_config import connection_options


def run_migration():
    options = connection_options()
    for attempt in range(10):
        try:
            with pymysql.connect(**options) as conn, conn.cursor() as cursor:
                cursor.execute("""
                    CREATE TABLE IF NOT EXISTS surveys (
                        id INT AUTO_INCREMENT PRIMARY KEY,
                        department VARCHAR(50) NOT NULL,
                        score INT NOT NULL,
                        sentiment VARCHAR(20) NOT NULL,
                        comment VARCHAR(255),
                        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                    );
                """)
                conn.commit()
            print("Migration successful: 'surveys' table is ready.")
            return
        except pymysql.MySQLError as e:
            print(f"Waiting for database ({attempt + 1}/10): {e}")
            time.sleep(3)
    raise RuntimeError("Could not connect to the database!")


if __name__ == "__main__":
    run_migration()
