-- Запустить целиком в базе lab4. Изменения откатываются.
-- 2. История: заявление 16, На проверке -> Одобрено.
DO $$
DECLARE v_before text; v_after text; v_id bigint;
BEGIN
  BEGIN
    SELECT "Статус" INTO v_before FROM "Заявление" WHERE id=16;
    INSERT INTO "Событие_статуса"
      (id,"Статус_из","Статус_в","Дата_и_время_события","Срок_исполнения",
       "Заявление_id","Ведомство_id","Пользователь_id")
    SELECT (SELECT max(id)+1 FROM "Событие_статуса"),v_before,'Одобрено',
           greatest(now(),e."Дата_и_время_события"+interval '1 second'),
           e."Срок_исполнения",16,e."Ведомство_id",e."Пользователь_id"
    FROM "Событие_статуса" e WHERE e."Заявление_id"=16
    ORDER BY e."Дата_и_время_события" DESC,e.id DESC LIMIT 1
    RETURNING id INTO v_id;
    SELECT "Статус" INTO v_after FROM "Заявление" WHERE id=16;
    IF v_after<>'Одобрено' THEN RAISE EXCEPTION 'verification_failed'; END IF;
    RAISE NOTICE 'SUCCESS status: % -> %, event %',v_before,v_after,v_id;
    RAISE EXCEPTION 'test_rollback';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM<>'test_rollback' THEN RAISE; END IF;
  END;
END $$;
SELECT "Статус" FROM "Заявление" WHERE id=16;
