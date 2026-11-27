require("dotenv").config();
const { Client } = require("pg");

const resources = require("../config/resources.json");

const MONTH = process.argv[2];
const RESOURCE_ID = resources[MONTH];

if (!RESOURCE_ID) {
  console.log("Usage: node src/fetch_api.js YYYY-MM (example: 2020-05)");
  process.exit(1);
}
const API_URL = "https://data.ibb.gov.tr/api/3/action/datastore_search";
const PAGE_SIZE = 32000;
const BATCH_SIZE = 1000;
const MAX_PAGES = Infinity;

const client = new Client({
  host: "localhost",
  port: process.env.POSTGRES_PORT,
  user: process.env.POSTGRES_USER,
  password: process.env.POSTGRES_PASSWORD,
  database: process.env.POSTGRES_DB,
});

const columns = [
  "transition_date", "transition_hour", "transport_type_id", "road_type", "line",
  "transfer_type", "number_of_passage", "number_of_passenger", "product_kind",
  "transaction_type_desc", "town", "line_name", "station_poi_desc_cd",
];

function toRow(record) {
  return columns.map((column) => {
    const value = record[column];
    if (value === null || value === undefined) return "";
    return String(value);
  });
}

async function insertBatch(rows) {
  const values = [];
  const rowPlaceholders = [];
  for (let i = 0; i < rows.length; i++) {
    const params = [];
    for (let j = 0; j < columns.length; j++) {
      params.push("$" + (i * columns.length + j + 1));
    }
    rowPlaceholders.push("(" + params.join(", ") + ")");
    values.push(...rows[i]);
  }
  const sql =
    "INSERT INTO raw_hourly_transport (" + columns.join(", ") + ") VALUES " +
    rowPlaceholders.join(", ");
  await client.query(sql, values);
}

async function fetchPage(offset) {
  const url =
    API_URL + "?resource_id=" + RESOURCE_ID +
    "&limit=" + PAGE_SIZE + "&offset=" + offset + "&sort=_id";
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      const response = await fetch(url);
      if (!response.ok) throw new Error("HTTP " + response.status);
      const json = await response.json();
      return json.result;
    } catch (error) {
      console.log("Attempt", attempt, "failed:", error.message);
      if (attempt === 3) throw error;
    }
  }
}

async function main() {
  console.time("fetch");
  await client.connect();
  await client.query(
    "DELETE FROM raw_hourly_transport WHERE transition_date LIKE $1",
    [MONTH + "%"]
  );

  let offset = 0;
  let total = Infinity;
  let inserted = 0;
  let pages = 0;

  while (offset < total && pages < MAX_PAGES) {
    const result = await fetchPage(offset);
    total = result.total;
    const rows = result.records.map(toRow);
    for (let i = 0; i < rows.length; i += BATCH_SIZE) {
      await insertBatch(rows.slice(i, i + BATCH_SIZE));
    }
    inserted += rows.length;
    offset += PAGE_SIZE;
    pages++;
    console.log("Inserted", inserted, "of", total);
  }

  console.timeEnd("fetch");
  await client.end();
}

main();