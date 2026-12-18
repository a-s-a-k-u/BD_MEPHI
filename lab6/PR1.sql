-- 3. Регистрация. JSON-массив документов содержит наименование, тип, дату выдачи и содержимое.
CREATE OR REPLACE PROCEDURE зарегистрировать_заявление(
    IN п_пользователь_id bigint,
    IN п_услуга_id bigint,
    IN п_обращение text,
    IN п_документы jsonb,
    OUT заявление_id bigint,
    OUT номер text
)
LANGUAGE plpgsql
AS $$
DECLARE
    время_подачи timestamptz := statement_timestamp();
    ведомство_id bigint;
    регламент_id bigint;
    число_регламентов bigint;
    отсутствуют text;
    документ_id bigint;
    событие_id bigint;
    документ jsonb;
BEGIN
    IF NULLIF(btrim(п_обращение), '') IS NULL THEN
        RAISE EXCEPTION 'Содержание обращения обязательно';
    END IF;
    IF jsonb_typeof(п_документы) IS DISTINCT FROM 'array' THEN
        RAISE EXCEPTION 'Документы должны быть JSON-массивом. Для пустого списка передайте []';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM "Пользователь" WHERE id = п_пользователь_id) THEN
        RAISE EXCEPTION 'Пользователь % не найден', п_пользователь_id;
    END IF;

    SELECT "Ведомство_id" INTO ведомство_id
    FROM "Услуга" WHERE id = п_услуга_id FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Услуга % не найдена', п_услуга_id;
    END IF;

    LOCK TABLE "Регламент", "Требование_регламента" IN SHARE MODE;
    SELECT COUNT(*), MIN(id) INTO число_регламентов, регламент_id
    FROM "Регламент"
    WHERE "Услуга_id" = п_услуга_id
      AND lower(btrim("Статус")) = 'действующий'
      AND "Дата_утверждения" <= время_подачи::date
      AND ("Срок_действия" IS NULL OR "Срок_действия" >= время_подачи::date);

    IF число_регламентов <> 1 THEN
        RAISE EXCEPTION 'Для услуги % нужен ровно один действующий регламент, найдено %',
            п_услуга_id, число_регламентов;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM Регламент р CROSS JOIN Пользователь п
        WHERE р.id = регламент_id AND п.id = п_пользователь_id
          AND р.Категория_заявителя IN ('Все', CASE WHEN п.Организация_id IS NULL
              THEN 'Гражданин' ELSE 'Представитель' END)
    ) THEN
        RAISE EXCEPTION 'Категория заявителя не соответствует регламенту';
    END IF;

    FOR документ IN SELECT value FROM jsonb_array_elements(п_документы) LOOP
        IF jsonb_typeof(документ) IS DISTINCT FROM 'object'
           OR NULLIF(btrim(документ ->> 'наименование'), '') IS NULL
           OR NULLIF(btrim(документ ->> 'тип'), '') IS NULL
           OR NULLIF(btrim(документ ->> 'дата_выдачи'), '') IS NULL
           OR NULLIF(btrim(документ ->> 'содержимое'), '') IS NULL THEN
            RAISE EXCEPTION 'Заполните все поля документа';
        END IF;
        -- Если дата некорректна, PostgreSQL сам выдаст ошибку.
        PERFORM (документ ->> 'дата_выдачи')::date;
    END LOOP;

    -- В схеме требование и документ не связаны ключом. Сверяю наименования.
    SELECT string_agg(т."Наименование", ', ' ORDER BY т.id) INTO отсутствуют
    FROM "Требование_регламента" т
    WHERE т."Регламент_id" = регламент_id AND т."Обязательность"
      AND NOT EXISTS (
          SELECT 1 FROM jsonb_array_elements(п_документы) AS д(данные)
          WHERE btrim(д.данные ->> 'наименование') = btrim(т."Наименование")
      );
    IF отсутствуют IS NOT NULL THEN
        RAISE EXCEPTION 'Не хватает обязательных документов: %', отсутствуют;
    END IF;

    -- У этих таблиц нет автоматической выдачи id. Блокируем записи до MAX + 1.
    LOCK TABLE "Событие_статуса", "Заявление"
    IN SHARE ROW EXCLUSIVE MODE;

    SELECT COALESCE(MAX(id), 0) + 1 INTO заявление_id FROM "Заявление";
    номер := 'ЛР-ЗАЯВ-' || заявление_id;
    -- Учитываем также уже существующие номера.
    WHILE EXISTS (SELECT 1 FROM "Заявление" з WHERE з."Номер" = номер) LOOP
        заявление_id := заявление_id + 1;
        номер := 'ЛР-ЗАЯВ-' || заявление_id;
    END LOOP;

    INSERT INTO "Заявление" (
        id, "Номер", "Пользователь_id", "Регламент_id", "Дата_и_время_подачи",
        "Состав_запроса", "Статус"
    ) VALUES (
        заявление_id, номер, п_пользователь_id, регламент_id, время_подачи,
        п_обращение, 'Подано'
    );

    документ_id := 0;
    FOR документ IN SELECT value FROM jsonb_array_elements(п_документы) LOOP
        документ_id := документ_id + 1;
        INSERT INTO "Документ_заявления" (id, "Заявление_id", "Дата_выдачи", "Наименование", "Тип")
        VALUES (документ_id, заявление_id, (документ ->> 'дата_выдачи')::date,
                btrim(документ ->> 'наименование'), btrim(документ ->> 'тип'));

        INSERT INTO "Версия_документа" (
            id, "Документ_id", "Заявление_id", "Содержимое", "Дата_и_время_создания", "Пользователь_id"
        ) VALUES (1, документ_id, заявление_id, документ ->> 'содержимое', время_подачи, п_пользователь_id);
    END LOOP;

    SELECT COALESCE(MAX(id), 0) + 1 INTO событие_id FROM "Событие_статуса";
    INSERT INTO "Событие_статуса" (
        id, "Статус_из", "Статус_в", "Дата_и_время_события", "Заявление_id", "Ведомство_id", "Пользователь_id", "Срок_исполнения"
    ) VALUES (событие_id, NULL, 'Подано', время_подачи, заявление_id, ведомство_id, п_пользователь_id,
        время_подачи::date + (SELECT Срок_проверки_дней FROM Регламент WHERE id=регламент_id));
END;
$$;
