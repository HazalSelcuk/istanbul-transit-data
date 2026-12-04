-- Removes months where the API has only some days (2024-08: 6 of 31, 2024-09: 8 of 30).
\set ON_ERROR_STOP on

BEGIN;

CREATE TEMP TABLE partial_months (month TEXT);
INSERT INTO partial_months VALUES ('2024-08'), ('2024-09');

DELETE FROM fact_hourly_ridership
WHERE date_id IN (
    SELECT date_id FROM dim_date
    WHERE TO_CHAR(full_date, 'YYYY-MM') IN (SELECT month FROM partial_months)
);

DELETE FROM dim_date
WHERE TO_CHAR(full_date, 'YYYY-MM') IN (SELECT month FROM partial_months);

UPDATE load_log SET status = 'INVALID'
WHERE status = 'SUCCESS' AND month IN (SELECT month FROM partial_months);

COMMIT;