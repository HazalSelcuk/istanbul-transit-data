#!/bin/bash
# Loads one month end to end: API -> raw -> staging -> mart layer.
# Usage: ./load_month.sh 2020-05
set -e

MONTH=$1
source .env

node src/fetch_api.js "$MONTH"
docker exec -i transit-postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v month="$MONTH" < sql/10_load_month.sql
docker exec transit-postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "VACUUM FULL raw_hourly_transport;" -c "VACUUM FULL staging_hourly_transport;"