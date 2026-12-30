-- Migration 01: Add stock ingestion metadata
-- Preserve existing stock records and their original dates.

ALTER TABLE raw.stock_prices_weekly
ADD COLUMN IF NOT EXISTS downloaded_at TIMESTAMPTZ;

SELECT *
FROM raw.stock_prices_weekly
WHERE ticker = 'AAPL'
ORDER BY date DESC
LIMIT 5;