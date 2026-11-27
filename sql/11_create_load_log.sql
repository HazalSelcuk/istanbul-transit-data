CREATE TABLE IF NOT EXISTS load_log (
    load_id SERIAL PRIMARY KEY,
    month TEXT,
    row_count INTEGER,
    total_passages BIGINT,
    status TEXT,
    loaded_at TIMESTAMP DEFAULT NOW()
);