-- Check 01: Inspect stock price table structure

SELECT
    ordinal_position,
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns
WHERE table_schema = 'raw'
    AND table_name = 'stock_prices_weekly'
ORDER BY ordinal_position;

-- Check 02: Missing value profiling

SELECT
    COUNT(*) AS total_records,
    COUNT(*) - COUNT(ticker) AS missing_ticker,
    COUNT(*) - COUNT(date) AS missing_date,
    COUNT(*) - COUNT(open) AS missing_open,
    COUNT(*) - COUNT(high) AS missing_high,
    COUNT(*) - COUNT(low) AS missing_low,
    COUNT(*) - COUNT(close) AS missing_close,
    COUNT(*) - COUNT(adjusted_close) AS missing_adjusted_close,
    COUNT(*) - COUNT(volume) AS missing_volume,
    COUNT(*) - COUNT(dividend_amount) AS missing_dividend
FROM raw.stock_prices_weekly;

-- Validation findings:
-- Total stock observations: 64,893.
-- No NULL values identified across all nine columns.

-- Conclusion:
-- All existing records satisfy NULL completeness checks.

-- Decision:
-- No missing-value imputation is required at this stage.
-- Further validity and consistency checks are required.

-- Check 03: Validate stock observation uniqueness


SELECT
    ticker,
    date,
    COUNT(*) AS occurrence_count
FROM raw.stock_prices_weekly
GROUP BY ticker, date
HAVING COUNT(*) > 1
ORDER BY occurrence_count DESC;

-- Validation findings:
-- No duplicate ticker-date combinations identified.

-- Conclusion:
-- The composite business key (ticker, date) is unique.

-- Decision:
-- No deduplication is required at this stage.
-- Weekly-level uniqueness will be validated separately.

-- Check 04: Identify non-positive stock prices

SELECT
    ticker,
    date,
    open,
    high,
    low,
    close,
    adjusted_close
FROM raw.stock_prices_weekly
WHERE open <= 0
    OR high <= 0
    OR low <= 0
    OR close <= 0
    OR adjusted_close <= 0
ORDER BY ticker, date;

-- Validation findings:
-- No zero or negative stock prices identified
-- across open, high, low, close and adjusted_close.

-- Conclusion:
-- All stock observations satisfy positive price rules.

-- Decision:
-- No correction is required for non-positive prices.

-- Check 05: Validate OHLC price consistency

SELECT
    ticker,
    date,
    open,
    high,
    low,
    close
FROM raw.stock_prices_weekly
WHERE high < low
    OR open > high
    OR open < low
    OR close > high
    OR close < low
ORDER BY ticker, date;

-- Validation findings:
-- No OHLC consistency violations identified.
-- All opening and closing prices fall within
-- their respective high-low price ranges.

-- Conclusion:
-- All observations satisfy OHLC consistency rules.

-- Decision:
-- No OHLC corrections are required.

-- Check 06: Validate volume and dividend values

SELECT
    ticker,
    date,
    volume,
    dividend_amount
FROM raw.stock_prices_weekly
WHERE volume < 0
    OR volume <> TRUNC(volume)
    OR dividend_amount < 0
ORDER BY ticker, date;

-- Validation findings:
-- No negative or fractional trading volumes identified.
-- No negative dividend amounts identified.

-- Conclusion:
-- All observations satisfy volume and dividend
-- validity rules.

-- Decision:
-- No corrections are required for these violations.

-- Check 07: Identify unexpected stock observation dates

SELECT
    ticker,
    date,
    TO_CHAR(date, 'Day') AS day_name,
    EXTRACT(ISODOW FROM date) AS day_number
FROM raw.stock_prices_weekly
WHERE date > CURRENT_DATE
    OR EXTRACT(ISODOW FROM date) IN (6, 7)
ORDER BY ticker, date;

-- Validation findings:
-- No future stock observation dates identified.
-- No Saturday or Sunday observations identified.

-- Conclusion:
-- All observations satisfy initial date validity rules.

-- Decision:
-- Retain all dates.
-- Investigate weekly coverage and completeness separately.

-- Check 08: Validate weekly-level uniqueness

SELECT
    ticker,
    DATE_TRUNC('week', date)::date AS week_start,
    COUNT(*) AS observation_count,
    MIN(date) AS earliest_observation,
    MAX(date) AS latest_observation
FROM raw.stock_prices_weekly
GROUP BY ticker, DATE_TRUNC('week', date)::date
HAVING COUNT(*) > 1
ORDER BY ticker, week_start;

-- Validation findings:
-- No duplicate ticker-week combinations identified.

-- Conclusion:
-- Existing observations satisfy the intended grain
-- of one record per company per trading week.
-- This also confirms ticker-date uniqueness.

-- Decision:
-- No weekly deduplication is required.

-- Check 09: Identify gaps in weekly stock observations

WITH weekly_data AS (
    SELECT
        ticker,
        date,
        DATE_TRUNC('week', date)::date AS week_start,
        LAG(DATE_TRUNC('week', date)::date) OVER (
            PARTITION BY ticker
            ORDER BY date
        ) AS previous_week
    FROM raw.stock_prices_weekly
)

SELECT
    ticker,
    previous_week,
    week_start,
    week_start - previous_week AS gap_days,
    (week_start - previous_week) / 7 - 1 AS missing_weeks
FROM weekly_data
WHERE week_start - previous_week > 7
ORDER BY missing_weeks DESC, ticker;

-- Validation findings:
-- No internal calendar-week gaps identified
-- across all 50 companies.

-- Conclusion:
-- Each company's available historical stock data
-- maintains continuous weekly coverage.

-- Decision:
-- No internal missing-week imputation is required.
-- Differences in historical coverage will be
-- handled during analysis.

-- Check 10: Profile latest stock observation dates

WITH latest_observations AS (
    SELECT
        ticker,
        MAX(date) AS latest_date
    FROM raw.stock_prices_weekly
    GROUP BY ticker
)

SELECT
    latest_date,
    TRIM(TO_CHAR(latest_date, 'Day')) AS day_name,
    COUNT(*) AS company_count,
    STRING_AGG(ticker, ', ' ORDER BY ticker) AS companies
FROM latest_observations
GROUP BY latest_date
ORDER BY latest_date DESC;

-- Validation findings:
-- Latest observation dates vary across 50 companies.
-- 2026-12-11: 18 companies.
-- 2026-12-14: 25 companies.
-- 2026-12-15: 7 companies.

-- Potential cause:
-- Data retrieval on different days due to
-- API request limitations.
-- Exact cause has not been verified using ingestion logs.

-- Risk:
-- Comparing complete and incomplete trading periods
-- may produce misleading analytical results.

-- Decision:
-- Preserve all raw observations.
-- Implement dynamic completed-week validation
-- during transformation.
-- Avoid hardcoded historical cutoff dates.

-- Check 11: Profile recent weekly company coverage

SELECT
    DATE_TRUNC('week', date)::date AS week_start,
    COUNT(DISTINCT ticker) AS company_count,
    50 - COUNT(DISTINCT ticker) AS missing_companies,
    MIN(date) AS earliest_observation_date,
    MAX(date) AS latest_observation_date,
    COUNT(DISTINCT date) AS distinct_observation_dates
FROM raw.stock_prices_weekly
GROUP BY DATE_TRUNC('week', date)::date
ORDER BY week_start DESC
LIMIT 10;

-- Validation findings:
-- Week starting 2026-12-14:
-- 32 companies available, 18 missing.
-- Company coverage: 64%.
-- Two distinct observation dates.

-- Previous nine examined weeks:
-- All 50 companies represented.
-- Consistent observation dates within each week.

-- Latest full-coverage observation date:
-- 2026-12-11.

-- Decision:
-- Preserve all raw observations.
-- Validate period completeness and company
-- coverage separately during transformation.
-- Do not use a permanent date cutoff.
-- Derive expected company coverage dynamically
-- from company master data in the future.