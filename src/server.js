require("dotenv").config();
const express = require("express");
const { Pool } = require("pg");
const cors = require("cors");

const app = express();
app.use(cors());
const PORT = 3000;

const pool = new Pool({
    host: process.env.POSTGRES_HOST || "localhost",
  port: process.env.POSTGRES_PORT,
  user: process.env.POSTGRES_USER,
  password: process.env.POSTGRES_PASSWORD,
  database: process.env.POSTGRES_DB,
});

app.get("/", (req, res) => {
  res.send("Istanbul Transit API is running");
});

app.get("/api/daily", async (req, res) => {
  const month = req.query.month || null;
  const result = await pool.query(
    `
    SELECT d.full_date::TEXT AS full_date, d.day_name, SUM(f.number_of_passage)::INTEGER AS total_passages
    FROM fact_hourly_ridership f
    JOIN dim_date d ON d.date_id = f.date_id
    WHERE ($1::TEXT IS NULL OR TO_CHAR(d.full_date, 'YYYY-MM') = $1)
    GROUP BY d.full_date, d.day_name
    ORDER BY d.full_date;
    `,
    [month]
  );
  res.json(result.rows);
});

app.get("/api/months", async (req, res) => {
  const result = await pool.query(`
    SELECT DISTINCT TO_CHAR(full_date, 'YYYY-MM') AS month
    FROM dim_date
    ORDER BY month;
  `);
  res.json(result.rows.map((row) => row.month));
});
app.get("/api/monthly", async (req, res) => {
  const result = await pool.query(`
    SELECT month, ROUND(AVG(daily))::INTEGER AS avg_daily_passages
    FROM (
      SELECT TO_CHAR(d.full_date, 'YYYY-MM') AS month, d.full_date, SUM(f.number_of_passage) AS daily
      FROM fact_hourly_ridership f
      JOIN dim_date d ON d.date_id = f.date_id
      GROUP BY d.full_date
    ) t
    GROUP BY month
    ORDER BY month;
  `);
  res.json(result.rows);
});

app.get("/api/hourly", async (req, res) => {
  const date = req.query.date;
  const line = req.query.line;

  const result = await pool.query(
    `
    SELECT f.transition_hour, SUM(f.number_of_passage)::INTEGER AS total_passages
    FROM fact_hourly_ridership f
    JOIN dim_date d ON d.date_id = f.date_id
    JOIN dim_line l ON l.line_id = f.line_id
    WHERE d.full_date = $1 AND l.line_name = $2
    GROUP BY f.transition_hour
    ORDER BY f.transition_hour;
    `,
    [date, line]
  );
  res.json(result.rows);
});

app.get("/api/lines", async (req, res) => {
  const result = await pool.query(`
    SELECT l.line_name, SUM(f.number_of_passage)::INTEGER AS total_passages
    FROM fact_hourly_ridership f
    JOIN dim_line l ON l.line_id = f.line_id
    GROUP BY l.line_name
    ORDER BY total_passages DESC
    LIMIT 20;
  `);
  res.json(result.rows);
});

app.listen(PORT, () => {
  console.log("Server running on http://localhost:" + PORT);
});