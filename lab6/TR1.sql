


-- 1. Проверяем распределение оплаты перед INSERT или изменением распределения.
CREATE OR REPLACE FUNCTION проверить_распределение_оплаты()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    сумма_начисления numeric;
    сумма_платежа numeric;
    валюта_начисления char(3);
    валюта_платежа char(3);
    распределено_по_начислению numeric;
    распределено_по_платежу numeric;
    старое_начисление bigint;
    старый_платёж bigint;
BEGIN
    IF NEW."Сумма_оплаты" IS NULL OR NEW."Сумма_оплаты" <= 0
       OR NEW."Сумма_оплаты"::text IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'Сумма оплаты должна быть больше нуля';
    END IF;

    IF TG_OP = 'UPDATE' THEN
        старое_начисление := OLD."Начисление_id";
        старый_платёж := OLD."Платёж_id";
    END IF;

    -- Общий порядок блокировок: сначала начисления, затем платежи, внутри по id.
    PERFORM 1 FROM "Начисление"
    WHERE id IN (NEW."Начисление_id", старое_начисление) ORDER BY id FOR UPDATE;
    PERFORM 1 FROM "Платеж"
    WHERE id IN (NEW."Платёж_id", старый_платёж) ORDER BY id FOR UPDATE;

    SELECT "Сумма", "Валюта" INTO сумма_начисления, валюта_начисления
    FROM "Начисление" WHERE id = NEW."Начисление_id";
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Начисление % не найдено', NEW."Начисление_id";
    END IF;

    SELECT "Сумма", "Валюта" INTO сумма_платежа, валюта_платежа
    FROM "Платеж" WHERE id = NEW."Платёж_id";
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Платёж % не найден', NEW."Платёж_id";
    END IF;

    IF валюта_начисления IS NULL OR валюта_платежа IS NULL
       OR валюта_начисления IS DISTINCT FROM валюта_платежа THEN
        RAISE EXCEPTION 'Валюты не совпадают: % и %', валюта_начисления, валюта_платежа;
    END IF;

    IF сумма_начисления IS NULL OR сумма_платежа IS NULL THEN
        RAISE EXCEPTION 'Не задана исходная сумма начисления или платежа';
    END IF;

    -- Суммы уже записанных распределений.
    SELECT COALESCE(SUM("Сумма_оплаты"), 0) INTO распределено_по_начислению
    FROM "Оплата_начисления" WHERE "Начисление_id" = NEW."Начисление_id";

    SELECT COALESCE(SUM("Сумма_оплаты"), 0) INTO распределено_по_платежу
    FROM "Оплата_начисления" WHERE "Платёж_id" = NEW."Платёж_id";

    -- При UPDATE исключаем старую сумму только там, где она уже учтена.
    IF TG_OP = 'UPDATE' THEN
        IF OLD."Начисление_id" = NEW."Начисление_id" THEN
            распределено_по_начислению := распределено_по_начислению - OLD."Сумма_оплаты";
        END IF;
        IF OLD."Платёж_id" = NEW."Платёж_id" THEN
            распределено_по_платежу := распределено_по_платежу - OLD."Сумма_оплаты";
        END IF;
    END IF;

    IF распределено_по_начислению + NEW."Сумма_оплаты" > сумма_начисления THEN
        RAISE EXCEPTION 'Превышена сумма начисления: лимит %', сумма_начисления;
    END IF;
    IF распределено_по_платежу + NEW."Сумма_оплаты" > сумма_платежа THEN
        RAISE EXCEPTION 'Превышена сумма платежа: лимит %', сумма_платежа;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_проверить_распределение_оплаты ON "Оплата_начисления";
DROP TRIGGER IF EXISTS триггер_проверить_распределение_оплаты ON "Оплата_начисления";
CREATE TRIGGER триггер_проверить_распределение_оплаты
BEFORE INSERT OR UPDATE
ON "Оплата_начисления"
FOR EACH ROW EXECUTE FUNCTION проверить_распределение_оплаты();