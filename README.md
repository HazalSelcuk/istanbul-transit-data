# Istanbul Transit Data Platform

This project is a data pipeline that processes hourly public transport data published monthly by the Istanbul Metropolitan Municipality. It loads the data into a PostgreSQL database, cleans and validates it, and models it as a star schema for analysis. The results are served through a REST API and displayed as charts on a web dashboard.

## Architecture

```
IBB CSV → raw → staging → mart (star schema) → Express API → Vue dashboard
```

- **raw:** An exact copy of the CSV file, all columns stored as text.
- **staging:** Data types corrected and empty values converted to NULL. Quality checks run on this layer.
- **mart:** A star schema with one fact table (`fact_hourly_ridership`) and three dimension tables (`dim_date`, `dim_line`, `dim_product`).

Raw and staging are temporary. Each month is loaded, checked and added to the mart layer, then its raw and staging rows are deleted. Only the mart layer is kept, which keeps the database small (about 75 MB for 39 days).

## Tech Stack

- Node.js: Reads CSV files and loads them into the database.
- PostgreSQL: The database where data is stored.
- SQL: Cleaning, modeling, and querying data.
- Express.js: The REST API that serves data to the dashboard.
- Vue.js + Chart.js: The web dashboard where the charts are displayed.
- Docker: Runs PostgreSQL in a container.

## Project Structure

```
sql/         SQL scripts, numbered in the order they run
src/         Node.js scripts (data loader and API server)
dashboard/   Vue.js dashboard
docs/        Notes on the data and issues found
```

## Quick Start (Docker Compose)

If the database is already loaded, the whole system starts with one command:

```bash
docker compose up -d
```

- Dashboard: http://localhost:8080
- API: http://localhost:3000

To stop it:

```bash
docker compose down
```

The database data is stored in the external `transit-pgdata` volume, so it is kept when the containers are removed.

## How to Run

1. Create a `.env` file in the project root:
   ```
   POSTGRES_USER=<user>
   POSTGRES_PASSWORD=<password>
   POSTGRES_DB=transit
   POSTGRES_PORT=5433
   ```
2. Install dependencies:
   ```bash
   npm install
   ```
3. Create the database volume and start the database:
   ```bash
   docker volume create transit-pgdata
   docker compose up -d db
   ```
4. Create the tables (only once):
   ```bash
   docker exec -i transit-postgres psql -U <user> -d transit < sql/01_create_raw_table.sql
   docker exec -i transit-postgres psql -U <user> -d transit < sql/03_create_staging_table.sql
   docker exec -i transit-postgres psql -U <user> -d transit < sql/06_create_mart_tables.sql
   docker exec -i transit-postgres psql -U <user> -d transit < sql/09_add_unique_keys.sql
   docker exec -i transit-postgres psql -U <user> -d transit < sql/11_create_load_log.sql
   ```
5. Load a month (example: April 2020):
   ```bash
   ./load_month.sh 2020-04
   ```
   This fetches the month from the IBB Data API, loads it into raw and staging, adds it to the mart layer, checks that the totals match, writes the result to `load_log`, and deletes the month's raw and staging rows. If the totals do not match, nothing is changed and the failure is logged.
6. Start the API and the dashboard:
   ```bash
   docker compose up -d
   ```
   - Dashboard: http://localhost:8080
   - API: http://localhost:3000

The list of monthly resource IDs is stored in `config/resources.json`. To refresh it from the IBB portal, run `node src/build_resources.js`.
## API Endpoints

| Endpoint | Description |
|---|---|
| `GET /api/months` | Months loaded into the mart layer |
| `GET /api/daily?month=2020-05` | Total passages per day (month is optional) |
| `GET /api/hourly?date=2020-05-04&line=MARMARAY` | Passages per hour for a given date and line |
| `GET /api/lines` | Top 20 lines by total passages |
| `GET /api/monthly` | Average daily passages for each month |

## Findings

- **COVID-19 impact:** Average daily passages dropped from about 6.6 million in February 2020 to about 0.73 million in April 2020, a fall of about 89%.
- **Weekend lockdowns:** In April and May 2020, passages on weekends and public holidays were close to zero, matching the curfews of that period.
- **Slow recovery:** Ridership rose to about 3.7 million per day by August 2020, dipped again in winter 2020–21 and May 2021, and reached about 4.1 million in June 2021.
- **Back to normal:** August 2023 (6.1 million) and June 2024 (6.8 million) are back at or above the pre-pandemic level.
- **Data quality:** For most months after mid-2021, the IBB Data API has only a 99-row sample. The pipeline now detects such months and keeps them out of the mart layer (see `docs/data-notes.md`).

## Data Source

- Provider: Istanbul Metropolitan Municipality (IBB) Open Data Portal
- Dataset: Hourly Public Transport Data Set
- Format: Monthly CSV files
- License: Istanbul Metropolitan Municipality Open Data License
- Link: [data.ibb.gov.tr](https://data.ibb.gov.tr)
- Coverage: January 2020 – December 2024

## Status

The pipeline (API → raw → staging → mart → API → dashboard) runs with Docker Compose. Data coverage is February 2020 – June 2021 (the COVID-19 period), plus August 2023 and June 1–9, 2024 for comparison. Other months are missing or incomplete in the IBB Data API (see `docs/data-notes.md`).