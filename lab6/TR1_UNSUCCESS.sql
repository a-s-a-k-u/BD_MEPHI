-- Сумма заведомо больше начисления и платежа. Ожидается отказ.
DO $$
DECLARE причина text; прошла boolean := false;
BEGIN
  BEGIN
    INSERT INTO "Оплата_начисления"
      ("Начисление_id", "Платёж_id", "Сумма_оплаты", "Дата_оплаты", "Признак_закрытия")
    SELECT н.id, п.id, н."Сумма" + п."Сумма" + 1, now(), false
    FROM "Начисление" н CROSS JOIN "Платеж" п
    WHERE н.id = 1 AND п.id = 6;
    IF NOT FOUND THEN RAISE EXCEPTION 'Нет начисления 1 или платежа 6'; END IF;
    прошла := true;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS причина = MESSAGE_TEXT;
  END;
  IF прошла THEN RAISE EXCEPTION 'ОШИБКА ТЕСТА: распределение принято'; END IF;
  IF причина NOT LIKE 'Превышена сумма начисления:%' AND причина NOT LIKE 'Превышена сумма платежа:%' THEN
    RAISE EXCEPTION 'ОШИБКА ТЕСТА: другая причина: %', причина;
  END IF;
  RAISE NOTICE 'УСПЕХ: распределение отклонено: %', причина;
END $$;
