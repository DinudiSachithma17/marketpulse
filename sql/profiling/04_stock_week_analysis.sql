-- Check 01: Identify the distribution of
-- weekly stock observations by trading weekday.

SELECT
    EXTRACT(ISODOW FROM trading_date)::integer
        AS weekday_number,

    TRIM(TO_CHAR(trading_date, 'Day'))
        AS trading_day,

    COUNT(*) AS total_records,

    COUNT(DISTINCT ticker) AS company_count,

    COUNT(DISTINCT trading_date) AS distinct_dates

FROM staging.stg_stock_prices_weekly

GROUP BY 1, 2
ORDER BY 1;

-- Findings:
-- Total weekly stock observations: 64,893.
-- Friday observations: 62,662.
-- Thursday observations: 2,160.
-- Monday observations: 64 across 2 dates.
-- Tuesday observations: 7 across 1 date.
-- No Wednesday or weekend observations.

-- Decision:
-- Do not apply a Friday-only filtering rule.
-- Investigate unusual Monday and Tuesday dates.

-- Limitation:
-- Weekday distribution alone cannot establish
-- whether a trading week is complete.
-- Thursday observations may represent
-- legitimate holiday-shortened trading weeks.


-- Check 02: Investigate Monday, Tuesday
-- and Wednesday weekly observations.

SELECT
    trading_date,
    week_start,
    TRIM(TO_CHAR(trading_date, 'Day')) AS trading_day,
    COUNT(*) AS total_records,
    COUNT(DISTINCT ticker) AS company_count,
    MIN(downloaded_at_ny) AS earliest_download,
    MAX(downloaded_at_ny) AS latest_download

FROM staging.stg_stock_prices_weekly

WHERE EXTRACT(ISODOW FROM trading_date)
    IN (1, 2, 3)

GROUP BY
    trading_date,
    week_start

ORDER BY trading_date;

-- Findings:
-- 39 observations dated 2001-09-10 represent
-- a legitimate shortened trading week.
-- US equity markets remained closed for the
-- remainder of that week following 9/11.
-- Markets reopened on 2001-09-17.
--
-- 25 observations dated 2026-12-14 and
-- 7 observations dated 2026-12-15 represent
-- incomplete weekly snapshots.

-- Decision:
-- Retain legitimate shortened trading weeks.
-- Exclude incomplete weekly observations.
-- Use an exchange trading calendar rather
-- than hardcoded weekday filtering.

-- Limitation:
-- Historical Thursday observations have not
-- yet been validated against a trading calendar.

-- Reference:
-- https://www.sec.gov/divisions/marketreg/mr-noaction/nasdaq092101.htm

-- Check 03: Classify weekly stock observations
-- against the exchange trading calendar.

WITH classified AS (

    SELECT
        s.ticker,
        s.trading_date,
        s.week_start,
        s.downloaded_at,
        c.expected_trading_date,
        c.expected_market_close,

        CASE
            WHEN c.week_start IS NULL
                THEN 'Missing calendar week'

            WHEN s.trading_date < c.expected_trading_date
                THEN 'Incomplete trading week'

            WHEN s.trading_date > c.expected_trading_date
                THEN 'Unexpected trading date'

            WHEN s.downloaded_at IS NULL
                THEN 'Missing ingestion timestamp'

            WHEN s.downloaded_at < c.expected_market_close
                THEN 'Downloaded before market close'

            ELSE 'Complete trading week'

        END AS week_status

    FROM staging.stg_stock_prices_weekly s

    LEFT JOIN staging.weekly_trading_calendar c
        ON s.week_start = c.week_start
)

SELECT
    week_status,
    COUNT(*) AS total_records,
    COUNT(DISTINCT ticker) AS company_count,
    COUNT(DISTINCT week_start) AS distinct_weeks

FROM classified

GROUP BY week_status
ORDER BY week_status;

-- Findings:
-- 64,861 observations satisfy weekly completeness rules.
-- All 50 companies retain complete observations.
-- Complete observations span 1,414 distinct weeks.
-- 32 incomplete observations belong to 32 companies
-- within a single trading week.
-- No missing calendar matches or unexpected dates.
-- No missing ingestion timestamps or observations
-- classified as downloaded before market close.
-- Classified counts reconcile with 64,893 raw records.

-- Decision:
-- Retain only calendar-eligible complete weeks
-- in the intermediate stock price model.
-- Preserve incomplete observations in raw and staging.

-- Limitation:
-- Calendar eligibility does not independently
-- guarantee finalized provider prices.
-- NYSE is used as a shared reference calendar.