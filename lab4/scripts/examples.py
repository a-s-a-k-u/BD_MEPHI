from datetime import datetime, timedelta, timezone

import psycopg2

from connection import configure


def generate_examples():
    # Две услуги для рейтинга, незакрытые заявления без документов
    # и два возврата одного заявления на доработку.
    conn = psycopg2.connect(**configure)
    try:
        with conn, conn.cursor() as cur:
            event_id = 81
            today = datetime.now(timezone.utc).replace(microsecond=0)
            for i in range(41, 81):
                reg = 1 if i <= 60 else 2
                submitted = today - timedelta(days=i)
                states = ["Зарегистрировано", "На проверке"]
                if i == 41:
                    states += ["На доработке", "На проверке", "На доработке", "На проверке"]
                if i % 3 == 0:
                    states.append("Одобрено")
                cur.execute("""
                    INSERT INTO Заявление
                    (id, Номер, Пользователь_id, Регламент_id, Дата_и_время_подачи, Состав_запроса, Статус)
                    VALUES (%s,%s,%s,%s,%s,%s,%s)
                """, (i, f"DEMO-{i}", 11 + i % 30, reg, submitted, "Запрос услуги", states[-1]))
                for n, state in enumerate(states):
                    cur.execute("""
                        INSERT INTO Событие_статуса
                        (id, Статус_из, Статус_в, Дата_и_время_события, Заявление_id, Ведомство_id, Пользователь_id, Срок_исполнения)
                        SELECT %s,%s,%s,%s,%s,у.Ведомство_id,1,%s::date + р.Срок_проверки_дней
                        FROM Регламент р JOIN Услуга у ON у.id=р.Услуга_id WHERE р.id=%s
                    """, (event_id, states[n-1] if n else None, state,
                          submitted + timedelta(days=n), i, submitted + timedelta(days=n), reg))
                    event_id += 1
    finally:
        conn.close()
