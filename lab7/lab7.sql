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
CREATE TABLE Пользователь AS SELECT i id,'Фамилия '||i Фамилия,'Имя' Имя,'Отчество' Отчество FROM generate_series(1,5000) i;
CREATE TABLE Заявление AS
SELECT i id,'Z-'||i Номер,1+i%5000 Пользователь_id,1+i%100 Регламент_id,
       current_timestamp - i*interval '12 minutes' - interval '20 days' Дата_и_время_подачи,
       CASE WHEN i%11=0 THEN 'На проверке' WHEN i%7=0 THEN 'Отказано' ELSE 'Одобрено' END Статус
FROM generate_series(1,150000) i;

CREATE TABLE Событие_статуса AS
WITH лента AS (
 SELECT з.id*10+k id, з.id Заявление_id,
        Дата_и_время_подачи + CASE WHEN k=7 THEN (7+з.id%13)*interval '1 day' ELSE k*interval '6 hours' END Дата_и_время_события,
        CASE WHEN k=1 THEN 'Подано' WHEN k=7 THEN Статус
             WHEN k=3 AND з.id%3=0 OR k=5 AND з.id%9=0 THEN 'На доработке'
             ELSE 'На проверке' END Статус_в
 FROM Заявление з CROSS JOIN generate_series(1,7) k
 WHERE k<7 OR з.id%11<>0
)
SELECT *, lag(Статус_в) OVER (PARTITION BY Заявление_id ORDER BY id) Статус_из FROM лента;

CREATE TABLE Документ_заявления AS SELECT 1 id,id Заявление_id FROM Заявление WHERE id%17<>0;
CREATE TABLE Версия_документа AS
SELECT k id,д.id Документ_id,д.Заявление_id,
       з.Дата_и_время_подачи + (k*10)*interval '1 hour' + interval '1 minute' Дата_и_время_создания
FROM Документ_заявления д JOIN Заявление з ON з.id=д.Заявление_id
CROSS JOIN generate_series(1,3) k WHERE з.id%19<>0 AND (k=1 OR з.id%3=0);
CREATE TABLE Межвед_запрос AS
SELECT id,id Заявление_id,Дата_и_время_подачи + interval '1 day' Дата_и_время_отправки FROM Заявление WHERE id%3<>1;
CREATE TABLE Ответ_на_запрос AS SELECT id*2+k id,id Запрос_id FROM Межвед_запрос
CROSS JOIN generate_series(0,1) k WHERE id%13<>0 AND (k=0 OR id%5=0);
CREATE TABLE Жалоба AS SELECT id,id Заявление_id,Дата_и_время_подачи+interval '19 days' Дата_и_время_подачи
FROM Заявление WHERE Статус='Отказано';
CREATE TABLE Решение_по_жалобе AS SELECT id,id Жалоба_id,Дата_и_время_подачи + interval '12 hours' Дата_и_время_решения,
 CASE WHEN id%2=0 THEN 'удовлетворить_полностью' ELSE 'отказать' END Вид_решения FROM Жалоба WHERE id%3<>0;

ALTER TABLE Ведомство ADD PRIMARY KEY(id);
ALTER TABLE Услуга ADD PRIMARY KEY(id);
ALTER TABLE Регламент ADD PRIMARY KEY(id);
ALTER TABLE Пользователь ADD PRIMARY KEY(id);
ALTER TABLE Заявление ADD PRIMARY KEY(id);
ALTER TABLE Событие_статуса ADD PRIMARY KEY(id);
ALTER TABLE Документ_заявления ADD PRIMARY KEY(id,Заявление_id);
ALTER TABLE Версия_документа ADD PRIMARY KEY(id,Документ_id,Заявление_id);
ALTER TABLE Межвед_запрос ADD PRIMARY KEY(id);
ALTER TABLE Ответ_на_запрос ADD PRIMARY KEY(id);
ALTER TABLE Жалоба ADD PRIMARY KEY(id);
ALTER TABLE Решение_по_жалобе ADD PRIMARY KEY(id);
ALTER TABLE Решение_по_жалобе ADD UNIQUE(Жалоба_id);
ANALYZE Ведомство,Услуга,Регламент,Пользователь,Заявление,Событие_статуса,Документ_заявления,Версия_документа,Межвед_запрос,Ответ_на_запрос,Жалоба,Решение_по_жалобе;
SELECT relname,reltuples::bigint FROM pg_class WHERE relnamespace='lr7_trial'::regnamespace AND relkind='r' ORDER BY relname;

SELECT 'q1до';
CREATE TEMP VIEW q1до AS WITH Финиш_заявлений AS (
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
        COALESCE(ф.Дата_завершения, CURRENT_TIMESTAMP)
            > з.Дата_и_время_подачи + р.Срок_оказания_дней * INTERVAL '1 day'
            AS Есть_просрочка,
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

SELECT 'q2до';
CREATE TEMP VIEW q2до AS WITH Статистика_документов AS (
    SELECT
        д.Заявление_id,
        COUNT(DISTINCT д.id) AS Всего_документов,
        SUM(CASE WHEN вд.id IS NULL THEN 1 ELSE 0 END) AS Документов_без_версий
    FROM Документ_заявления д
    LEFT JOIN Версия_документа вд ON вд.Документ_id = д.id AND вд.Заявление_id = д.Заявление_id
    GROUP BY д.Заявление_id
),
Статистика_межвед AS (
    SELECT
        мз.Заявление_id,
        COUNT(DISTINCT мз.id) AS Всего_запросов,
        SUM(
            CASE
                WHEN о.id IS NULL
                     AND мз.Дата_и_время_отправки < CURRENT_TIMESTAMP - INTERVAL '10 days'
                THEN 1
                ELSE 0
            END
        ) AS Просроченных_запросов
    FROM Межвед_запрос мз
    LEFT JOIN Ответ_на_запрос о ON о.Запрос_id = мз.id
    GROUP BY мз.Заявление_id
),
Заявления_с_нарушениями AS (
    SELECT
        з.Номер AS Номер_заявления,
        з.Дата_и_время_подачи AS Дата_подачи,
        CONCAT_WS(' ', п.Фамилия, п.Имя, п.Отчество) AS ФИО_заявителя,
        у.Наименование AS Наименование_услуги,
        в.Наименование AS Наименование_ведомства,
        з.Статус AS Текущий_статус,
        COALESCE(сд.Всего_документов, 0) AS Кол_во_документов,
        COALESCE(сд.Документов_без_версий, 0) AS Кол_во_документов_без_версий,
        COALESCE(см.Всего_запросов, 0) AS Кол_во_запросов,
        COALESCE(см.Просроченных_запросов, 0) AS Кол_во_просроченных_запросов,
        ROUND(
            EXTRACT(EPOCH FROM (CURRENT_TIMESTAMP - з.Дата_и_время_подачи)) / 86400.0,
            2
        ) AS Дней_в_обработке,
        CASE WHEN COALESCE(сд.Всего_документов, 0) = 0 THEN 1 ELSE 0 END AS Нет_документов,
        CASE WHEN COALESCE(сд.Документов_без_версий, 0) > 0 THEN 1 ELSE 0 END AS Нет_версий,
        CASE WHEN COALESCE(см.Просроченных_запросов, 0) > 0 THEN 1 ELSE 0 END AS Нет_ответа
    FROM Заявление з
    JOIN Пользователь п ON п.id = з.Пользователь_id
    JOIN Регламент р ON р.id = з.Регламент_id
    JOIN Услуга у ON у.id = р.Услуга_id
    JOIN Ведомство в ON в.id = у.Ведомство_id
    LEFT JOIN Статистика_документов сд ON сд.Заявление_id = з.id
    LEFT JOIN Статистика_межвед см ON см.Заявление_id = з.id
    WHERE з.Дата_и_время_подачи BETWEEN CURRENT_TIMESTAMP - INTERVAL '6 months' AND CURRENT_TIMESTAMP
      AND з.Статус NOT IN ('Одобрено', 'Отказано')
)
SELECT
    Номер_заявления AS "Номер заявления",
    Дата_подачи AS "Дата подачи",
    ФИО_заявителя AS "ФИО заявителя",
    Наименование_услуги AS "Наименование услуги",
    Наименование_ведомства AS "Ответственное ведомство",
    Текущий_статус AS "Текущий статус",
    Кол_во_документов AS "Приложено документов",
    Кол_во_документов_без_версий AS "Документов без версий",
    Кол_во_запросов AS "Отправлено межвед. запросов",
    Кол_во_просроченных_запросов AS "Запросов без ответа > 10 дн.",
    Дней_в_обработке AS "Дней с момента подачи",
    CASE
        WHEN (Нет_документов + Нет_версий + Нет_ответа) > 1 THEN 'Несколько нарушений'
        WHEN Нет_документов = 1 THEN 'Отсутствуют документы'
        WHEN Нет_версий = 1 THEN 'Отсутствуют версии документов'
        WHEN Нет_ответа = 1 THEN 'Нет ответа ведомства'
    END AS "Категория проблемы"
FROM Заявления_с_нарушениями
WHERE (Нет_документов + Нет_версий + Нет_ответа) > 0
ORDER BY
    (Нет_документов + Нет_версий + Нет_ответа) DESC,
    Дней_в_обработке DESC;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q2до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q2до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q2до;

SELECT 'q3до';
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
    SELECT
        Ведомство_id,
        DATE_TRUNC('month', Дедлайн)::date AS Месяц,
        COUNT(*) AS Впервые_просрочено
    FROM Даты_заявлений
    WHERE COALESCE(Дата_завершения, CURRENT_TIMESTAMP) > Дедлайн
    GROUP BY Ведомство_id, DATE_TRUNC('month', Дедлайн)::date
),
Сводка AS (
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

SELECT 'q4до';
CREATE TEMP VIEW q4до AS WITH История_статусов AS (
    SELECT
        сс.id AS Событие_id,
        сс.Заявление_id,
        сс.Статус_в AS Статус,
        сс.Дата_и_время_события AS Дата_события,
        COALESCE(
            LAG(сс.Статус_в) OVER (PARTITION BY сс.Заявление_id ORDER BY сс.Дата_и_время_события, сс.id),
            сс.Статус_из
        ) AS Предыдущий_статус,
        LAG(сс.Дата_и_время_события) OVER (
            PARTITION BY сс.Заявление_id
            ORDER BY сс.Дата_и_время_события, сс.id
        ) AS Дата_пред_события,
        LEAD(сс.Дата_и_время_события) OVER (
            PARTITION BY сс.Заявление_id
            ORDER BY сс.Дата_и_время_события, сс.id
        ) AS Дата_след_события
    FROM Событие_статуса сс
    JOIN Заявление з ON з.id = сс.Заявление_id
    WHERE з.Дата_и_время_подачи BETWEEN CURRENT_TIMESTAMP - INTERVAL '12 months' AND CURRENT_TIMESTAMP
),
Возвраты AS (
    SELECT
        Событие_id,
        Заявление_id,
        ROW_NUMBER() OVER (
            PARTITION BY Заявление_id
            ORDER BY Дата_события, Событие_id
        ) AS Номер_возврата,
        ROW_NUMBER() OVER (
            PARTITION BY Заявление_id
            ORDER BY Дата_события DESC, Событие_id DESC
        ) AS Номер_с_конца,
        Предыдущий_статус,
        Дата_пред_события,
        Дата_события AS Дата_возврата,
        Дата_след_события,
        EXTRACT(EPOCH FROM (Дата_события - Дата_пред_события)) / 3600.0 AS Часов_от_пред_события,
        EXTRACT(
            EPOCH FROM (COALESCE(Дата_след_события, CURRENT_TIMESTAMP) - Дата_события)
        ) / 3600.0 AS Часов_на_доработке
    FROM История_статусов
    WHERE Статус = 'На доработке'
),
Версии_по_возвратам AS (
    SELECT
        вр.Событие_id,
        COUNT(вд.id) AS Новых_версий
    FROM Возвраты вр
    JOIN Документ_заявления д ON д.Заявление_id = вр.Заявление_id
    JOIN Версия_документа вд ON вд.Документ_id = д.id AND вд.Заявление_id = д.Заявление_id
    WHERE вд.Дата_и_время_создания > вр.Дата_возврата
      AND вд.Дата_и_время_создания < COALESCE(вр.Дата_след_события, CURRENT_TIMESTAMP)
    GROUP BY вр.Событие_id
)
SELECT
    з.Номер AS "Номер заявления",
    у.Наименование AS "Наименование услуги",
    в.Наименование AS "Наименование ведомства",
    з.Дата_и_время_подачи AS "Дата подачи",
    COUNT(*) AS "Количество возвратов",
    ROUND(AVG(вр.Часов_на_доработке)::numeric, 2) AS "Среднее на доработке (ч.)",
    ROUND(MAX(вр.Часов_на_доработке)::numeric, 2) AS "Макс. длительность доработки (ч.)",
    SUM(COALESCE(вв.Новых_версий, 0)) AS "Новых версий документов",
    MAX(вр.Дата_возврата) AS "Дата последнего возврата",
    MAX(CASE WHEN вр.Номер_с_конца = 1 THEN вр.Предыдущий_статус END) AS "Статус перед последним возвратом"
FROM Возвраты вр
JOIN Заявление з ON з.id = вр.Заявление_id
JOIN Регламент р ON р.id = з.Регламент_id
JOIN Услуга у ON у.id = р.Услуга_id
JOIN Ведомство в ON в.id = у.Ведомство_id
LEFT JOIN Версии_по_возвратам вв ON вв.Событие_id = вр.Событие_id
GROUP BY
    вр.Заявление_id,
    з.Номер,
    у.Наименование,
    в.Наименование,
    з.Дата_и_время_подачи
HAVING COUNT(*) >= 2
ORDER BY
    "Количество возвратов" DESC,
    "Макс. длительность доработки (ч.)" DESC;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q4до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q4до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q4до;

SELECT 'q5до';
CREATE TEMP VIEW q5до AS WITH Запросы_по_заявлениям AS (
    SELECT
        Заявление_id,
        COUNT(id) AS Кол_во_запросов
    FROM Межвед_запрос
    GROUP BY Заявление_id
),
Возвраты_по_заявлениям AS (
    SELECT
        Заявление_id,
        COUNT(id) AS Кол_во_возвратов
    FROM Событие_статуса
    WHERE Статус_в = 'На доработке'
    GROUP BY Заявление_id
),
Жалобы_по_заявлениям AS (
    SELECT
        ж.Заявление_id,
        COUNT(ж.id) AS Всего_жалоб,
        COUNT(рж.id) AS Жалоб_с_решением,
        SUM(
            EXTRACT(EPOCH FROM (рж.Дата_и_время_решения - ж.Дата_и_время_подачи)) / 86400.0
        ) AS Сумма_дней_до_решения,
        SUM(
            CASE
                WHEN рж.Вид_решения IN ('удовлетворить_полностью', 'удовлетворить_частично')
                THEN 1 ELSE 0
            END
        ) AS Жалоб_в_пользу_заявителя
    FROM Жалоба ж
    LEFT JOIN Решение_по_жалобе рж ON рж.Жалоба_id = ж.id
    GROUP BY ж.Заявление_id
),
Метрики_услуг AS (
    SELECT
        в.id AS Ведомство_id,
        в.Наименование AS Наименование_ведомства,
        у.id AS Услуга_id,
        у.Наименование AS Наименование_услуги,
        COUNT(з.id) AS Кол_во_заявлений,
        AVG(COALESCE(зм.Кол_во_запросов, 0)) AS Ср_межвед_запросов,
        AVG(COALESCE(зв.Кол_во_возвратов, 0)) AS Ср_возвратов,
        SUM(CASE WHEN COALESCE(зж.Всего_жалоб, 0) > 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(з.id) AS Процент_с_жалобами,
        SUM(зж.Сумма_дней_до_решения) / NULLIF(SUM(зж.Жалоб_с_решением), 0) AS Ср_дней_решения_жалоб,
        SUM(COALESCE(зж.Жалоб_в_пользу_заявителя, 0)) * 100.0 / NULLIF(SUM(COALESCE(зж.Всего_жалоб, 0)), 0) AS Доля_в_пользу_заявителя
    FROM Заявление з
    JOIN Регламент р ON р.id = з.Регламент_id
    JOIN Услуга у ON у.id = р.Услуга_id
    JOIN Ведомство в ON в.id = у.Ведомство_id
    LEFT JOIN Запросы_по_заявлениям зм ON зм.Заявление_id = з.id
    LEFT JOIN Возвраты_по_заявлениям зв ON зв.Заявление_id = з.id
    LEFT JOIN Жалобы_по_заявлениям зж ON зж.Заявление_id = з.id
    WHERE з.Дата_и_время_подачи BETWEEN CURRENT_TIMESTAMP - INTERVAL '12 months' AND CURRENT_TIMESTAMP
    GROUP BY в.id, в.Наименование, у.id, у.Наименование
),
Услуги_с_индексом AS (
    SELECT
        Ведомство_id,
        Наименование_ведомства,
        Услуга_id,
        Наименование_услуги,
        Кол_во_заявлений,
        SUM(Кол_во_заявлений) OVER (PARTITION BY Ведомство_id) AS Всего_по_ведомству,
        ROUND(Ср_межвед_запросов::numeric, 2) AS Ср_межвед_запросов,
        ROUND(Ср_возвратов::numeric, 2) AS Ср_возвратов,
        ROUND(Процент_с_жалобами::numeric, 2) AS Процент_с_жалобами,
        ROUND(Ср_дней_решения_жалоб::numeric, 2) AS Ср_дней_решения_жалоб,
        ROUND(Доля_в_пользу_заявителя::numeric, 2) AS Доля_в_пользу_заявителя,
        ROUND(
            ((Ср_межвед_запросов * 2) + (Ср_возвратов * 3) + (Процент_с_жалобами * 0.1))::numeric,
            2
        ) AS Интегральный_показатель
    FROM Метрики_услуг
)
SELECT
    Наименование_ведомства AS "Наименование ведомства",
    Наименование_услуги AS "Наименование услуги",
    Кол_во_заявлений AS "Заявлений по услуге",
    Всего_по_ведомству AS "Заявлений по ведомству",
    Ср_межвед_запросов AS "Ср. межвед. запросов",
    Ср_возвратов AS "Ср. возвратов на доработку",
    Процент_с_жалобами AS "% заявлений с жалобами",
    Ср_дней_решения_жалоб AS "Ср. дней до решения жалоб",
    Доля_в_пользу_заявителя AS "Доля жалоб в пользу заявителя (%)",
    Интегральный_показатель AS "Показатель сложности",
    DENSE_RANK() OVER (ORDER BY Интегральный_показатель DESC) AS "Место в общем рейтинге",
    DENSE_RANK() OVER (PARTITION BY Ведомство_id ORDER BY Интегральный_показатель DESC) AS "Место внутри ведомства",
    NTILE(4) OVER (ORDER BY Интегральный_показатель DESC, Услуга_id) AS "Группа сложности"
FROM Услуги_с_индексом
WHERE Кол_во_заявлений >= 15
ORDER BY
    Интегральный_показатель DESC,
    Кол_во_заявлений DESC;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q5до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q5до;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q5до;

CREATE INDEX finish_idx ON Событие_статуса(Заявление_id, Дата_и_время_события)
    WHERE Статус_в IN ('Одобрено', 'Отказано');
CREATE INDEX returns_idx ON Событие_статуса(Заявление_id) WHERE Статус_в='На доработке';
CREATE INDEX events_idx ON Событие_статуса(Заявление_id, Дата_и_время_события, id);
CREATE INDEX versions_idx ON Версия_документа(Заявление_id, Дата_и_время_создания);
ANALYZE Событие_статуса, Версия_документа;

SELECT 'q3после';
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

SELECT 'q4после';
CREATE TEMP VIEW q4после AS WITH Повторные AS (
    SELECT Заявление_id
    FROM Событие_статуса
    WHERE Статус_в = 'На доработке'
    GROUP BY Заявление_id
    HAVING COUNT(*) >= 2
),
История_статусов AS (
    SELECT
        сс.id AS Событие_id,
        сс.Заявление_id,
        сс.Статус_в AS Статус,
        сс.Дата_и_время_события AS Дата_события,
        COALESCE(
            LAG(сс.Статус_в) OVER (PARTITION BY сс.Заявление_id ORDER BY сс.Дата_и_время_события, сс.id),
            сс.Статус_из
        ) AS Предыдущий_статус,
        LEAD(сс.Дата_и_время_события) OVER (
            PARTITION BY сс.Заявление_id
            ORDER BY сс.Дата_и_время_события, сс.id
        ) AS Дата_след_события
    FROM Событие_статуса сс
    JOIN Повторные п ON п.Заявление_id = сс.Заявление_id
    JOIN Заявление з ON з.id = сс.Заявление_id
    WHERE з.Дата_и_время_подачи BETWEEN CURRENT_TIMESTAMP - INTERVAL '12 months' AND CURRENT_TIMESTAMP
),
Возвраты AS (
    SELECT
        Событие_id,
        Заявление_id,
        ROW_NUMBER() OVER (
            PARTITION BY Заявление_id
            ORDER BY Дата_события DESC, Событие_id DESC
        ) AS Номер_с_конца,
        Предыдущий_статус,
        Дата_события AS Дата_возврата,
        Дата_след_события,
        EXTRACT(
            EPOCH FROM (COALESCE(Дата_след_события, CURRENT_TIMESTAMP) - Дата_события)
        ) / 3600.0 AS Часов_на_доработке
    FROM История_статусов
    WHERE Статус = 'На доработке'
),
Версии_по_возвратам AS (
    SELECT
        вр.Событие_id,
        COUNT(вд.id) AS Новых_версий
    FROM Возвраты вр
    JOIN Версия_документа вд ON вд.Заявление_id = вр.Заявление_id
    WHERE вд.Дата_и_время_создания > вр.Дата_возврата
      AND вд.Дата_и_время_создания < COALESCE(вр.Дата_след_события, CURRENT_TIMESTAMP)
    GROUP BY вр.Событие_id
)
SELECT
    з.Номер AS "Номер заявления",
    у.Наименование AS "Наименование услуги",
    в.Наименование AS "Наименование ведомства",
    з.Дата_и_время_подачи AS "Дата подачи",
    COUNT(*) AS "Количество возвратов",
    ROUND(AVG(вр.Часов_на_доработке)::numeric, 2) AS "Среднее на доработке (ч.)",
    ROUND(MAX(вр.Часов_на_доработке)::numeric, 2) AS "Макс. длительность доработки (ч.)",
    SUM(COALESCE(вв.Новых_версий, 0)) AS "Новых версий документов",
    MAX(вр.Дата_возврата) AS "Дата последнего возврата",
    MAX(CASE WHEN вр.Номер_с_конца = 1 THEN вр.Предыдущий_статус END) AS "Статус перед последним возвратом"
FROM Возвраты вр
JOIN Заявление з ON з.id = вр.Заявление_id
JOIN Регламент р ON р.id = з.Регламент_id
JOIN Услуга у ON у.id = р.Услуга_id
JOIN Ведомство в ON в.id = у.Ведомство_id
LEFT JOIN Версии_по_возвратам вв ON вв.Событие_id = вр.Событие_id
GROUP BY
    вр.Заявление_id,
    з.Номер,
    у.Наименование,
    в.Наименование,
    з.Дата_и_время_подачи
HAVING COUNT(*) >= 2
ORDER BY
    "Количество возвратов" DESC,
    "Макс. длительность доработки (ч.)" DESC;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q4после;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q4после;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM q4после;

-- Условие охватывает все версии.
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM Версия_документа WHERE Заявление_id > 0;
SELECT 'Различия №3',count(*) FROM (
 (TABLE q3до EXCEPT ALL TABLE q3после) UNION ALL
 (TABLE q3после EXCEPT ALL TABLE q3до)) diff;
SELECT 'Различия №4',count(*) FROM (
 (TABLE q4до EXCEPT ALL TABLE q4после) UNION ALL
 (TABLE q4после EXCEPT ALL TABLE q4до)) diff;
ROLLBACK;
