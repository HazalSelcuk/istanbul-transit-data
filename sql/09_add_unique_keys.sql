-- A date can appear only once in dim_date
ALTER TABLE dim_date ADD CONSTRAINT dim_date_full_date_key UNIQUE (full_date);

-- A line (name + road type) can appear only once in dim_line
ALTER TABLE dim_line ADD CONSTRAINT dim_line_name_road_key UNIQUE (line_name, road_type);

-- A product kind can appear only once in dim_product
ALTER TABLE dim_product ADD CONSTRAINT dim_product_kind_key UNIQUE (product_kind);