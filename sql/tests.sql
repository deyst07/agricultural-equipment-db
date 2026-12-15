-- ТЕСТИРОВАНИЕ ТРИГГЕРОВ
-- Все проверки выполняются внутри транзакции, в конце изменения откатываются.


BEGIN;

DO
$$
DECLARE
    v_assignment_id INTEGER;
    v_maintenance_id INTEGER;
    v_audit_count BIGINT;
    v_audit_after BIGINT;
BEGIN
    RAISE NOTICE 'ТЕСТ 1. BEFORE INSERT/UPDATE: проверка активности сотрудника';

    -- Корректная операция: активный сотрудник назначается на задание.
    INSERT INTO work_assignments (
        field_id, work_type_id, employee_id, status_id,
        planned_start, planned_end
    )
    VALUES (
        1, 1, 1, 1,
        CURRENT_TIMESTAMP + INTERVAL '1 day',
        CURRENT_TIMESTAMP + INTERVAL '2 days'
    )
    RETURNING assignment_id INTO v_assignment_id;

    RAISE NOTICE 'Корректная вставка прошла. assignment_id = %', v_assignment_id;

    -- Некорректная операция: сотрудник 26 неактивен.
    BEGIN
        INSERT INTO work_assignments (
            field_id, work_type_id, employee_id, status_id,
            planned_start, planned_end
        )
        VALUES (
            1, 1, 26, 1,
            CURRENT_TIMESTAMP + INTERVAL '1 day',
            CURRENT_TIMESTAMP + INTERVAL '2 days'
        );

        RAISE EXCEPTION 'ОШИБКА ТЕСТА: триггер пропустил неактивного сотрудника';
    EXCEPTION
        WHEN SQLSTATE 'P0001' THEN
            IF SQLERRM = 'ОШИБКА ТЕСТА: триггер пропустил неактивного сотрудника' THEN
                RAISE;
            END IF;
            RAISE NOTICE 'Ожидаемое отклонение: %', SQLERRM;
    END;

    -- Проверка UPDATE: назначение неактивного сотрудника также запрещено.
    BEGIN
        UPDATE work_assignments
        SET employee_id = 26
        WHERE assignment_id = v_assignment_id;

        RAISE EXCEPTION 'ОШИБКА ТЕСТА: триггер пропустил UPDATE неактивного сотрудника';
    EXCEPTION
        WHEN SQLSTATE 'P0001' THEN
            IF SQLERRM = 'ОШИБКА ТЕСТА: триггер пропустил UPDATE неактивного сотрудника' THEN
                RAISE;
            END IF;
            RAISE NOTICE 'Ожидаемое отклонение UPDATE: %', SQLERRM;
    END;

    DELETE FROM work_assignments WHERE assignment_id = v_assignment_id;


    RAISE NOTICE 'ТЕСТ 2. BEFORE INSERT/UPDATE: проверка моточасов обслуживания';

    -- Корректная операция: текущее показание не превышает счетчик техники.
    INSERT INTO maintenance_records (
        equipment_id, maintenance_type_id, employee_id,
        performed_at, cost, engine_hours, notes
    )
    SELECT
        1, 1, 1,
        CURRENT_TIMESTAMP,
        1000.00,
        e.engine_hours,
        'Тестовая запись триггера'
    FROM equipment e
    WHERE e.equipment_id = 1
    RETURNING maintenance_id INTO v_maintenance_id;

    RAISE NOTICE 'Корректная запись обслуживания добавлена. maintenance_id = %', v_maintenance_id;

    -- Некорректная операция: моточасы больше текущего значения техники.
    BEGIN
        INSERT INTO maintenance_records (
            equipment_id, maintenance_type_id, employee_id,
            performed_at, cost, engine_hours, notes
        )
        SELECT
            1, 1, 1,
            CURRENT_TIMESTAMP + INTERVAL '1 second',
            1000.00,
            e.engine_hours + 100,
            'Некорректные моточасы'
        FROM equipment e
        WHERE e.equipment_id = 1;

        RAISE EXCEPTION 'ОШИБКА ТЕСТА: триггер пропустил завышенные моточасы';
    EXCEPTION
        WHEN SQLSTATE 'P0001' THEN
            IF SQLERRM = 'ОШИБКА ТЕСТА: триггер пропустил завышенные моточасы' THEN
                RAISE;
            END IF;
            RAISE NOTICE 'Ожидаемое отклонение: %', SQLERRM;
    END;

    -- Проверка UPDATE: нельзя уменьшить моточасы уже зарегистрированной записи.
    BEGIN
        UPDATE maintenance_records
        SET engine_hours = 100
        WHERE maintenance_id = v_maintenance_id;

        RAISE EXCEPTION 'ОШИБКА ТЕСТА: триггер пропустил уменьшение моточасов';
    EXCEPTION
        WHEN SQLSTATE 'P0001' THEN
            IF SQLERRM = 'ОШИБКА ТЕСТА: триггер пропустил уменьшение моточасов' THEN
                RAISE;
            END IF;
            RAISE NOTICE 'Ожидаемое отклонение UPDATE: %', SQLERRM;
    END;


    RAISE NOTICE 'ТЕСТ 3. AFTER INSERT/UPDATE/DELETE: аудит изменений';

    -- Проверяем, что первоначальный INSERT уже попал в журнал.
    SELECT COUNT(*)
    INTO v_audit_count
    FROM audit_log
    WHERE table_name = 'maintenance_records'
      AND record_id = v_maintenance_id::TEXT
      AND operation = 'INSERT';

    IF v_audit_count <> 1 THEN
        RAISE EXCEPTION 'ОШИБКА ТЕСТА: INSERT не записан в audit_log';
    END IF;

    -- Далее считаем все события для этой записи.
    SELECT COUNT(*)
    INTO v_audit_count
    FROM audit_log
    WHERE table_name = 'maintenance_records'
      AND record_id = v_maintenance_id::TEXT;

    -- Корректная операция UPDATE должна создать запись аудита.
    UPDATE maintenance_records
    SET cost = cost + 100
    WHERE maintenance_id = v_maintenance_id;

    SELECT COUNT(*)
    INTO v_audit_after
    FROM audit_log
    WHERE table_name = 'maintenance_records'
      AND record_id = v_maintenance_id::TEXT;

    IF v_audit_after <> v_audit_count + 1 THEN
        RAISE EXCEPTION 'ОШИБКА ТЕСТА: UPDATE не записан в audit_log';
    END IF;

    -- Корректная операция DELETE также должна попасть в аудит.
    DELETE FROM maintenance_records
    WHERE maintenance_id = v_maintenance_id;

    SELECT COUNT(*)
    INTO v_audit_after
    FROM audit_log
    WHERE table_name = 'maintenance_records'
      AND record_id = v_maintenance_id::TEXT;

    IF v_audit_after <> v_audit_count + 2 THEN
        RAISE EXCEPTION 'ОШИБКА ТЕСТА: DELETE не записан в audit_log';
    END IF;

    RAISE NOTICE 'UPDATE и DELETE успешно отражены в audit_log';

    -- Некорректная операция: BEFORE-триггер отклоняет вставку.
    -- AFTER-аудит не должен записать отклонённую операцию.
    SELECT COUNT(*)
    INTO v_audit_count
    FROM audit_log
    WHERE table_name = 'maintenance_records'
      AND operation = 'INSERT';

    BEGIN
        INSERT INTO maintenance_records (
            equipment_id, maintenance_type_id, employee_id,
            performed_at, cost, engine_hours, notes
        )
        SELECT
            1, 1, 1,
            CURRENT_TIMESTAMP + INTERVAL '2 seconds',
            1000.00,
            e.engine_hours + 100,
            'Вставка должна быть отклонена'
        FROM equipment e
        WHERE e.equipment_id = 1;

        RAISE EXCEPTION 'ОШИБКА ТЕСТА: некорректная вставка не была отклонена';
    EXCEPTION
        WHEN SQLSTATE 'P0001' THEN
            IF SQLERRM = 'ОШИБКА ТЕСТА: некорректная вставка не была отклонена' THEN
                RAISE;
            END IF;
            RAISE NOTICE 'Ожидаемое отклонение INSERT: %', SQLERRM;
    END;

    SELECT COUNT(*)
    INTO v_audit_after
    FROM audit_log
    WHERE table_name = 'maintenance_records'
      AND operation = 'INSERT';

    IF v_audit_after <> v_audit_count THEN
        RAISE EXCEPTION 'ОШИБКА ТЕСТА: отклонённая вставка попала в audit_log';
    END IF;

    RAISE NOTICE 'Все тесты триггеров пройдены успешно';
END;
$$;

ROLLBACK;

-- Для просмотра журнала аудита после отдельных (не тестовых) операций:
-- SELECT audit_id, table_name, operation, record_id, changed_at, changed_by,
--        old_data, new_data
-- FROM audit_log
-- ORDER BY audit_id DESC;
