from collections import defaultdict
from datetime import datetime, timedelta, timezone
from random import Random

import psycopg2
from psycopg2.extras import execute_values

from connection import configure


def generate_examples(total=1000):
    # Заявления 1–40 оставляем для тестов ЛР6.
    rng = Random(88)
    today = datetime.now(timezone.utc).replace(microsecond=0)
    rows = defaultdict(list)
    conn = psycopg2.connect(**configure)
    try:
        with conn, conn.cursor() as cur:
            cur.execute("""
                SELECT р.id, у.Ведомство_id, у.Стоимость, р.Срок_оказания_дней
                FROM Регламент р JOIN Услуга у ON у.id=р.Услуга_id ORDER BY р.id
            """)
            services = cur.fetchall()
            for i in range(41, total + 1):
                reg, dept, price, limit = rng.choice(services)
                user = rng.randint(11, 40)
                age = rng.randint(8, 400)
                start = today - timedelta(days=age, minutes=i)
                active = rng.random() < 0.25
                missing = active and rng.random() < 0.18
                no_version = active and not missing and rng.random() < 0.2
                changes = 0 if missing or no_version else rng.choice([0, 0, 0, 1, 2, 3])
                history = [(0, "Зарегистрировано"), (1, "На проверке")]
                for k in range(changes):
                    history.extend([(2+k*2, "На доработке"), (3+k*2, "На проверке")])
                duration = max(history[-1][0]+1, rng.randint(2, 2*limit))
                if not active and duration <= age:
                    history.append((duration, rng.choice(["Одобрено"]*4 + ["Отказано"])))
                status = history[-1][1]
                rows["Заявление"].append((i, f"DEMO-{i}", user, reg, start, "Запрос услуги", status))
                previous = None
                for day, state in history:
                    stamp = start + timedelta(days=day)
                    event_id = 81 + len(rows["Событие_статуса"])
                    rows["Событие_статуса"].append((event_id, previous, state, stamp,
                        stamp.date()+timedelta(days=1), i, dept, dept))
                    previous = state

                if not missing:
                    for doc in (1, 2):
                        name = f"Требование п.{doc} регламента №{reg}"
                        rows["Документ_заявления"].append((doc, i, start.date(), name, "Справка"))
                        if no_version and doc == 1:
                            continue
                        versions = [start] + [start + timedelta(days=2+k*2, hours=4)
                                             for k in range(changes) if doc == 1]
                        for v, stamp in enumerate(versions, 1):
                            rows["Версия_документа"].append((v, doc, i, f"Документ {i}/{doc} v{v}", stamp, user))

                if rng.random() < 0.7:
                    sent = start + timedelta(hours=5)
                    waiting = active and rng.random() < 0.35
                    receiver = dept % 10 + 1
                    rows["Межвед_запрос"].append((i, "отправлен" if waiting else "исполнен",
                        f"REQ-{i}", sent, "Проверка сведений", i, dept, None, dept, receiver))
                    if not waiting:
                        received = sent + timedelta(hours=6)
                        rows["Ответ_на_запрос"].append((i, "принят", received,
                            received + timedelta(hours=1), "Подтверждено", i, receiver))

                if price:
                    rows["Начисление"].append((i, "RUB", "Госпошлина", price, start.date(),
                        "оплачено", i, dept))
                    paid = start + timedelta(hours=2)
                    rows["Платеж"].append((i, "проведен", "RUB", price, paid, "сбп", user))
                    rows["Оплата_начисления"].append((i, i, price, paid, True))

                if status == "Отказано" and duration + 1 <= age:
                    filed = start + timedelta(days=duration+1)
                    resolved = duration + 6 <= age and rng.random() < 0.8
                    rows["Жалоба"].append((i, f"C-{i}", filed, "Пересмотр отказа",
                        filed.date()+timedelta(days=30), "Отказ",
                        "Рассмотрена" if resolved else "на_рассмотрении", user, dept, i))
                    if resolved:
                        decision = rng.choice(["отказать", "удовлетворить_частично", "удовлетворить_полностью"])
                        rows["Решение_по_жалобе"].append((i, decision, "Решение по жалобе",
                            filed+timedelta(days=rng.randint(1,5)), dept, i))

            for table, data in rows.items():
                execute_values(cur, f"INSERT INTO {table} VALUES %s", data)
    finally:
        conn.close()
