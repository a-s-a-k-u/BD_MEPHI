-- Проверка на исходном наборе ЛР4. Все изменения отменяются.
BEGIN;
DO $$
BEGIN
    IF (SELECT count(*) FROM Ответ_на_запрос WHERE Запрос_id=1) <> 2 THEN
        RAISE EXCEPTION 'Нет уточнения к запросу 1';
    END IF;
    IF EXISTS (SELECT 1 FROM Журнал_аудита WHERE Заявление_id IS NULL
               OR (Тип_сущности='Событие_статуса' AND Событие_статуса_id IS DISTINCT FROM Запись_id)
               OR (Тип_сущности='Межвед_запрос' AND Запрос_id IS DISTINCT FROM Запись_id)) THEN
        RAISE EXCEPTION 'Потеряны ссылки журнала';
    END IF;
    IF EXISTS (
        SELECT 1 FROM Заявление з
        LEFT JOIN LATERAL (
            SELECT Статус_в FROM Событие_статуса WHERE Заявление_id=з.id
            ORDER BY Дата_и_время_события DESC, id DESC LIMIT 1
        ) с ON true WHERE с.Статус_в IS DISTINCT FROM з.Статус
    ) THEN RAISE EXCEPTION 'Статус расходится с историей'; END IF;
    INSERT INTO Запись_на_приём VALUES (901,1,2,2,22,41);
    BEGIN
        INSERT INTO Запись_на_приём VALUES (902,1,2,3,23,42);
        RAISE EXCEPTION 'Принято лишнее место';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO Запись_на_приём VALUES (902,1,3,3,23,42);
        RAISE EXCEPTION 'Подменена вместимость';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO Запись_на_приём VALUES (902,1,2,2,23,42);
        RAISE EXCEPTION 'Повторно занято место';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    RAISE NOTICE 'OK ЛР4 — два ответа, два места, защита от переполнения и повторной записи';
END $$;
ROLLBACK;
