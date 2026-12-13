-- FUNCTION 1. Расчет стоимости заправки
-- Скалярная функция
-- Назначение: вычисляет общую стоимость топлива по объёму и цене за литр
-- Параметры: объем топлива и цена за литр

CREATE OR REPLACE FUNCTION calculate_fuel_cost(
    p_volume_liters NUMERIC,
    p_price_per_liter NUMERIC
)
RETURNS NUMERIC(14, 2)
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS
$$
BEGIN
    IF p_volume_liters <= 0 THEN
        RAISE EXCEPTION
            'Объем топлива должен быть больше нуля';
    END IF;

    IF p_price_per_liter < 0 THEN
        RAISE EXCEPTION
            'Цена за литр не может быть отрицательной';
    END IF;

    RETURN ROUND(p_volume_liters * p_price_per_liter, 2);
END;
$$;

-- Проверка функции

SELECT calculate_fuel_cost(50, 68.50) AS total_cost;

-- Негативный тест
-- SELECT calculate_fuel_cost(-10, 68.50);


-- FUNCTION 2. Отчет о заправках за период
-- Табличная функция RETURNS TABLE
-- Назначение: получить список всех зарегистрированных заправок за выбранный период с указанием техники, вида топлива, сотрудника и стоимости
-- Параметры: начало периода и конец периода

CREATE OR REPLACE FUNCTION get_fuel_report_by_period(
    p_start_date DATE,
    p_end_date DATE
)
RETURNS TABLE (
    fuel_record_id INTEGER,
    inventory_number VARCHAR(50),
    fuel_type VARCHAR(50),
    employee_name TEXT,
    fueled_at TIMESTAMP,
    volume_liters NUMERIC(10, 2),
    price_per_liter NUMERIC(12, 2),
    total_cost NUMERIC(14, 2)
)
LANGUAGE plpgsql
STABLE
AS
$$
BEGIN
    IF p_start_date IS NULL OR p_end_date IS NULL THEN
        RAISE EXCEPTION
            'Даты начала и окончания периода должны быть указаны';
    END IF;

    IF p_start_date > p_end_date THEN
        RAISE EXCEPTION
            'Дата начала периода не может быть позже даты окончания';
    END IF;

    RETURN QUERY
    SELECT
        fr.fuel_record_id,
        eq.inventory_number,
        ft.name AS fuel_type,
        CONCAT_WS(' ', e.last_name, e.first_name, e.middle_name) AS employee_name,
        fr.fueled_at,
        fr.volume_liters,
        fr.price_per_liter,
        ROUND(fr.volume_liters * fr.price_per_liter, 2) AS total_cost
    FROM fuel_records fr
    JOIN equipment eq
        ON fr.equipment_id = eq.equipment_id
    JOIN fuel_types ft
        ON fr.fuel_type_id = ft.fuel_type_id
    JOIN employees e
        ON fr.employee_id = e.employee_id
    WHERE fr.fueled_at >= p_start_date::TIMESTAMP
      AND fr.fueled_at < (p_end_date + 1)::TIMESTAMP
    ORDER BY fr.fueled_at;
END;
$$;

-- Проверка функции

SELECT *
FROM get_fuel_report_by_period(
    '2025-01-01',
    '2025-12-31'
);

SELECT COUNT(*)
FROM get_fuel_report_by_period(
    '2025-01-01',
    '2025-12-31'
);

-- Отрицательный тест
-- SELECT *
-- FROM get_fuel_report_by_period(
--     '2025-12-31',
--     '2025-01-01'
-- );


-- FUNCTION 3. Регистрация заправки техники
-- Бизнес-операция с проверками
-- Назначение: зарегистрировать новую заправку в таблице fuel_records
-- Параметры: ID техники, ID типа топлива, ID сотрудника, объем литров, цена за литр.

CREATE OR REPLACE FUNCTION register_fuel_record(
    p_equipment_id INTEGER,
    p_fuel_type_id INTEGER,
    p_employee_id INTEGER,
    p_volume_liters NUMERIC(10, 2),
    p_price_per_liter NUMERIC(12, 2)
)
RETURNS INTEGER
LANGUAGE plpgsql
AS
$$
DECLARE
    v_status_id INTEGER;
    v_is_active BOOLEAN;
    v_fuel_record_id INTEGER;
BEGIN
    -- Проверка существования техники и получение её статуса
    SELECT status_id
    INTO v_status_id
    FROM equipment
    WHERE equipment_id = p_equipment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Техника с ID % не найдена', p_equipment_id;
    END IF;

    -- Проверка статуса техники
    IF EXISTS (
        SELECT 1
        FROM equipment_statuses
        WHERE status_id = v_status_id
          AND name = 'Списана'
    ) THEN
        RAISE EXCEPTION
            'Нельзя зарегистрировать заправку списанной техники';
    END IF;

    -- Проверка существования вида топлива
    IF NOT EXISTS (
        SELECT 1
        FROM fuel_types
        WHERE fuel_type_id = p_fuel_type_id
    ) THEN
        RAISE EXCEPTION
            'Вид топлива с ID % не найден', p_fuel_type_id;
    END IF;

    -- Проверка существования и активности сотрудника
    SELECT is_active
    INTO v_is_active
    FROM employees
    WHERE employee_id = p_employee_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Сотрудник с ID % не найден', p_employee_id;
    END IF;

    IF NOT v_is_active THEN
        RAISE EXCEPTION
            'Нельзя зарегистрировать заправку от имени неактивного сотрудника';
    END IF;

    -- Проверка объема топлива
    IF p_volume_liters IS NULL OR p_volume_liters <= 0 THEN
        RAISE EXCEPTION
            'Объем топлива должен быть больше нуля';
    END IF;

    -- Проверка цены
    IF p_price_per_liter IS NULL OR p_price_per_liter < 0 THEN
        RAISE EXCEPTION
            'Цена за литр не может быть отрицательной';
    END IF;

    -- Регистрация заправки
    INSERT INTO fuel_records (
        equipment_id,
        fuel_type_id,
        employee_id,
        fueled_at,
        volume_liters,
        price_per_liter
    )
    VALUES (
        p_equipment_id,
        p_fuel_type_id,
        p_employee_id,
        CURRENT_TIMESTAMP,
        p_volume_liters,
        p_price_per_liter
    )
    RETURNING fuel_record_id INTO v_fuel_record_id;

    RETURN v_fuel_record_id;
END;
$$;

-- Тесты

-- SELECT register_fuel_record(
--     1,      -- ID техники
--     1,      -- ID дизельного топлива
--     1,      -- ID сотрудника
--     100.00, -- Объем топлива
--     65.50   -- Цена за литр
-- ) AS new_fuel_record_id;

-- Ожидаемый результат: вывод ID добавленной записи.

-- Отрицательный тест
-- SELECT register_fuel_record(999, 1, 1, 100, 65.50); -- Несуществующая техника
-- SELECT register_fuel_record(39, 1, 1, 100, 65.50); -- Списанная техника
-- SELECT register_fuel_record(1, 1, 999, 100, 65.50); -- Несуществующий сотрудник
-- SELECT register_fuel_record(1, 1, 1, -10, 65.50); -- Некорректный объем