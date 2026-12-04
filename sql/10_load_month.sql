-- Loads one month from raw into staging and the mart layer.
-- Usage: psql -v month=2020-04 < sql/10_load_month.sql
\set ON_ERROR_STOP on

BEGIN;

-- 1. Staging: replace this month's rows with clean rows from raw
DELETE FROM staging_hourly_transport
WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month';

INSERT INTO staging_hourly_transport
SELECT
    transition_date::DATE,
    transition_hour::SMALLINT,
    transport_type_id::SMALLINT,
    road_type,
    line,
    transfer_type,
    number_of_passage::INTEGER,
    number_of_passenger::INTEGER,
    NULLIF(product_kind, ''),
    transaction_type_desc,
    NULLIF(town, ''),
    line_name
FROM raw_hourly_transport
WHERE transition_date LIKE (:'month' || '%');

-- 2. Dimensions: add only new values
INSERT INTO dim_date (full_date, day_name, is_weekend)
SELECT DISTINCT
    transition_date,
    TO_CHAR(transition_date, 'FMDay'),
    EXTRACT(ISODOW FROM transition_date) IN (6, 7)
FROM staging_hourly_transport
WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month'
ON CONFLICT (full_date) DO NOTHING;

INSERT INTO dim_line (line_name, road_type)
SELECT DISTINCT line_name, road_type
FROM staging_hourly_transport
WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month'
ON CONFLICT (line_name, road_type) DO NOTHING;

INSERT INTO dim_product (product_kind)
SELECT DISTINCT COALESCE(product_kind, 'UNKNOWN')
FROM staging_hourly_transport
WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month'
ON CONFLICT (product_kind) DO NOTHING;

-- 3. Fact: replace this month's rows
DELETE FROM fact_hourly_ridership
WHERE date_id IN (
    SELECT date_id FROM dim_date WHERE TO_CHAR(full_date, 'YYYY-MM') = :'month'
);

INSERT INTO fact_hourly_ridership
    (date_id, transition_hour, line_id, product_id, number_of_passage, number_of_passenger)
SELECT
    d.date_id,
    s.transition_hour,
    l.line_id,
    p.product_id,
    SUM(s.number_of_passage),
    SUM(s.number_of_passenger)
FROM staging_hourly_transport s
JOIN dim_date d ON d.full_date = s.transition_date
JOIN dim_line l ON l.line_name = s.line_name AND l.road_type = s.road_type
JOIN dim_product p ON p.product_kind = COALESCE(s.product_kind, 'UNKNOWN')
WHERE TO_CHAR(s.transition_date, 'YYYY-MM') = :'month'
GROUP BY d.date_id, s.transition_hour, l.line_id, p.product_id;

-- 4. Check: count rows and compare staging and fact totals for this month
SELECT
    (SELECT COUNT(*) FROM staging_hourly_transport
     WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month') AS row_count,
    (SELECT COALESCE(SUM(number_of_passage), 0) FROM staging_hourly_transport
     WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month') AS staging_total,
    (SELECT COALESCE(SUM(f.number_of_passage), 0) FROM fact_hourly_ridership f
     JOIN dim_date d ON d.date_id = f.date_id
     WHERE TO_CHAR(d.full_date, 'YYYY-MM') = :'month') AS fact_total,
    (SELECT COUNT(*) FROM (
        SELECT transition_date FROM staging_hourly_transport
        WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month'
        GROUP BY transition_date
        HAVING SUM(number_of_passage) > 100000
     ) busy) AS busy_days
\gset

\echo 'Rows:' :row_count ' Busy days:' :busy_days ' Staging total:' :staging_total ' Fact total:' :fact_total

SELECT (:row_count >= 1000000 AND :busy_days >= 15 AND :staging_total = :fact_total) AS ok
\gset

-- 5. If the check passed: clean up raw and staging, log success, save.
--    If not: undo everything and log the failure.
\if :ok
    DELETE FROM raw_hourly_transport
    WHERE transition_date LIKE (:'month' || '%');

    DELETE FROM staging_hourly_transport
    WHERE TO_CHAR(transition_date, 'YYYY-MM') = :'month';

    INSERT INTO load_log (month, row_count, total_passages, status)
    VALUES (:'month', :row_count, :fact_total, 'SUCCESS');

    COMMIT;
    \echo 'SUCCESS: month' :month 'loaded into the mart layer.'
\else
    ROLLBACK;

    INSERT INTO load_log (month, row_count, total_passages, status)
    VALUES (:'month', :row_count, :staging_total, 'FAILED');

      \echo 'FAILED: totals do not match, fewer than 1,000,000 rows, or fewer than 15 busy days. Nothing was changed.'
\endif