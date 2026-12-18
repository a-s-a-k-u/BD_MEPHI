SELECT в.Наименование AS "Ведомство",
       COUNT(DISTINCT у.id) AS "Услуг в справочнике",
       COUNT(DISTINCT CASE WHEN з.id IS NOT NULL THEN у.id END) AS "Услуг с заявлениями",
       COUNT(з.id) AS "Подано за 12 месяцев"
FROM Ведомство в
LEFT JOIN Услуга у ON у.Ведомство_id = в.id
LEFT JOIN Регламент р ON р.Услуга_id = у.id
LEFT JOIN Заявление з ON з.Регламент_id = р.id
    AND з.Дата_и_время_подачи BETWEEN CURRENT_TIMESTAMP - INTERVAL '12 months' AND CURRENT_TIMESTAMP
GROUP BY в.id, в.Наименование
ORDER BY в.Наименование;

SELECT
    ж.Заявление_id	AS "ID заявления",
    COUNT(ж.id)	AS "Всего жалоб",
    COUNT(рж.id)	AS "Жалоб с решением",
    ROUND(
        SUM(
            EXTRACT(EPOCH FROM (рж.Дата_и_время_решения - ж.Дата_и_время_подачи)) / 86400.0
        )::numeric,
        2
    )	AS "Сумма дней до решения",
    SUM(
        CASE
            WHEN рж.Вид_решения IN ('удовлетворить_полностью', 'удовлетворить_частично')
            THEN 1 ELSE 0
        END
    )	AS "В пользу заявителя"
FROM Жалоба ж
LEFT JOIN Решение_по_жалобе рж	ON рж.Жалоба_id = ж.id
GROUP BY ж.Заявление_id
ORDER BY ж.Заявление_id;

WITH Запросы_по_заявлениям AS (
    SELECT
        Заявление_id,
        COUNT(id)	AS Кол_во_запросов
    FROM Межвед_запрос
    GROUP BY Заявление_id
),
Возвраты_по_заявлениям AS (
    SELECT
        Заявление_id,
        COUNT(id)	AS Кол_во_возвратов
    FROM Событие_статуса
    WHERE Статус_в = 'На доработке'
    GROUP BY Заявление_id
),
Жалобы_по_заявлениям AS (
    SELECT
        ж.Заявление_id,
        COUNT(ж.id)	AS Всего_жалоб,
        COUNT(рж.id)	AS Жалоб_с_решением,
        SUM(
            EXTRACT(EPOCH FROM (рж.Дата_и_время_решения - ж.Дата_и_время_подачи)) / 86400.0
        )	AS Сумма_дней_до_решения,
        SUM(
            CASE
                WHEN рж.Вид_решения IN ('удовлетворить_полностью', 'удовлетворить_частично')
                THEN 1 ELSE 0
            END
        )	AS Жалоб_в_пользу_заявителя
    FROM Жалоба ж
    LEFT JOIN Решение_по_жалобе рж	ON рж.Жалоба_id = ж.id
    GROUP BY ж.Заявление_id
)
SELECT
    в.Наименование	AS "Ведомство",
    у.Наименование	AS "Услуга",
    COUNT(з.id)	AS "Количество заявлений",
    ROUND(AVG(COALESCE(зм.Кол_во_запросов, 0))::numeric, 2)	AS "Ср. межвед. запросов",
    ROUND(AVG(COALESCE(зв.Кол_во_возвратов, 0))::numeric, 2)	AS "Ср. возвратов",
    ROUND(
        SUM(CASE WHEN COALESCE(зж.Всего_жалоб, 0) > 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(з.id),
        2
    )	AS "% заявлений с жалобами",
    ROUND(
        (SUM(зж.Сумма_дней_до_решения) / NULLIF(SUM(зж.Жалоб_с_решением), 0))::numeric,
        2
    )	AS "Ср. дней до решения",
    ROUND(
        SUM(COALESCE(зж.Жалоб_в_пользу_заявителя, 0)) * 100.0 / NULLIF(SUM(COALESCE(зж.Всего_жалоб, 0)), 0),
        2
    )	AS "Доля в пользу заявителя (%)"
FROM Заявление з
JOIN Регламент р	ON р.id = з.Регламент_id
JOIN Услуга у	ON у.id = р.Услуга_id
JOIN Ведомство в	ON в.id = у.Ведомство_id
LEFT JOIN Запросы_по_заявлениям зм	ON зм.Заявление_id = з.id
LEFT JOIN Возвраты_по_заявлениям зв	ON зв.Заявление_id = з.id
LEFT JOIN Жалобы_по_заявлениям зж	ON зж.Заявление_id = з.id
WHERE з.Дата_и_время_подачи BETWEEN CURRENT_TIMESTAMP - INTERVAL '12 months' AND CURRENT_TIMESTAMP
GROUP BY в.id, в.Наименование, у.id, у.Наименование
HAVING COUNT(з.id) >= 15
ORDER BY "Количество заявлений" DESC;
