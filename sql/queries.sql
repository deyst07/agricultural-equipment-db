-- Какие единицы сельскохозяйственной техники, находящиеся в эксплуатации, имеют наибольшую наработку двигателя?
-- Это полезно механику: техника с большой наработкой может требовать повышенного внимания.
-- QUERY 1. Техника с наибольшей наработкой
-- WHERE, ORDER BY, LIMIT

SELECT
    inventory_number,
    year_of_manufacture,
    engine_hours
FROM equipment
WHERE status_id = 1
  AND engine_hours > 0
ORDER BY engine_hours DESC
LIMIT 10;


-- Какая техника находится на предприятии, кто её произвёл, к какому типу она относится и в каком состоянии находится?
-- Это позволяет получить сводную информацию обо всей технике предприятия.
-- QUERY 2. Реестр сельскохозяйственной техники
-- INNER JOIN (5 таблиц)

SELECT
    e.inventory_number,
    em.model_name,
    m.name AS manufacturer,
    et.name AS equipment_type,
    es.name AS equipment_status,
    e.year_of_manufacture
FROM equipment e
INNER JOIN equipment_models em
    ON e.model_id = em.model_id
INNER JOIN manufacturers m
    ON em.manufacturer_id = m.manufacturer_id
INNER JOIN equipment_types et
    ON em.equipment_type_id = et.equipment_type_id
INNER JOIN equipment_statuses es
    ON e.status_id = es.status_id
ORDER BY
    et.name,
    m.name,
    e.inventory_number;


-- Какие работы были выполнены, на каких полях, кто за них отвечал и какая техника использовалась?
-- Полноценный отчёт для руководителя предприятия.
-- QUERY 3. Отчет о выполненных сельскохозяйственных работах
-- INNER JOIN (7 таблиц)

SELECT
    wa.assignment_id,
    wt.name AS work_type,
    f.name AS field_name,
    CONCAT_WS(' ', e.last_name, e.first_name) AS employee_name,
    eq.inventory_number,
    wa.planned_start,
    wa.planned_end,
    wa.actual_start,
    wa.actual_end
FROM work_assignments wa
INNER JOIN work_types wt
    ON wa.work_type_id = wt.work_type_id
INNER JOIN fields f
    ON wa.field_id = f.field_id
INNER JOIN employees e
    ON wa.employee_id = e.employee_id
INNER JOIN assignment_statuses ast
    ON wa.status_id = ast.status_id
INNER JOIN assignment_equipment ae
    ON wa.assignment_id = ae.assignment_id
INNER JOIN equipment eq
    ON ae.equipment_id = eq.equipment_id
WHERE ast.name = 'Завершено'
ORDER BY wa.actual_start DESC, wa.assignment_id;


-- Какая техника предприятия ещё ни разу не была назначена на сельскохозяйственные работы?
-- Полезно для поиска простаивающей техники и анализа её загрузки.
-- QUERY 4. Техника, не задействованная в заданиях
-- LEFT JOIN

SELECT
    e.equipment_id,
    e.inventory_number,
    em.model_name,
    et.name AS equipment_type,
    es.name AS equipment_status
FROM equipment e
LEFT JOIN assignment_equipment ae
    ON e.equipment_id = ae.equipment_id
JOIN equipment_models em
    ON e.model_id = em.model_id
JOIN equipment_types et
    ON em.equipment_type_id = et.equipment_type_id
JOIN equipment_statuses es
    ON e.status_id = es.status_id
WHERE ae.assignment_id IS NULL
ORDER BY e.inventory_number;


-- Какая техника чаще всего назначалась для выполнения сельскохозяйственных работ?
-- Позволяет оценить загрузку техники и выявить единицы, которые используются особенно интенсивно.
-- QUERY 5. Количество заданий для каждой единицы техники
-- GROUP BY, COUNT, HAVING

SELECT
    e.inventory_number,
    COUNT(ae.assignment_id) AS assignment_count
FROM equipment e
JOIN assignment_equipment ae
    ON e.equipment_id = ae.equipment_id
GROUP BY
    e.equipment_id,
    e.inventory_number
HAVING COUNT(ae.assignment_id) >= 5
ORDER BY assignment_count DESC, e.inventory_number;


-- Какие единицы техники имеют наибольшие суммарные расходы на топливо?
-- Это полезно для анализа эксплуатационных затрат предприятия.
-- QUERY 6. Расходы на топливо по каждой единице техники
-- GROUP BY, SUM, AVG, HAVING

SELECT
    e.inventory_number,
    COUNT(fr.fuel_record_id) AS refueling_count,
    ROUND(SUM(fr.volume_liters), 2) AS total_liters,
    ROUND(SUM(fr.volume_liters * fr.price_per_liter), 2) AS total_cost,
    ROUND(AVG(fr.volume_liters * fr.price_per_liter), 2) AS average_refueling_cost
FROM fuel_records fr
JOIN equipment e
    ON fr.equipment_id = e.equipment_id
GROUP BY
    e.equipment_id,
    e.inventory_number
HAVING SUM(fr.volume_liters * fr.price_per_liter) > 85000
ORDER BY total_cost DESC;


-- Какие единицы техники имеют наработку двигателя выше среднего значения по всему парку техники?
-- Это позволяет выявить технику с повышенной наработкой и обратить на неё внимание.
-- QUERY 7. Техника с наработкой выше средней
-- Скалярный подзапрос

SELECT
    inventory_number,
    engine_hours
FROM equipment
WHERE engine_hours > (
    SELECT AVG(engine_hours)
    FROM equipment
)
ORDER BY engine_hours DESC;


-- Какие сотрудники выполняли или регистрировали техническое обслуживание техники?
-- Это позволит получить список сотрудников, которые имеют записи в журнале обслуживания.
-- QUERY 8. Сотрудники, участвовавшие в обслуживании техники
-- Подзапрос EXISTS

SELECT
    e.employee_id,
    e.last_name,
    e.first_name,
    e.middle_name
FROM employees e
WHERE EXISTS (
    SELECT 1
    FROM maintenance_records mr
    WHERE mr.employee_id = e.employee_id
)
ORDER BY e.last_name, e.first_name;


-- Сколько предприятие потратило на топливо для каждого типа сельскохозяйственной техники?
-- Это позволит сравнить эксплуатационные расходы.
-- QUERY 9. Расходы на топливо по типам техники
-- CTE (WITH)

WITH equipment_fuel_costs AS (
    SELECT
        e.equipment_id,
        et.name AS equipment_type,
        SUM(fr.volume_liters * fr.price_per_liter) AS total_cost
    FROM equipment e
    JOIN equipment_models em
        ON e.model_id = em.model_id
    JOIN equipment_types et
        ON em.equipment_type_id = et.equipment_type_id
    JOIN fuel_records fr
        ON e.equipment_id = fr.equipment_id
    GROUP BY
        e.equipment_id,
        et.name
)
SELECT
    equipment_type,
    COUNT(equipment_id) AS equipment_count,
    ROUND(SUM(total_cost), 2) AS total_fuel_cost
FROM equipment_fuel_costs
GROUP BY equipment_type
ORDER BY total_fuel_cost DESC;


-- Какие единицы техники лидируют по расходам на топливо внутри своего типа?
-- Это позволит сравнить эксплуатационные затраты похожей техники между собой.
-- QUERY 10. Рейтинг техники по расходам на топливо
-- Оконная функция ROW_NUMBER()

WITH equipment_costs AS (
    SELECT
        e.equipment_id,
        e.inventory_number,
        et.name AS equipment_type,
        SUM(fr.volume_liters * fr.price_per_liter) AS total_cost
    FROM equipment e
    JOIN equipment_models em
        ON e.model_id = em.model_id
    JOIN equipment_types et
        ON em.equipment_type_id = et.equipment_type_id
    JOIN fuel_records fr
        ON e.equipment_id = fr.equipment_id
    GROUP BY
        e.equipment_id,
        e.inventory_number,
        et.name
)
SELECT
    inventory_number,
    equipment_type,
    ROUND(total_cost, 2) AS total_cost,
    ROW_NUMBER() OVER (
        PARTITION BY equipment_type
        ORDER BY total_cost DESC
    ) AS position_in_type
FROM equipment_costs
ORDER BY equipment_type, position_in_type;


-- Какие сотрудники участвовали в выполнении сельскохозяйственных заданий или регистрировали техническое обслуживание?
-- Здесь применим UNION, чтобы объединить сотрудников из двух разных процессов в один список.
-- QUERY 11. Сотрудники, участвовавшие в работах или обслуживании
-- Операция над множествами UNION

SELECT
    e.employee_id,
    e.last_name,
    e.first_name
FROM employees e
WHERE EXISTS (
    SELECT 1
    FROM work_assignments wa
    WHERE wa.employee_id = e.employee_id
)

UNION

SELECT
    e.employee_id,
    e.last_name,
    e.first_name
FROM employees e
WHERE EXISTS (
    SELECT 1
    FROM maintenance_records mr
    WHERE mr.employee_id = e.employee_id
)

ORDER BY last_name, first_name;


-- Каков стаж сотрудников предприятия и как распределяются сотрудники по категориям стажа?
-- Полезен для анализа кадрового состава предприятия.
-- QUERY 12. Анализ стажа сотрудников
-- CASE, функции дат и строк

SELECT
    employee_id,
    UPPER(CONCAT_WS(' ', last_name, first_name, middle_name)) AS full_name,
    TO_CHAR(hire_date, 'DD.MM.YYYY') AS hire_date,
    EXTRACT(YEAR FROM AGE(CURRENT_DATE, hire_date))::INTEGER AS years_of_service,
    CASE
        WHEN AGE(CURRENT_DATE, hire_date) < INTERVAL '2 years'
            THEN 'Менее 2 лет'
        WHEN AGE(CURRENT_DATE, hire_date) <= INTERVAL '5 years'
            THEN 'От 2 до 5 лет'
        ELSE 'Более 5 лет'
    END AS experience_category
FROM employees
ORDER BY hire_date;


-- Как посмотреть историю технического обслуживания каждой единицы техники с указанием вида обслуживания, ответственного сотрудника, даты и стоимости?
-- Такой отчёт механику не придётся каждый раз собирать вручную через несколько таблиц. Мы создадим представление.
-- QUERY 13. Представление истории обслуживания техники
-- CREATE VIEW

CREATE OR REPLACE VIEW v_equipment_maintenance_history AS
SELECT
    mr.maintenance_id,
    eq.inventory_number,
    em.model_name,
    mt.name AS maintenance_type,
    CONCAT(e.last_name, ' ', e.first_name) AS employee_name,
    mr.performed_at,
    mr.engine_hours,
    mr.cost,
    mr.notes
FROM maintenance_records mr
JOIN equipment eq
    ON mr.equipment_id = eq.equipment_id
JOIN equipment_models em
    ON eq.model_id = em.model_id
JOIN maintenance_types mt
    ON mr.maintenance_type_id = mt.maintenance_type_id
JOIN employees e
    ON mr.employee_id = e.employee_id;


-- Какая техника давно не проходила техническое обслуживание?
-- Это полезно механику для контроля истории обслуживания и планирования следующих проверок.
-- QUERY 14. Дата последнего технического обслуживания
-- LEFT JOIN, MAX, GROUP BY

SELECT
    e.inventory_number,
    em.model_name,
    MAX(mr.performed_at) AS last_maintenance_date,
    CURRENT_DATE - MAX(mr.performed_at)::DATE AS days_since_maintenance
FROM equipment e
JOIN equipment_models em
    ON e.model_id = em.model_id
LEFT JOIN maintenance_records mr
    ON e.equipment_id = mr.equipment_id
GROUP BY
    e.equipment_id,
    e.inventory_number,
    em.model_name
ORDER BY last_maintenance_date NULLS FIRST;


-- Какие сельскохозяйственные задания были выполнены раньше срока, вовремя или с опозданием?
-- Это полезно для оценки соблюдения графика работ и эффективности планирования.
-- QUERY 15. Анализ соблюдения сроков выполнения работ
-- CASE, сравнение дат, JOIN

SELECT
    wa.assignment_id,
    wt.name AS work_type,
    f.name AS field_name,
    wa.planned_end,
    wa.actual_end,
    CASE
        WHEN wa.actual_end::DATE < wa.planned_end::DATE
            THEN 'Выполнено раньше срока'
        WHEN wa.actual_end::DATE = wa.planned_end::DATE
            THEN 'Выполнено вовремя'
        ELSE 'Выполнено с опозданием'
    END AS completion_status,
    (wa.actual_end::DATE - wa.planned_end::DATE) AS delay_days
FROM work_assignments wa
JOIN work_types wt
    ON wa.work_type_id = wt.work_type_id
JOIN fields f
    ON wa.field_id = f.field_id
JOIN assignment_statuses ast
    ON wa.status_id = ast.status_id
WHERE ast.name = 'Завершено'
ORDER BY delay_days DESC, wa.assignment_id;


-- Какие сотрудники предприятия не имеют зарегистрированных записей о техническом обслуживании?
-- Это позволит определить сотрудников, которые пока не задействованы в данном процессе.
-- QUERY 16. Сотрудники без записей об обслуживании
-- Операция над множествами EXCEPT

SELECT
    employee_id,
    last_name,
    first_name
FROM employees

EXCEPT

SELECT
    e.employee_id,
    e.last_name,
    e.first_name
FROM employees e
JOIN maintenance_records mr
    ON e.employee_id = mr.employee_id

ORDER BY last_name, first_name;