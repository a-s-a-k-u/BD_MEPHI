import psycopg2

from connection import configure


def check_audit():
    # После загрузки каждая исходная запись должна иметь запись об INSERT.
    conn = psycopg2.connect(**configure)
    try:
        with conn.cursor() as cur:
            cur.execute("""
                WITH Источники AS (
                    SELECT 'Событие_статуса' AS Тип, id FROM Событие_статуса
                    UNION ALL SELECT 'Межвед_запрос', id FROM Межвед_запрос
                    UNION ALL SELECT 'Решение_по_жалобе', id FROM Решение_по_жалобе
                )
                SELECT count(*) FROM Источники и WHERE NOT EXISTS (
                    SELECT 1 FROM Журнал_аудита ж
                    WHERE ж.Тип_действия='INSERT' AND ж.Тип_сущности=и.Тип AND ж.Запись_id=и.id
                )
            """)
            if cur.fetchone()[0]:
                raise RuntimeError("В журнале пропущены операции")
    finally:
        conn.close()


if __name__ == "__main__":
    check_audit()
