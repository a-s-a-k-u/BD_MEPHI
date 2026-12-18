import psycopg2
import random

from connection import configure

def generate_payment():
    try:
        conn = psycopg2.connect(**configure)
        cursor = conn.cursor()


        amounts = [500.00, 1500.00, 2000.00, 4000.00, 6000.00]
        methods = ["сбп", "банковская_карта", "лицевой_счет", "квитанция"]
        for i in range(1, 31):
            status = "проведен"
            currency = "RUB"
            amount = amounts[i % len(amounts)] + (500 if i == 6 else 0)
            payment_date = f"2026-02-{(i % 28) + 1:02d} 16:20:00+03"
            payment_method = random.choice(methods)
            user_id = ((i - 1) % 50) + 1

            cursor.execute(
                """
                INSERT INTO Платеж (id, Статус, Валюта, Сумма, Дата_платежа, Способ_оплаты, Пользователь_id)
                VALUES (%s, %s, %s, %s, %s, %s, %s);
                """,
                (i, status, currency, amount, payment_date, payment_method, user_id)
            )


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
    generate_payment()
