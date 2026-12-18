-- Порядок событий определяется временем и id.
DROP TRIGGER IF EXISTS trg_проверить_новое_событие_статуса ON "Событие_статуса";
DROP TRIGGER IF EXISTS триггер_проверить_новое_событие_статуса ON "Событие_статуса";
DROP TRIGGER IF EXISTS trg_обновить_текущий_статус_заявления ON "Событие_статуса";
DROP TRIGGER IF EXISTS триггер_обновить_текущий_статус_заявления ON "Событие_статуса";
DROP TRIGGER IF EXISTS триггер_синхронизация_статуса ON "Событие_статуса";

CREATE OR REPLACE FUNCTION синхронизировать_статус_заявления()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    событие record;
    текущий_статус text;
    время_последнего_события "Событие_статуса"."Дата_и_время_события"%TYPE;
BEGIN
    PERFORM 1 FROM "Заявление" з
    WHERE з.id IN (SELECT "Заявление_id" FROM new_events)
    ORDER BY з.id FOR NO KEY UPDATE;

    FOR событие IN SELECT * FROM new_events ORDER BY "Дата_и_время_события", id LOOP
        SELECT "Статус" INTO текущий_статус
        FROM "Заявление" WHERE id = событие."Заявление_id";
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Заявление % не найдено', событие."Заявление_id";
        END IF;

        IF событие."Дата_и_время_события" IS NULL OR событие."Статус_в" IS NULL THEN
            RAISE EXCEPTION 'Дата события и новый статус обязательны';
        END IF;

        SELECT MAX(с."Дата_и_время_события") INTO время_последнего_события
        FROM "Событие_статуса" с
        WHERE с."Заявление_id" = событие."Заявление_id"
          AND NOT EXISTS (
              SELECT 1 FROM new_events н
              WHERE н.id = с.id AND (н."Дата_и_время_события", н.id) >= (событие."Дата_и_время_события", событие.id)
          );

        IF событие."Дата_и_время_события" < время_последнего_события THEN
            RAISE EXCEPTION 'Дата нового события раньше последнего события (%)',
                время_последнего_события;
        END IF;

        IF (время_последнего_события IS NOT NULL AND событие."Статус_из" IS NULL)
           OR (событие."Статус_из" IS NOT NULL
               AND событие."Статус_из" IS DISTINCT FROM текущий_статус) THEN
            RAISE EXCEPTION 'Статус_из (%) не совпадает с текущим статусом заявления (%)',
                событие."Статус_из", текущий_статус;
        END IF;

        UPDATE "Заявление" SET "Статус" = событие."Статус_в"
        WHERE id = событие."Заявление_id";
    END LOOP;
    RETURN NULL; 
END;
$$;

CREATE TRIGGER триггер_синхронизация_статуса
AFTER INSERT ON "Событие_статуса"
REFERENCING NEW TABLE AS new_events
FOR EACH STATEMENT EXECUTE FUNCTION синхронизировать_статус_заявления();
