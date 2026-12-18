-- Статистика ведомств за 12 полных месяцев
WITH Месяцы AS (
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
