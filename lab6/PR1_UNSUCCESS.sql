-- Несуществующий пользователь.
DO $$
DECLARE причина text; прошла boolean := false; новый_id bigint; номер text;
BEGIN
  BEGIN
    CALL public."зарегистрировать_заявление"(-1,3,'Проверка','[]'::jsonb,новый_id,номер);
    прошла := true;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS причина = MESSAGE_TEXT;
  END;
  IF прошла THEN RAISE EXCEPTION 'ОШИБКА ТЕСТА: заявление создано'; END IF;
  IF причина NOT LIKE 'Пользователь -1 не найден%' THEN
    RAISE EXCEPTION 'ОШИБКА ТЕСТА: другая причина: %', причина;
  END IF;
  RAISE NOTICE 'УСПЕХ: регистрация отклонена: %', причина;
END $$;
