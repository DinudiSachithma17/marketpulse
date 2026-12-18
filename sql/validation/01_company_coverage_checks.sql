-- =============================================
-- MarketPulse: Company Coverage Validation
-- Purpose: Verify company coverage in raw tables
-- =============================================

-- Check 01: Stock market data coverage
SELECT
    COUNT(DISTINCT ticker) AS total_companies,
    COUNT(*) AS total_records
FROM raw.stock_prices_weekly;


-- Check 02: SEC financial data coverage
SELECT
    COUNT(DISTINCT ticker) AS total_companies,
    COUNT(*) AS total_records
FROM raw.sec_facts;

-- Check 03: Cross-dataset company coverage

WITH stock_companies AS (
    SELECT DISTINCT ticker
    FROM raw.stock_prices_weekly
),
sec_companies AS (
    SELECT DISTINCT ticker
    FROM raw.sec_facts
)
SELECT
    COALESCE(s.ticker, f.ticker) AS ticker,
    CASE
        WHEN s.ticker IS NULL THEN 'Missing stock data'
        WHEN f.ticker IS NULL THEN 'Missing SEC data'
    END AS issue
FROM stock_companies s
FULL OUTER JOIN sec_companies f
    ON s.ticker = f.ticker
WHERE s.ticker IS NULL
   OR f.ticker IS NULL;

   -- Check 04: Stock market historical coverage

SELECT
    ticker,
    MIN(date) AS earliest_date,
    MAX(date) AS latest_date,
    COUNT(*) AS total_records
FROM raw.stock_prices_weekly
GROUP BY ticker
ORDER BY earliest_date;

-- Check 05: SEC financial historical coverage

SELECT
    ticker,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period,
    COUNT(*) AS total_observations
FROM raw.sec_facts
GROUP BY ticker
ORDER BY earliest_period;