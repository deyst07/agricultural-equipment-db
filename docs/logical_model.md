equipment_types(
    equipment_type_id PK,
    name UNIQUE,
    description
)

manufacturers(
    manufacturer_id PK,
    name UNIQUE,
    country
)

equipment_models(
    model_id PK,
    manufacturer_id FK,
    equipment_type_id FK,
    model_name,
    description,
    UNIQUE(manufacturer_id, model_name)
)

equipment_statuses(
    status_id PK,
    name UNIQUE
)

equipment(
    equipment_id PK,
    inventory_number UNIQUE,
    model_id FK,
    status_id FK,
    year_of_manufacture,
    acquisition_date,
    engine_hours
)

employees(
    employee_id PK,
    last_name,
    first_name,
    middle_name,
    phone UNIQUE,
    hire_date,
    is_active
)

fields(
    field_id PK,
    name UNIQUE,
    area_hectares,
    location
)

work_types(
    work_type_id PK,
    name UNIQUE,
    description
)

assignment_statuses(
    status_id PK,
    name UNIQUE
)

work_assignments(
    assignment_id PK,
    field_id FK,
    work_type_id FK,
    employee_id FK,
    status_id FK,
    planned_start,
    planned_end,
    actual_start,
    actual_end
)

assignment_equipment(
    assignment_id PK, FK,
    equipment_id PK, FK
)

maintenance_types(
    maintenance_type_id PK,
    name UNIQUE,
    description
)

maintenance_records(
    maintenance_id PK,
    equipment_id FK,
    maintenance_type_id FK,
    employee_id FK,
    performed_at,
    cost,
    engine_hours,
    notes
)

fuel_types(
    fuel_type_id PK,
    name UNIQUE
)

fuel_records(
    fuel_record_id PK,
    equipment_id FK,
    fuel_type_id FK,
    employee_id FK,
    fueled_at,
    volume_liters,
    price_per_liter
)
