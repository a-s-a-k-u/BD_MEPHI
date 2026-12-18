import psycopg2

from connection import configure

def generate_accrual_payment():
    try:
        conn = psycopg2.connect(**configure)
        cursor = conn.cursor()


        amounts = [500.00, 1500.00, 2000.00, 4000.00, 6000.00]

        for i in range(1, 31):  # связь E13 - E14
            accrual_id = i
            payment_id = i
            paid_amount = amounts[i % len(amounts)] / (2 if i % 3 == 1 else 1)
            paid_at = f"2026-02-{(i % 28) + 1:02d} 16:21:00+03"
            is_closing = (i % 3 != 1)

            # PK (Начисление_id, Платёж_id)
            cursor.execute(
                """
                INSERT INTO Оплата_начисления (Начисление_id, Платёж_id, Сумма_оплаты, Дата_оплаты, Признак_закрытия)
                VALUES (%s, %s, %s, %s, %s);
                """,
                (accrual_id, payment_id, paid_amount, paid_at, is_closing)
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
