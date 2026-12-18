from pathlib import Path
import psycopg2

from connection import configure


def create_tables():
    try:
        conn = psycopg2.connect(**configure)
        cursor = conn.cursor()

        schema = Path(__file__).resolve().parents[1] / "schema.sql"
        cursor.execute(schema.read_text(encoding="utf-8"))
        conn.commit()

    except Exception as e:
        print(f"Error -> {e}")
        if 'conn' in locals():
            conn.rollback()
        raise
    finally:
        if 'cursor' in locals():
            cursor.close()
        if 'conn' in locals():
            conn.close()

if __name__ == "__main__":
    create_tables()
