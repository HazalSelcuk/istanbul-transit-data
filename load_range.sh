#!/bin/bash
# Loads all months between two months, skipping months that are already loaded.
# Usage: ./load_range.sh 2020-01 2020-12
set -e

START=$1
END=$2
source .env

MONTHS=$(node -e "
  const resources = require('./config/resources.json');
  Object.keys(resources).sort()
    .filter((month) => month >= '$START' && month <= '$END')
    .forEach((month) => console.log(month));
")

for MONTH in $MONTHS; do
  DONE=$(docker exec transit-postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tA \
    -c "SELECT COUNT(*) FROM load_log WHERE month = '$MONTH' AND status = 'SUCCESS';")

  if [ "$DONE" -gt 0 ]; then
    echo "Skipping $MONTH (already loaded)"
    continue
  fi

  echo "=== Loading $MONTH ==="
  if ! ./load_month.sh "$MONTH"; then
    echo "ERROR: $MONTH failed, moving on to the next month"
  fi
done

echo "Done."