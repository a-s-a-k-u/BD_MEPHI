-- Несуществующая жалоба; вид решения и сотрудник должны быть корректными.
DO $$
DECLARE причина text; прошла boolean := false;
BEGIN
  BEGIN
    CALL public."завершить_жалобу"(-1,1,'удовлетворить_полностью','Проверка');
    прошла := true;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS причина = MESSAGE_TEXT;
  END;
  IF прошла THEN RAISE EXCEPTION 'ОШИБКА ТЕСТА: жалоба завершена'; END IF;
  IF причина NOT LIKE 'Жалоба -1 не найдена%' THEN
    RAISE EXCEPTION 'ОШИБКА ТЕСТА: другая причина: %', причина;
  END IF;
  RAISE NOTICE 'УСПЕХ: завершение отклонено: %', причина;
END $$;
