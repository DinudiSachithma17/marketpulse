-- Check 01: Validate intermediate stock model
-- coverage and historical date range.

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT ticker) AS company_count,
    COUNT(DISTINCT week_start) AS distinct_weeks,
    MIN(trading_date) AS earliest_trading_date,
    MAX(trading_date) AS latest_trading_date

FROM staging.int_stock_prices_weekly;

-- Findings:
-- Total intermediate records: 64,861.
-- All 50 companies remain represented.
-- Observations span 1,414 distinct trading weeks.
-- Earliest trading date: 1999-11-12.
-- Latest trading date: 2026-12-11.
-- All results match expected coverage.

-- Decision:
-- Accept the intermediate model coverage.

-- Limitation:
-- Aggregate coverage does not guarantee
-- uniqueness or continuous history per company.

-- Check 02: Validate one record per company
-- per trading week and check for null keys.

SELECT
    ticker,
    week_start,
    COUNT(*) AS record_count
FROM staging.int_stock_prices_weekly
GROUP BY ticker, week_start
HAVING COUNT(*) > 1
    OR ticker IS NULL
    OR week_start IS NULL
ORDER BY ticker, week_start;


-- Findings:
-- No duplicate ticker and week_start combinations.
-- No NULL values in the logical key columns.
-- The model satisfies its intended weekly grain.

-- Decision:
-- Accept ticker and week_start as the logical key.

-- Limitation:
-- Uniqueness is validated through SQL.
-- No physical primary key is enforced yet.

-- Check 03: Validate weekly completeness
-- and reconcile intermediate record counts.

WITH completeness_check AS (

    SELECT
        COUNT(*) AS invalid_records

    FROM staging.int_stock_prices_weekly s

    LEFT JOIN staging.weekly_trading_calendar c
        ON s.week_start = c.week_start

    WHERE c.week_start IS NULL
        OR s.trading_date IS DISTINCT FROM
            c.expected_trading_date
        OR s.downloaded_at IS NULL
        OR s.downloaded_at < c.expected_market_close

),

record_counts AS (

    SELECT
        (SELECT COUNT(*)
         FROM staging.stg_stock_prices_weekly)
            AS staging_records,

        (SELECT COUNT(*)
         FROM staging.int_stock_prices_weekly)
            AS intermediate_records

)

SELECT
    r.staging_records,
    r.intermediate_records,

    r.staging_records - r.intermediate_records
        AS excluded_records,

    c.invalid_records

FROM record_counts r
CROSS JOIN completeness_check c;


-- Findings:
-- Staging contains 64,893 stock observations.
-- Intermediate contains 64,861 observations.
-- 32 incomplete weekly observations were excluded.
-- No calendar-ineligible observations remain.
-- Record counts match the expected results.

-- Decision:
-- Accept the intermediate stock price model.
-- Complete the planned intermediate validation.
-- Proceed to data warehouse design.

-- Limitation:
-- Calendar eligibility does not independently
-- guarantee finalized provider prices.
-- Record count reconciliation does not establish
-- exact row-by-row source reconciliation.