-- Запуск после загрузки ЛР4. Изменения откатываются.
BEGIN;
DO $$
BEGIN
    BEGIN
        INSERT INTO Оплата_начисления VALUES
            (1,6,200,now(),false),(4,6,300.01,now(),false);
        RAISE EXCEPTION 'Платёж превышен на копейку';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Превышена сумма платежа%' THEN RAISE; END IF;
    END;
    INSERT INTO Оплата_начисления VALUES
        (1,6,200,now(),false),(4,6,300,now(),false);
    IF (SELECT sum(Сумма_оплаты) FROM Оплата_начисления WHERE Платёж_id=6) <> 2000 THEN
        RAISE EXCEPTION 'Неверный итог платежа 6';
    END IF;
    RAISE NOTICE 'OK TR1 — две строки на 2000,00 приняты, 2000,01 отклонено';
END $$;

DO $$
DECLARE
    t timestamptz := now();
    n bigint;
BEGIN
    SELECT count(*) INTO n FROM Журнал_аудита;
    BEGIN
        INSERT INTO Событие_статуса VALUES
            (9001,'На проверке','На доработке',t,current_date+1,16,8,1),
            (9002,'Ошибка','Одобрено',t+interval '1 minute',current_date+1,16,8,1);
        RAISE EXCEPTION 'Не отклонена неверная цепочка';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Статус_из (%) не совпадает%' THEN RAISE; END IF;
    END;
    IF (SELECT Статус FROM Заявление WHERE id=16) IS DISTINCT FROM 'На проверке'
        OR (SELECT count(*) FROM Журнал_аудита) <> n THEN
        RAISE EXCEPTION 'Неполный откат';
    END IF;
    INSERT INTO Событие_статуса VALUES
        (9001,'На доработке','На проверке',t+interval '1 minute',current_date+1,16,8,1),
        (9002,'На проверке','На доработке',t,current_date+1,16,8,1);
    IF (SELECT Статус FROM Заявление WHERE id=16) IS DISTINCT FROM 'На проверке'
        OR (SELECT count(*) FROM Журнал_аудита) <> n+2 THEN
        RAISE EXCEPTION 'Неверная история или аудит';
    END IF;
    RAISE NOTICE 'OK TR2 — порядок по времени, два события аудита и полный откат ошибки';
END $$;

DO $$
DECLARE v_id bigint; v_no text;
BEGIN
    CALL зарегистрировать_заявление(1,3,'Проверка',
      '[{"наименование":"А","тип":"акт","дата_выдачи":"2026-01-01","содержимое":"А"},
        {"наименование":"Б","тип":"акт","дата_выдачи":"2026-01-01","содержимое":"Б"}]'::jsonb,v_id,v_no);
    IF (SELECT count(*) FROM Версия_документа WHERE Заявление_id=v_id) <> 2
       OR NOT EXISTS (SELECT 1 FROM Событие_статуса WHERE Заявление_id=v_id AND Срок_исполнения IS NOT NULL)
    THEN RAISE EXCEPTION 'Нет версий или срока'; END IF;
    UPDATE Регламент SET Категория_заявителя='Представитель' WHERE id=3;
    BEGIN
        CALL зарегистрировать_заявление(1,3,'Проверка','[]'::jsonb,v_id,v_no);
        RAISE EXCEPTION 'Пропущена проверка категории';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Категория заявителя%' THEN RAISE; END IF;
    END;
    RAISE NOTICE 'OK PR1 — два документа, срок первого события и проверка категории';
END $$;

DO $$
BEGIN
    BEGIN
        CALL завершить_жалобу(7,1,'удовлетворить_полностью','   ');
        RAISE EXCEPTION 'Принято пустое обоснование';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Обоснование решения обязательно' THEN RAISE; END IF;
    END;
    IF EXISTS (SELECT 1 FROM Решение_по_жалобе WHERE Жалоба_id=7) THEN
        RAISE EXCEPTION 'Создано лишнее решение';
    END IF;
    RAISE NOTICE 'OK PR2 — обоснование из пробелов отклонено';
END $$;
ROLLBACK;
