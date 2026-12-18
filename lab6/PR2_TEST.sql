-- Запустить целиком в базе lab4. Изменения откатываются.
-- 4. Жалоба 7, сотрудник 1. Проверяются решение, статус жалобы и
-- неизменность исходного заявления и количества событий его истории.
DO $$
DECLARE v_status text; v_count int; v_app bigint; v_app_status text; v_hist int;
BEGIN
  BEGIN
    SELECT "Заявление_id" INTO v_app FROM "Жалоба" WHERE id=7;
    SELECT "Статус" INTO v_app_status FROM "Заявление" WHERE id=v_app;
    SELECT count(*) INTO v_hist FROM "Событие_статуса" WHERE "Заявление_id"=v_app;
    CALL public."завершить_жалобу"
      (7,1,'удовлетворить_полностью','Учебная успешная проверка');
    SELECT "Статус" INTO v_status FROM "Жалоба" WHERE id=7;
    SELECT count(*) INTO v_count FROM "Решение_по_жалобе" WHERE "Жалоба_id"=7;
    IF v_status<>'Рассмотрена' OR v_count<>1
       OR (SELECT "Статус" FROM "Заявление" WHERE id=v_app) IS DISTINCT FROM v_app_status
       OR (SELECT count(*) FROM "Событие_статуса" WHERE "Заявление_id"=v_app)<>v_hist
    THEN RAISE EXCEPTION 'verification_failed'; END IF;
    RAISE NOTICE 'SUCCESS complaint: status %, decisions %, application unchanged',v_status,v_count;
    RAISE EXCEPTION 'test_rollback';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM<>'test_rollback' THEN RAISE; END IF;
  END;
END $$;
SELECT "Статус" FROM "Жалоба" WHERE id=7;
