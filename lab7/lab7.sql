-- Запуск целиком в отдельной учебной БД PostgreSQL 18.
BEGIN;
CREATE SCHEMA lr7_trial;
SET LOCAL search_path=lr7_trial;
SET LOCAL work_mem='4MB';
SET LOCAL max_parallel_workers_per_gather=0;
SET LOCAL timezone='Europe/Moscow';
SELECT version(),current_timestamp;
CREATE TABLE Ведомство AS SELECT i id,'Ведомство '||i Наименование FROM generate_series(1,10) i;
CREATE TABLE Услуга AS SELECT i id,'Услуга '||i Наименование,1+i%10 Ведомство_id FROM generate_series(1,100) i;
CREATE TABLE Регламент AS SELECT i id,i Услуга_id,5+i%14 Срок_оказания_дней FROM generate_series(1,100) i;
CREATE TABLE Заявление AS SELECT i id,1+i%100 Регламент_id,
 current_timestamp-i*interval '40 minutes' Дата_и_время_подачи FROM generate_series(1,150000) i;
ALTER TABLE Ведомство ADD PRIMARY KEY(id);
ALTER TABLE Услуга ADD PRIMARY KEY(id);
ALTER TABLE Регламент ADD PRIMARY KEY(id);
ALTER TABLE Заявление ADD PRIMARY KEY(id);
CREATE TABLE Событие_статуса AS
SELECT id Заявление_id, t Дата_и_время_события,
 CASE WHEN k<5 THEN 'Этап '||k WHEN id%3=0 THEN 'Отказано' ELSE 'Одобрено' END Статус_в
FROM Заявление CROSS JOIN generate_series(1,5) k
CROSS JOIN LATERAL (SELECT Дата_и_время_подачи +
 CASE WHEN k<5 THEN k*interval '1 hour' ELSE (1+id%27)*interval '1 day' END t) x
WHERE t<=current_timestamp AND (k<5 OR id%11<>0);
SELECT count(*),count(*) FILTER(WHERE k.Статус_в IN ('Одобрено','Отказано')) FROM Событие_статуса k;
ANALYZE Ведомство, Услуга, Регламент, Заявление, Событие_статуса;

SELECT '№1 до';
CREATE TEMP VIEW q1до AS -- ЛР5. Итоговые запросы для PostgreSQL.

-- Запрос 1. Ведомства и услуги, у которых доля просрочек выше 20%.
WITH Финиш_заявлений AS (
    -- Первое событие перехода в конечный статус для каждого заявления.
    SELECT
        Заявление_id,
        MIN(Дата_и_время_события) AS Дата_завершения
    FROM Событие_статуса
    WHERE Статус_в IN ('Одобрено', 'Отказано')
    GROUP BY Заявление_id
),
Заявления_за_период AS (
    SELECT
        в.id AS Ведомство_id,
        в.Наименование AS Ведомство,
        у.id AS Услуга_id,
        у.Наименование AS Услуга,
        ф.Дата_завершения,
        -- Для открытого заявления проверяем, истёк ли срок к текущему моменту.
        COALESCE(ф.Дата_завершения, CURRENT_TIMESTAMP)
            > з.Дата_и_время_подачи + р.Срок_оказания_дней * INTERVAL '1 day'
            AS Есть_просрочка,
        -- Разность двух отметок времени даёт интервал. Для открытых заявлений он NULL.
        ф.Дата_завершения - з.Дата_и_время_подачи AS Длительность
    FROM Заявление з
    JOIN Регламент р ON р.id = з.Регламент_id
    JOIN Услуга у ON у.id = р.Услуга_id
    JOIN Ведомство в ON в.id = у.Ведомство_id
    LEFT JOIN Финиш_заявлений ф ON ф.Заявление_id = з.id
    WHERE з.Дата_и_время_подачи
          BETWEEN CURRENT_TIMESTAMP - INTERVAL '12 months' AND CURRENT_TIMESTAMP
)
SELECT
    Ведомство AS "Наименование ведомства",
    Услуга AS "Наименование услуги",
    COUNT(*) AS "Количество заявлений",
    COUNT(Дата_завершения) AS "Количество завершённых заявлений",
    COUNT(*) FILTER (WHERE Есть_просрочка) AS "Просрочено заявлений",
    MAX(Дата_завершения) AS "Последняя дата завершения",
    ROUND(AVG(EXTRACT(EPOCH FROM Длительность) / 86400.0), 2) AS "Средний срок (дней)",
    ROUND(COUNT(*) FILTER (WHERE Есть_просрочка) * 100.0 / COUNT(*), 2)
        AS "Процент просрочки"
FROM Заявления_за_период
GROUP BY Ведомство_id, Ведомство, Услуга_id, Услуга
HAVING COUNT(*) >= 10
   AND COUNT(*) FILTER (WHERE Есть_просрочка) * 100.0 / COUNT(*) > 20
ORDER BY "Процент просрочки" DESC, "Количество заявлений" DESC, Ведомство_id, Услуга_id;



EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q1до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q1до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q1до;

SELECT '№3 до';
CREATE TEMP VIEW q3до AS WITH Месяцы AS (
    SELECT generate_series(
        DATE_TRUNC('month', CURRENT_DATE) - INTERVAL '12 months',
        DATE_TRUNC('month', CURRENT_DATE) - INTERVAL '1 month',
        INTERVAL '1 month'
    )::date AS Месяц
),
Финиш_заявлений AS (
    SELECT
        Заявление_id,
        MIN(Дата_и_время_события) AS Дата_завершения
    FROM Событие_статуса
    WHERE Статус_в IN ('Одобрено', 'Отказано')
    GROUP BY Заявление_id
),
Даты_заявлений AS (
    -- Дедлайн берём по версии регламента, закреплённой за заявлением.
    SELECT
        у.Ведомство_id,
        з.Дата_и_время_подачи AS Дата_подачи,
        ф.Дата_завершения,
        з.Дата_и_время_подачи + р.Срок_оказания_дней * INTERVAL '1 day' AS Дедлайн
    FROM Заявление з
    JOIN Регламент р ON р.id = з.Регламент_id
    JOIN Услуга у ON у.id = р.Услуга_id
    LEFT JOIN Финиш_заявлений ф ON ф.Заявление_id = з.id
),
Подачи AS (
    SELECT
        Ведомство_id,
        DATE_TRUNC('month', Дата_подачи)::date AS Месяц,
        COUNT(*) AS Подано
    FROM Даты_заявлений
    GROUP BY Ведомство_id, DATE_TRUNC('month', Дата_подачи)::date
),
Завершения AS (
    SELECT
        Ведомство_id,
        DATE_TRUNC('month', Дата_завершения)::date AS Месяц,
        COUNT(*) AS Завершено,
        COUNT(*) FILTER (WHERE Дата_завершения > Дедлайн) AS Завершено_поздно,
        ROUND(AVG(EXTRACT(EPOCH FROM (Дата_завершения - Дата_подачи)) / 86400.0), 2) AS Средняя_длительность
    FROM Даты_заявлений
    WHERE Дата_завершения IS NOT NULL
    GROUP BY Ведомство_id, DATE_TRUNC('month', Дата_завершения)::date
),
Начало_просрочки AS (
    -- Каждое просроченное заявление учитываем один раз, в месяце дедлайна.
    SELECT
        Ведомство_id,
        DATE_TRUNC('month', Дедлайн)::date AS Месяц,
        COUNT(*) AS Впервые_просрочено
    FROM Даты_заявлений
    WHERE COALESCE(Дата_завершения, CURRENT_TIMESTAMP) > Дедлайн
    GROUP BY Ведомство_id, DATE_TRUNC('month', Дедлайн)::date
),
Сводка AS (
    -- Сохраняем месяцы без заявлений: счётчики равны 0, среднее без завершений равно NULL.
    SELECT
        в.id AS Ведомство_id,
        в.Наименование AS Ведомство,
        м.Месяц,
        COALESCE(п.Подано, 0) AS Подано,
        COALESCE(з.Завершено, 0) AS Завершено,
        COALESCE(з.Завершено_поздно, 0) AS Завершено_поздно,
        COALESCE(н.Впервые_просрочено, 0) AS Впервые_просрочено,
        з.Средняя_длительность
    FROM Ведомство в
    CROSS JOIN Месяцы м
    LEFT JOIN Подачи п ON п.Ведомство_id = в.id AND п.Месяц = м.Месяц
    LEFT JOIN Завершения з ON з.Ведомство_id = в.id AND з.Месяц = м.Месяц
    LEFT JOIN Начало_просрочки н ON н.Ведомство_id = в.id AND н.Месяц = м.Месяц
)
SELECT
    Ведомство AS "Ведомство",
    TO_CHAR(Месяц, 'YYYY-MM') AS "Месяц",
    Подано AS "Подано",
    Завершено AS "Завершено",
    Завершено - Завершено_поздно AS "Завершено в срок",
    Завершено_поздно AS "Завершено с опозданием",
    Впервые_просрочено AS "Впервые просрочено",
    Средняя_длительность AS "Средняя длительность (дней)",
    SUM(Подано) OVER накопление AS "Накопительно подано",
    SUM(Завершено) OVER накопление AS "Накопительно завершено",
    SUM(Завершено_поздно) OVER накопление AS "Накопительно закрыто поздно",
    SUM(Впервые_просрочено) OVER накопление AS "Накопительно впервые просрочено",
    ROUND(AVG(Подано) OVER три_месяца, 2) AS "Подано в среднем за 3 мес.",
    ROUND(AVG(Завершено) OVER три_месяца, 2) AS "Завершено в среднем за 3 мес."
FROM Сводка
WINDOW
    накопление AS (
        PARTITION BY Ведомство_id ORDER BY Месяц
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ),
    три_месяца AS (
        PARTITION BY Ведомство_id ORDER BY Месяц
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    )
ORDER BY Ведомство, Ведомство_id, Месяц;

EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q3до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q3до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q3до;

CREATE INDEX finish_idx ON Событие_статуса(Заявление_id,Дата_и_время_события)
 WHERE Статус_в IN ('Одобрено','Отказано');
CREATE INDEX submitted_idx ON Заявление(Дата_и_время_подачи);
ANALYZE Ведомство, Услуга, Регламент, Заявление, Событие_статуса;

SELECT '№1 после';
CREATE TEMP VIEW q1после AS WITH Заявления_за_период AS (
    SELECT
        в.id AS Ведомство_id,
        в.Наименование AS Ведомство,
        у.id AS Услуга_id,
        у.Наименование AS Услуга,
        ф.Дата_завершения,
        -- Для открытого заявления проверяем, истёк ли срок к текущему моменту.
        COALESCE(ф.Дата_завершения, CURRENT_TIMESTAMP)
            > з.Дата_и_время_подачи + р.Срок_оказания_дней * INTERVAL '1 day'
            AS Есть_просрочка,
        -- Разность двух отметок времени даёт интервал. Для открытых заявлений он NULL.
        ф.Дата_завершения - з.Дата_и_время_подачи AS Длительность
    FROM Заявление з
    JOIN Регламент р ON р.id = з.Регламент_id
    JOIN Услуга у ON у.id = р.Услуга_id
    JOIN Ведомство в ON в.id = у.Ведомство_id
    LEFT JOIN LATERAL (
        SELECT Дата_и_время_события AS Дата_завершения
        FROM Событие_статуса
        WHERE Заявление_id = з.id AND Статус_в IN ('Одобрено','Отказано')
        ORDER BY Дата_и_время_события LIMIT 1
    ) ф ON true
    WHERE з.Дата_и_время_подачи
          BETWEEN CURRENT_TIMESTAMP - INTERVAL '12 months' AND CURRENT_TIMESTAMP
)
SELECT
    Ведомство AS "Наименование ведомства",
    Услуга AS "Наименование услуги",
    COUNT(*) AS "Количество заявлений",
    COUNT(Дата_завершения) AS "Количество завершённых заявлений",
    COUNT(*) FILTER (WHERE Есть_просрочка) AS "Просрочено заявлений",
    MAX(Дата_завершения) AS "Последняя дата завершения",
    ROUND(AVG(EXTRACT(EPOCH FROM Длительность) / 86400.0), 2) AS "Средний срок (дней)",
    ROUND(COUNT(*) FILTER (WHERE Есть_просрочка) * 100.0 / COUNT(*), 2)
        AS "Процент просрочки"
FROM Заявления_за_период
GROUP BY Ведомство_id, Ведомство, Услуга_id, Услуга
HAVING COUNT(*) >= 10
   AND COUNT(*) FILTER (WHERE Есть_просрочка) * 100.0 / COUNT(*) > 20
ORDER BY "Процент просрочки" DESC, "Количество заявлений" DESC, Ведомство_id, Услуга_id;



EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q1после;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q1после;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q1после;

SELECT '№3 после';
CREATE TEMP VIEW q3после AS WITH Месяцы AS (
    SELECT generate_series(
        DATE_TRUNC('month', CURRENT_DATE) - INTERVAL '12 months',
        DATE_TRUNC('month', CURRENT_DATE) - INTERVAL '1 month',
        INTERVAL '1 month'
    )::date AS Месяц
),
Финиш_заявлений AS (
    SELECT DISTINCT ON (Заявление_id) Заявление_id, Дата_и_время_события AS Дата_завершения
    FROM Событие_статуса
    WHERE Статус_в IN ('Одобрено', 'Отказано')
    ORDER BY Заявление_id, Дата_и_время_события
),
Даты_заявлений AS (
    -- Дедлайн берём по версии регламента, закреплённой за заявлением.
    SELECT
        у.Ведомство_id,
        з.Дата_и_время_подачи AS Дата_подачи,
        ф.Дата_завершения,
        з.Дата_и_время_подачи + р.Срок_оказания_дней * INTERVAL '1 day' AS Дедлайн
    FROM Заявление з
    JOIN Регламент р ON р.id = з.Регламент_id
    JOIN Услуга у ON у.id = р.Услуга_id
    LEFT JOIN Финиш_заявлений ф ON ф.Заявление_id = з.id
),
Подачи AS (
    SELECT
        Ведомство_id,
        DATE_TRUNC('month', Дата_подачи)::date AS Месяц,
        COUNT(*) AS Подано
    FROM Даты_заявлений
    WHERE Дата_подачи >= date_trunc('month',current_date) - interval '12 months'
      AND Дата_подачи < date_trunc('month',current_date)
    GROUP BY Ведомство_id, DATE_TRUNC('month', Дата_подачи)::date
),
Завершения AS (
    SELECT
        Ведомство_id,
        DATE_TRUNC('month', Дата_завершения)::date AS Месяц,
        COUNT(*) AS Завершено,
        COUNT(*) FILTER (WHERE Дата_завершения > Дедлайн) AS Завершено_поздно,
        ROUND(AVG(EXTRACT(EPOCH FROM (Дата_завершения - Дата_подачи)) / 86400.0), 2) AS Средняя_длительность
    FROM Даты_заявлений
    WHERE Дата_завершения IS NOT NULL
      AND Дата_завершения >= date_trunc('month',current_date) - interval '12 months'
      AND Дата_завершения < date_trunc('month',current_date)
    GROUP BY Ведомство_id, DATE_TRUNC('month', Дата_завершения)::date
),
Начало_просрочки AS (
    -- Каждое просроченное заявление учитываем один раз, в месяце дедлайна.
    SELECT
        Ведомство_id,
        DATE_TRUNC('month', Дедлайн)::date AS Месяц,
        COUNT(*) AS Впервые_просрочено
    FROM Даты_заявлений
    WHERE COALESCE(Дата_завершения, CURRENT_TIMESTAMP) > Дедлайн
      AND Дедлайн >= date_trunc('month',current_date) - interval '12 months'
      AND Дедлайн < date_trunc('month',current_date)
    GROUP BY Ведомство_id, DATE_TRUNC('month', Дедлайн)::date
),
Сводка AS (
    -- Сохраняем месяцы без заявлений: счётчики равны 0, среднее без завершений равно NULL.
    SELECT
        в.id AS Ведомство_id,
        в.Наименование AS Ведомство,
        м.Месяц,
        COALESCE(п.Подано, 0) AS Подано,
        COALESCE(з.Завершено, 0) AS Завершено,
        COALESCE(з.Завершено_поздно, 0) AS Завершено_поздно,
        COALESCE(н.Впервые_просрочено, 0) AS Впервые_просрочено,
        з.Средняя_длительность
    FROM Ведомство в
    CROSS JOIN Месяцы м
    LEFT JOIN Подачи п ON п.Ведомство_id = в.id AND п.Месяц = м.Месяц
    LEFT JOIN Завершения з ON з.Ведомство_id = в.id AND з.Месяц = м.Месяц
    LEFT JOIN Начало_просрочки н ON н.Ведомство_id = в.id AND н.Месяц = м.Месяц
)
SELECT
    Ведомство AS "Ведомство",
    TO_CHAR(Месяц, 'YYYY-MM') AS "Месяц",
    Подано AS "Подано",
    Завершено AS "Завершено",
    Завершено - Завершено_поздно AS "Завершено в срок",
    Завершено_поздно AS "Завершено с опозданием",
    Впервые_просрочено AS "Впервые просрочено",
    Средняя_длительность AS "Средняя длительность (дней)",
    SUM(Подано) OVER накопление AS "Накопительно подано",
    SUM(Завершено) OVER накопление AS "Накопительно завершено",
    SUM(Завершено_поздно) OVER накопление AS "Накопительно закрыто поздно",
    SUM(Впервые_просрочено) OVER накопление AS "Накопительно впервые просрочено",
    ROUND(AVG(Подано) OVER три_месяца, 2) AS "Подано в среднем за 3 мес.",
    ROUND(AVG(Завершено) OVER три_месяца, 2) AS "Завершено в среднем за 3 мес."
FROM Сводка
WINDOW
    накопление AS (
        PARTITION BY Ведомство_id ORDER BY Месяц
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ),
    три_месяца AS (
        PARTITION BY Ведомство_id ORDER BY Месяц
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    )
ORDER BY Ведомство, Ведомство_id, Месяц;

EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q3после;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q3после;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q3после;

-- Дополнительное задание
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM Заявление WHERE Дата_и_время_подачи <= current_timestamp;
SELECT 'Различия №1', count(*) FROM (
 (TABLE q1до EXCEPT ALL TABLE q1после) UNION ALL
 (TABLE q1после EXCEPT ALL TABLE q1до)) diff;
SELECT 'Различия №3', count(*) FROM (
 (TABLE q3до EXCEPT ALL TABLE q3после) UNION ALL
 (TABLE q3после EXCEPT ALL TABLE q3до)) diff;
ROLLBACK;
