WITH Месяцы AS (
    SELECT
        generate_series(
            DATE_TRUNC('month', CURRENT_DATE) - INTERVAL '12 months',
            DATE_TRUNC('month', CURRENT_DATE) - INTERVAL '1 month',
            INTERVAL '1 month'
        )::date	AS Отчетный_месяц
)
SELECT
    в.id	AS Ведомство_id,
    в.Наименование	AS "Ведомство",
    TO_CHAR(м.Отчетный_месяц, 'YYYY-MM')	AS "Отчетный месяц"
FROM Ведомство в
CROSS JOIN Месяцы м
ORDER BY в.Наименование, м.Отчетный_месяц;

WITH Финиш_заявлений AS (
    SELECT
        Заявление_id,
        MIN(Дата_и_время_события)	AS Дата_завершения
    FROM Событие_статуса
    WHERE Статус_в IN ('Одобрено', 'Отказано')
    GROUP BY Заявление_id
)
SELECT
    в.Наименование	AS "Ведомство",
    DATE_TRUNC('month', ф.Дата_завершения)::date	AS "Месяц завершения",
    COUNT(з.id)	AS "Завершено",
    SUM(
        CASE
            WHEN ф.Дата_завершения > з.Дата_и_время_подачи + (р.Срок_оказания_дней * INTERVAL '1 day')
            THEN 1 ELSE 0
        END
    )	AS "Просроченных завершений",
    ROUND(
        AVG(EXTRACT(EPOCH FROM (ф.Дата_завершения - з.Дата_и_время_подачи)) / 86400.0)::numeric,
        2
    )	AS "Средняя длительность (дней)"
FROM Финиш_заявлений ф
JOIN Заявление з	ON з.id = ф.Заявление_id
JOIN Регламент р	ON р.id = з.Регламент_id
JOIN Услуга у	ON у.id = р.Услуга_id
JOIN Ведомство в	ON в.id = у.Ведомство_id
WHERE ф.Дата_завершения >= DATE_TRUNC('month', CURRENT_DATE) - INTERVAL '12 months'
  AND ф.Дата_завершения < DATE_TRUNC('month', CURRENT_DATE)
GROUP BY в.id, в.Наименование, DATE_TRUNC('month', ф.Дата_завершения)::date
ORDER BY в.Наименование, "Месяц завершения";
