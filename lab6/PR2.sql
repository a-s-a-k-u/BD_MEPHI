
CREATE OR REPLACE PROCEDURE завершить_жалобу(
    IN п_жалоба_id bigint,
    IN п_сотрудник_id bigint,
    IN п_вид_решения text,
    IN п_обоснование text
)
LANGUAGE plpgsql
AS $$
DECLARE
    статус_жалобы text;
    решение_id bigint;
BEGIN
    IF п_вид_решения IS NULL OR п_вид_решения NOT IN (
        'удовлетворить_полностью', 'удовлетворить_частично', 'отказать'
    ) THEN
        RAISE EXCEPTION 'Неизвестный вид решения: %', п_вид_решения;
    END IF;
    IF NULLIF(btrim(п_обоснование), '') IS NULL THEN
        RAISE EXCEPTION 'Обоснование решения обязательно';
    END IF;

    PERFORM 1 FROM "Пользователь"
    WHERE id = п_сотрудник_id AND lower(btrim("Роль")) = 'сотрудник_ведомства'
    FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Пользователь % не найден или не имеет полномочий сотрудника ведомства', п_сотрудник_id;
    END IF;

    LOCK TABLE "Решение_по_жалобе" IN SHARE ROW EXCLUSIVE MODE;
    SELECT "Статус" INTO статус_жалобы
    FROM "Жалоба" WHERE id = п_жалоба_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Жалоба % не найдена', п_жалоба_id;
    END IF;
    IF EXISTS (SELECT 1 FROM "Решение_по_жалобе" WHERE "Жалоба_id" = п_жалоба_id) THEN
        RAISE EXCEPTION 'По жалобе % уже принято решение', п_жалоба_id;
    END IF;
    IF replace(lower(btrim(статус_жалобы)), ' ', '_') IS DISTINCT FROM 'на_рассмотрении' THEN
        RAISE EXCEPTION 'Жалобу % можно завершить только в статусе «На рассмотрении». Текущий статус: %',
            п_жалоба_id, статус_жалобы;
    END IF;

    SELECT COALESCE(MAX(id), 0) + 1 INTO решение_id FROM "Решение_по_жалобе";
    INSERT INTO "Решение_по_жалобе" (
        id, "Вид_решения", "Решение", "Дата_и_время_решения", "Пользователь_id", "Жалоба_id"
    ) VALUES (решение_id, п_вид_решения, п_обоснование, statement_timestamp(), п_сотрудник_id, п_жалоба_id);

    UPDATE "Жалоба" SET "Статус" = 'Рассмотрена' WHERE id = п_жалоба_id;
END;
$$;


