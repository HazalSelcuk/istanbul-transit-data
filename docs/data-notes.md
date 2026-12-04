# Data Notes

This document records observations from the IBB Hourly Public Transport Data Set before building the pipeline.

## Coverage

- Available months: January 2020 – December 2024 (60 months)
- Missing months: none
- The dataset has not been updated since early 2025.
- Files are sorted by date and hour: the first rows of a month belong to the first day, hour 00.
- Rows per day in the partial file (`cut -d, -f1 | sort | uniq -c`): weekdays (June 3–7) have about 620,000–640,000 rows, Saturdays about 550,000 and Sunday (June 2) about 455,000. June 9 is incomplete (data ends at 15:00).

## Columns

Observations below are based on the portal preview of June 2024, which shows only the first 99 rows. They will be verified with SQL after loading the data.

- `transition_date`: all preview rows are 2024-06-01.
- `transition_hour`: all preview rows are 00.
- `transport_type_id` / `road_type`: 1 = highway, 2 = rail, 3 = sea. Matches the data dictionary.
- `line_name`: short line codes such as M1, T4.
- `line`: route description, e.g. Yenikapı – Avcılar.
- `town`: mostly filled, a few rows are empty.
- `station_poi_desc_cd`: some rows are empty. Not used in the pipeline.
- `product_kind`: values seen are TAM, INDIRIMLI1, INDIRIMLI2, UCRETSIZ (uppercase, without Turkish characters).

## Issues Found

- December 2024: the download file is named `hourly_transportation_202512.csv` (December 2025), but the page title says December 2024. The file was created on 4 January 2025, so the file name is most likely a typo. To be confirmed by checking `transition_date` values in the file.
- December 2024: the data preview shows 0 records.
- `line` and `line_name` are swapped compared to the data dictionary. The dictionary says `line` is the line code and `line_name` is the line name, but the data shows the opposite.
- `town`: 4 of 99 sample rows are empty (checked with SQL). According to the validation rules, these rows will be kept and the district will be set to UNKNOWN.
- June 2024: the portal preview and the API sample both have an `_id` column, but the data dictionary does not list it. It is most likely a row number added by the portal. Confirmed: the full file does not have an `_id` column. It starts with `transition_date` and has 13 columns.
- June 2024: 5000 rows were requested from the API, but only 99 rows were returned. The portal preview also shows 99 rows, so the API seems to hold only a small sample for this month. The API will be used only for testing; the full CSV file will be downloaded for real loading.
- June 2024 API sample: the header line ends with CRLF, but data lines end with LF. PostgreSQL COPY fails with "unquoted newline found in data". Fixed by removing `\r` characters before loading.
  - `road_type`: values are OTOYOL, RAYLI and DENİZ (with Turkish İ). The "DENZ" value seen in the API sample was caused by the API losing the İ character; the original file is correct.
- `product_kind`: 1 of 99 sample rows is NULL. This confirms the rule to keep such rows and set the card type to UNKNOWN.
- June 2024 full file: the server reports the file size as 1575 MB, which matches the 1.5 GiB shown on the portal.
- Full file download: the IBB server closes the connection after about 2 minutes (around 340-385 MB). It does not support resuming a download (`curl: (33) HTTP server doesn't seem to support byte ranges`), so a monthly file cannot be downloaded in one piece with the current connection. A partial file covering June 1–9, 2024 will be used for development. The last line of the partial file is likely incomplete.
- After several attempts, the server started returning `502 Bad Gateway` (nginx) instead of the file, which suggests the problem is on the server side.
- June 2024 partial file (`hourly_transportation_202406_partial.csv`): 4,955,362 lines, about 29% of the full file. It covers 2024-06-01 00:00 to 2024-06-09 15:00. The last line is cut in the middle and must be removed before loading.
- The full file has no CRLF problem (`\r` count is 0). The CRLF issue seen earlier comes only from the API sample.
- Checked with `src/count_lines.js`: the partial file has 4,955,363 lines (1 header + 4,955,361 data rows + 1 incomplete last line). `wc -l` reports 4,955,362 because the last line has no line break. All lines except the last one have exactly 13 columns, so no value contains a comma.
  - Full data (June 1–9): 40 distinct districts; 128,421 rows (~2.6%) have an empty `town`.
  - `product_kind` has 3 rare values not seen in the sample: KULLANILMAYAN_GRUBU (131 rows), DENETIM (107), GIRIS_CIKIS (27). To be decided in the staging layer whether they are real trips.
  - `load_raw.js` stores empty values as empty strings (''), not NULL. They will be converted to NULL in the staging layer.


## Loading Performance

- Row-by-row insert: 10,000 rows in 4.2 s (estimated ~35 min for the partial file).
- Batch insert (1,000 rows per query): 10,000 rows in 0.21 s, about 20x faster (estimated ~2 min).
- Full partial file loaded with batch insert: 4,955,361 rows in 1 min 8 s. The count matches the expected number of data rows.

  ## Quality Checks (staging, June 1–9)

  Checked with `sql/05_quality_checks.sql` on 4,955,361 rows:
  - All type conversions succeeded (dates, hours and counts are valid).
  - Hours outside 0–23: 0
  - Negative trip or passenger counts: 0
  - Rows with more passengers than trips: 0
  - Empty district (NULL): 128,421 (same as in raw)
  - Date range: 2024-06-01 to 2024-06-09

  ## Mart Layer (June 1–9)

Built with `sql/06_create_mart_tables.sql` and `sql/07_load_mart.sql`, checked with `sql/08_check_mart.sql`:
- Dimension tables: 9 dates, 874 lines, 9 product kinds (including `UNKNOWN`).
- Fact table: 483,344 rows, grouped by date, hour, line and product kind.
- The first load lost 82,652 passages. Rows with an empty `product_kind` (NULL) were dropped by the JOIN, because NULL never equals NULL in SQL.
- Fix: empty `product_kind` values are replaced with `'UNKNOWN'` using `COALESCE`, both when loading `dim_product` and in the fact table JOIN.
- After the fix, total passages match: 61,277,058 in both staging and the fact table.

## Downloading Full Months

Tried to download the full April 2020 file (338 MB) on 2026-11-20:
- The server closes the connection after about 2 minutes (`curl: (18) transfer closed`). At ~0.5–1.3 MB/s, a full month cannot be downloaded in one request.
- Resume is not supported (`curl -C -` fails with "HTTP server doesn't seem to support byte ranges").
- The CKAN Data API works: `datastore_search` with `resource_id` returns records as JSON and reports `total` = 3,641,307 rows for April 2020.
- The dataset page shows "about 4,732,000 records", but this is an estimate. The file size (338 MB at ~94 bytes per row) matches the API total of ~3.6 million rows.
- Plan: fetch each month from the API in pages using `limit` and `offset`.

Also on 2026-11-20 the Mac's disk was full (383 MB free), which stopped Docker Desktop. Freed ~23 GB. Full data for 2020–2024 will need disk planning (for example, deleting CSV files after loading).

## April 2020 (loaded from API)

Loaded with `src/fetch_api.js` on 2026-11-27:
- The API returns at most 32,000 rows per request, even when a larger `limit` is asked. The month was fetched in 114 pages, sorted by `_id`.
- 3,641,307 rows loaded, which matches the API `total` exactly.
- Running the script twice does not duplicate rows, because it deletes that month's rows before loading.
- After adding April 2020: staging has 8,596,668 rows (4,955,361 + 3,641,307), and staging and fact totals match (83,256,473 passages).
- New values in 2020: one more product kind (10 in total) and 138 more lines (1,012 in total).
- Weekday passages in April 2020 were about 1 million per day, compared to about 8 million in June 2024 (COVID-19 period).
- Passages are close to zero on 11–12, 18–19 and 23–26 April 2020. This pattern matches weekend and holiday restrictions, so it looks real, not missing data.
- The daily chart shows dates as labels, so the gap between April 2020 and June 2024 is not visible. A month selector is needed as more months are added.

## Monthly Loading and Disk Usage

Changed on 2026-11-27:
- Keeping raw and staging for all 60 months would need an estimated 150–200 GB (two copies of ~800 million rows). The laptop disk is 228 GB, so this does not fit.
- New approach: raw and staging are temporary. `load_month.sh` loads one month, adds it to the mart layer, checks totals, then deletes the month's raw and staging rows.
- `sql/10_load_month.sql` only changes the given month. Dimension tables get new values with `ON CONFLICT DO NOTHING`, using the unique keys added in `sql/09_add_unique_keys.sql`. The whole load runs in one transaction: if staging and fact totals do not match, it is rolled back.
- Every load is written to `load_log` (month, row count, total passages, status, time in UTC).
- After cleanup and `VACUUM FULL`, the database went from 2,159 MB to 75 MB for 39 days. At this rate, 60 months should take about 3–5 GB.
- Removed `04_load_staging.sql`, `07_load_mart.sql` and `08_check_mart.sql`. They rebuilt everything from staging, and would empty the mart layer now that staging is cleared after each month.
- Disk note: Xcode simulator files took ~16 GB under `/Library/Developer/CoreSimulator`. Removed the old iOS 18.5 runtime with `xcrun simctl runtime delete`.

## May–June 2020

- May 2020: 4,003,328 rows. Weekday passages slowly rose from about 1.2 million to about 2 million per day. Weekends stayed close to zero, and 23–26 May (Ramadan Feast) was also very low. Both match the COVID-19 restrictions of that time (to be checked against news sources).
- June 2020: 7,879,405 rows, about twice as many as April. Normalization steps started on 1 June 2020.
- `load_range.sh` loads a range of months and skips months that already have a SUCCESS row in `load_log`, so it can be stopped and restarted.
- Note: 2024-06 in `load_log` came from the partial CSV (June 1–9 only). To load the full month, run `./load_month.sh 2024-06` directly.


## Known Issue: Incomplete API Data and Final Scope

Found on 2026-12-03/04, after loading all 60 months with `load_range.sh`:
- The IBB Data API has three kinds of months: full months, 99-row samples (only the first rows of the first day), and partial months (only some days have real data).
- Full months: February 2020 – August 2020, December 2020 – June 2021, and August 2023.
- 99-row samples: 35 months (January 2020 and most months from July 2021 to July 2024).
- Partial months: 2024-08 (6 of 31 days) and 2024-09 (8 of 30 days).
- No rows: 2023-05, 2024-10, 2024-11, 2024-12.
- Failed while fetching (API connection errors): 2020-09, 2020-10, 2020-11. These are being loaded again.
- The first check only compared staging and fact totals, so samples and partial months were marked SUCCESS. Two checks were added to `sql/10_load_month.sql`: a month needs at least 1,000,000 rows and at least 15 busy days (days with more than 100,000 passages). Samples and partial months were removed from the mart layer with `sql/12_remove_sample_months.sql` and `sql/13_remove_partial_months.sql`, and marked INVALID in `load_log`.
- The full CSV files cannot be used instead: they are large (January 2022 is 1.2 GB), the server stops downloads after about 2 minutes, and it supports neither compression nor resume.
- Final scope: February 2020 – June 2021 (the COVID-19 period), plus August 2023 and June 1–9, 2024 for comparison.
