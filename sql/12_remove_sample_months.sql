-- Removes months that were loaded from a 99-row API sample instead of full data.
-- These months were marked SUCCESS before the row count check was added.
\set ON_ERROR_STOP on

BEGIN;

-- Months to remove: marked SUCCESS but with fewer than 1,000,000 rows
CREATE TEMP TABLE sample_months AS
SELECT DISTINCT month FROM load_log
WHERE status = 'SUCCESS' AND row_count < 1000000;

SELECT COUNT(*) AS months_to_remove FROM sample_months;

-- 1. Delete their rows from the fact table
DELETE FROM fact_hourly_ridership
WHERE date_id IN (
    SELECT date_id FROM dim_date
    WHERE TO_CHAR(full_date, 'YYYY-MM') IN (SELECT month FROM sample_months)
);

-- 2. Delete their dates from dim_date
DELETE FROM dim_date
WHERE TO_CHAR(full_date, 'YYYY-MM') IN (SELECT month FROM sample_months);

-- 3. Mark them as INVALID in load_log, so load_range.sh will not skip them
UPDATE load_log SET status = 'INVALID'
WHERE status = 'SUCCESS' AND month IN (SELECT month FROM sample_months);

COMMIT;