-- Неверный исходный статус. Событие не должно сохраниться.
DO $$
DECLARE причина text; прошла boolean := false;
BEGIN
  BEGIN
    INSERT INTO "Событие_статуса"
      (id,"Статус_из","Статус_в","Дата_и_время_события","Срок_исполнения",
       "Заявление_id","Ведомство_id","Пользователь_id")
    SELECT (SELECT coalesce(max(id),0)+1 FROM "Событие_статуса"),
           'НЕВЕРНЫЙ_СТАТУС','Одобрено',
           greatest(now(),с."Дата_и_время_события"+interval '1 second'),
           с."Срок_исполнения",16,с."Ведомство_id",с."Пользователь_id"
    FROM "Событие_статуса" с WHERE с."Заявление_id"=16
    ORDER BY с."Дата_и_время_события" DESC,с.id DESC LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'Нет истории заявления 16'; END IF;
    прошла := true;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS причина = MESSAGE_TEXT;
  END;
  IF прошла THEN RAISE EXCEPTION 'ОШИБКА ТЕСТА: событие принято'; END IF;
  IF причина NOT LIKE 'Статус_из (%) не совпадает%' THEN
    RAISE EXCEPTION 'ОШИБКА ТЕСТА: другая причина: %', причина;
  END IF;
  RAISE NOTICE 'УСПЕХ: событие отклонено: %', причина;
END $$;
