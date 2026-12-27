-- Check 01: Reconcile stock record counts
-- between the ingestion manifest and PostgreSQL.

SELECT
    ticker,
    COUNT(*) AS loaded_records,
    MIN(date) AS earliest_date,
    MAX(date) AS latest_date
FROM raw.stock_prices_weekly
GROUP BY ticker
ORDER BY ticker;

-- Check 02: Investigate the weekly business key

SELECT
    ticker,
    date AS observation_date,
    DATE_TRUNC('week', date)::date AS week_start
FROM raw.stock_prices_weekly
WHERE ticker = 'JPM'
ORDER BY date DESC
LIMIT 10;

-- Check 02: Validate weekly record uniqueness
-- Purpose: Identify multiple records for the same company
-- within the same trading week.

SELECT
    ticker,
    DATE_TRUNC('week', date)::date AS week_start,
    COUNT(*) AS record_count
FROM raw.stock_prices_weekly
GROUP BY
    ticker,
    DATE_TRUNC('week', date)::date
HAVING COUNT(*) > 1
ORDER BY record_count DESC;

-- Result: Zero rows returned.
-- Finding: No duplicate company-week records were found.
-- Decision: Use ticker and week_start as the intended
-- unique identifier for weekly stock observations.

SELECT
    date AS observation_date,
    TO_CHAR(date, 'Day') AS day_name,
    DATE_TRUNC('week', date)::date AS week_start,
    COUNT(DISTINCT ticker) AS company_count
FROM raw.stock_prices_weekly
WHERE date >= '2026-12-07'
GROUP BY date
ORDER BY date DESC;

-- Result:
-- 2026-12-11: 50 companies (Friday)
-- 2026-12-14: 25 companies (Monday)
-- 2026-12-15: 7 companies (Tuesday)

-- Finding:
-- The week starting 2026-12-07 contains observations
-- for all 50 companies.
-- The week starting 2026-12-14 contains observations
-- for only 32 companies, with different observation dates.

-- Potential issue:
-- Incomplete weekly observations may lead to
-- misleading financial and market comparisons.

-- Decision:
-- Preserve all original records in the raw layer.
-- Identify potentially incomplete trading weeks
-- before including them in weekly performance analysis.

-- Final exclusion rules are pending further validation.

-- Check 04: Validate historical weekly company coverage

SELECT
    DATE_TRUNC('week', date)::date AS week_start,
    COUNT(*) AS total_records,
    COUNT(DISTINCT ticker) AS company_count,
    MIN(date) AS earliest_observation,
    MAX(date) AS latest_observation
FROM raw.stock_prices_weekly
GROUP BY DATE_TRUNC('week', date)::date
HAVING COUNT(DISTINCT ticker) < 50
ORDER BY week_start DESC;

-- Finding:
-- DATE_TRUNC('week', date) correctly identifies
-- the beginning of each observation's calendar week.
--
-- Decision:
-- Use ticker and week_start as the composite
-- business key for incremental stock loading.
--
-- Preserve the original observation date.

-- Check 03: Verify ingestion metadata completeness

SELECT
    COUNT(*) AS total_records,
    COUNT(downloaded_at) AS records_with_metadata,
    COUNT(*) - COUNT(downloaded_at) AS missing_metadata
FROM raw.stock_prices_weekly;

-- Finding:
-- All 64,893 stock records contain ingestion timestamps.
-- Missing metadata count: 0.
-- Ingestion metadata backfill completed successfully.

-- Check 04: Verify download timestamps across timezones

SELECT DISTINCT
    ticker,
    downloaded_at AT TIME ZONE 'UTC' AS downloaded_utc,
    downloaded_at AT TIME ZONE 'Asia/Colombo' AS downloaded_sri_lanka,
    downloaded_at AT TIME ZONE 'America/New_York' AS downloaded_new_york
FROM raw.stock_prices_weekly
WHERE ticker IN ('AAPL', 'JPM', 'NEE', 'ECL')
ORDER BY ticker;

-- Finding:
-- Sample ingestion timestamps were correctly converted
-- from Sri Lanka time to UTC and New York local time.
--
-- Download timestamps support the identification
-- of partial weekly stock observations.
--
-- Decision:
-- Store ingestion timestamps using TIMESTAMPTZ.
-- Convert to America/New_York when evaluating
-- trading period completeness.
--
-- Limitation:
-- Trading week completeness also depends on the
-- exchange calendar and API data availability.