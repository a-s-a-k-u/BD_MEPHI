-- Запустить целиком в базе lab4. Изменения откатываются.
-- 3. Регистрация: пользователь 1, услуга 3, для которой нашёлся один
-- действующий регламент; пустой набор документов принят.
DO $$
DECLARE v_id bigint; v_no text; v_status text;
BEGIN
  BEGIN
    CALL public."зарегистрировать_заявление"
      (1,3,'Учебная успешная проверка','[]'::jsonb,v_id,v_no);
    SELECT "Статус" INTO v_status FROM "Заявление" WHERE id=v_id;
    IF v_status<>'Подано' THEN RAISE EXCEPTION 'verification_failed'; END IF;
    RAISE NOTICE 'SUCCESS registration: id %, number %, status %',v_id,v_no,v_status;
    RAISE EXCEPTION 'test_rollback';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM<>'test_rollback' THEN RAISE; END IF;
  END;
END $$;

