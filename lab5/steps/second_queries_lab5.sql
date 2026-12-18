SELECT
    д.Заявление_id,
    COUNT(DISTINCT д.id) AS "Всего документов",
    SUM(CASE WHEN вд.id IS NULL THEN 1 ELSE 0 END) AS "Документов без версий"
FROM Документ_заявления д
LEFT JOIN Версия_документа вд ON вд.Документ_id = д.id AND вд.Заявление_id = д.Заявление_id
GROUP BY д.Заявление_id
ORDER BY д.Заявление_id;

SELECT
    мз.Заявление_id,
    COUNT(DISTINCT мз.id) AS "Всего межвед. запросов",
    SUM(
        CASE
            WHEN о.id IS NULL
                 AND мз.Дата_и_время_отправки < CURRENT_TIMESTAMP - INTERVAL '10 days'
            THEN 1
            ELSE 0
        END
    ) AS "Запросов без ответа > 10 дн."
FROM Межвед_запрос мз
LEFT JOIN Ответ_на_запрос о ON о.Запрос_id = мз.id
GROUP BY мз.Заявление_id
ORDER BY мз.Заявление_id;
