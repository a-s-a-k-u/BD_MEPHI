-- 1. Оплата: свободная пара начисление 1 / платеж 6, 100 рублей.
DO $$
DECLARE v numeric;
BEGIN
  BEGIN
    INSERT INTO "Оплата_начисления"
      ("Начисление_id","Платёж_id","Сумма_оплаты","Дата_оплаты","Признак_закрытия")
    VALUES (1,6,100,now(),false);
    SELECT "Сумма_оплаты" INTO v FROM "Оплата_начисления"
    WHERE "Начисление_id"=1 AND "Платёж_id"=6;
    IF v<>100 THEN RAISE EXCEPTION 'verification_failed'; END IF;
    RAISE NOTICE 'SUCCESS payment: row exists, amount %',v;
    RAISE EXCEPTION 'test_rollback';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM<>'test_rollback' THEN RAISE; END IF;
  END;
END $$;
SELECT count(*) AS rows_after_rollback FROM "Оплата_начисления"
WHERE "Начисление_id"=1 AND "Платёж_id"=6;
