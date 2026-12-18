import psycopg2
import random

from connection import configure

def generate_interdept_response():
    try:
        conn = psycopg2.connect(**configure)
        cursor = conn.cursor()


        statuses = ["получен", "принят"]


        for i in range(1, 26):
            status = random.choice(statuses)
            responded_at = f"2026-02-{(i % 28) + 1:02d} 12:45:00+03"
            content = f"Официальный ответ СМЭВ на запрос №{i}: сведения подтверждены"
            request_id = i
            department_id = ((i - 1) % 5) + 6

            cursor.execute(
                """
                INSERT INTO Ответ_на_запрос (id, Статус, Дата_и_время_ответа, Содержание, Запрос_id, Ведомство_id, Проверен_в)
                VALUES (%s, %s, %s, %s, %s, %s, %s);
                """,
                (i, status, responded_at, content, request_id, department_id, responded_at if status == "принят" else None)
            )

        cursor.execute('''
            INSERT INTO Ответ_на_запрос
                (id, Статус, Дата_и_время_ответа, Содержание, Запрос_id, Ведомство_id)
            SELECT 26, 'получен', Дата_и_время_ответа + interval '1 hour', 'Уточнение', 1, Ведомство_id
            FROM Ответ_на_запрос WHERE id=1
        ''')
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
    generate_interdept_response()
