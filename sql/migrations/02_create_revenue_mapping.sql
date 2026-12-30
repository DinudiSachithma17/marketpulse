-- Create a schema for transformation configuration
CREATE SCHEMA IF NOT EXISTS config;

-- Create the financial revenue mapping table
CREATE TABLE IF NOT EXISTS config.revenue_mapping (
    ticker TEXT NOT NULL,
    metric TEXT NOT NULL,
    source_tag TEXT NOT NULL,
    priority INTEGER NOT NULL CHECK (priority > 0),
    unit TEXT NOT NULL,
    mapping_reason TEXT NOT NULL,

    PRIMARY KEY (ticker, metric, source_tag),
    UNIQUE (ticker, metric, priority)
);