-- Verify that the staging model preserves all raw SEC observations.

SELECT
    (SELECT COUNT(*) FROM raw.sec_facts) AS raw_count,
    (SELECT COUNT(*) FROM staging.stg_sec_facts) AS staging_count;

-- Findings:
-- Raw SEC record count: 1,429,440
-- Staging SEC record count: 1,429,440
-- Record counts match.

-- Conclusion:
-- The staging transformation preserves the raw record count.
-- No record count discrepancy was detected.

-- Limitation:
-- Matching counts do not guarantee value-level accuracy.

    -- Inspect the calculated reporting period duration.

SELECT
    ticker,
    tag,
    start_date,
    end_date,
    period_duration_days,
    value
FROM staging.stg_sec_facts
WHERE ticker = 'AAPL'
    AND tag = 'NetIncomeLoss'
ORDER BY end_date DESC, filed_date DESC
LIMIT 20;

-- Findings:
-- The sampled reporting period durations are calculated correctly.
-- Quarterly observations have a duration of 90 days.
-- Six-month observations have a duration of 181 days.
-- Nine-month observations have a duration of 272 days.
-- Annual observations have a duration of 363 days.
-- Sampled cumulative net income values reconcile with quarterly values.
-- Repeated financial observations remain in the staging model.

-- Decision:
-- Preserve all reporting periods and repeated observations in staging.
-- Apply annual period filtering and filing selection
-- in the intermediate transformation layer.

-- Limitation:
-- This check examines a sample of Apple observations only.
-- Duration alone does not guarantee correct period classification.

SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_schema = 'raw'
    AND table_name = 'stock_prices_weekly'
ORDER BY ordinal_position;


-- Check 03: Verify that the stock staging model
-- preserves all raw stock price observations.

SELECT
    (SELECT COUNT(*) FROM raw.stock_prices_weekly) AS raw_count,
    (SELECT COUNT(*) FROM staging.stg_stock_prices_weekly) AS staging_count;
-- Findings:
-- Raw stock record count: 64,893
-- Staging stock record count: 64,893
-- No record count discrepancy was detected.

-- Conclusion:
-- The stock staging model preserves the raw record count.

-- Limitation:
-- Matching counts do not guarantee value-level accuracy.

-- Check 04: Validate derived weekly periods
-- and New York timestamp conversion.

WITH ranked AS (
    SELECT
        ticker,
        trading_date,
        week_start,
        adjusted_close,
        downloaded_at,
        downloaded_at_ny,
        ROW_NUMBER() OVER (
            PARTITION BY ticker
            ORDER BY trading_date DESC
        ) AS row_num
    FROM staging.stg_stock_prices_weekly
    WHERE ticker IN ('AAPL', 'JPM', 'NEE')
)

SELECT *
FROM ranked
WHERE row_num <= 3
ORDER BY ticker, trading_date DESC;

-- Findings:
-- All nine sampled records have the correct week_start.
-- JPM and NEE have different trading dates but share
-- the same weekly period identifier.
-- Sampled ingestion timestamps are correctly converted
-- to New York local time.
-- Original trading dates and timestamps are preserved.

-- Decision:
-- Use week_start as the common weekly period identifier.
-- Retain original trading dates and ingestion timestamps.
-- Handle incomplete weekly observations downstream.

-- Limitation:
-- This is a sample-based validation.
-- Correct weekly alignment does not establish
-- whether a trading week is complete.

-- Check 06: Validate GS fiscal period correction.

SELECT
    ticker,
    start_date,
    reported_end_date,
    end_date,
    net_income,
    filed_date,
    accession_number
FROM staging.int_annual_net_income
WHERE ticker = 'GS'
    AND end_date BETWEEN '2008-01-01'
                     AND '2008-12-31';

                     -- Findings:
-- GS FY2008 now contains one annual net income record.
-- The original reported end date is preserved.
-- The standardized end date is 2008-11-28.
-- Net income remains USD 2,322 million.
-- The latest filing was selected.
-- Total model records decreased from 898 to 897.

-- Decision:
-- Retain the fiscal period override provisionally.
-- Preserve original reporting dates for traceability.

-- Limitation:
-- This check confirms correct transformation behavior,
-- not independent verification of the fiscal end date.
-- Source reporting start dates and durations remain
-- unchanged.

-- Check 07: Revalidate annual reporting gaps
-- after applying fiscal period corrections.

WITH period_gaps AS (
    SELECT
        ticker,
        end_date,
        LAG(end_date) OVER (
            PARTITION BY ticker
            ORDER BY end_date
        ) AS previous_end_date
    FROM staging.int_annual_net_income
)

SELECT
    ticker,
    previous_end_date,
    end_date,
    end_date - previous_end_date AS gap_days
FROM period_gaps
WHERE previous_end_date IS NOT NULL
    AND (end_date - previous_end_date)
        NOT BETWEEN 350 AND 380
ORDER BY ticker, end_date;

-- Findings:
-- The two-day GS reporting date inconsistency
-- has been eliminated.
-- ECL retains a 731-day gap due to missing
-- FY2020 net income.
-- GS retains a 398-day gap between FY2008
-- and FY2009.

-- Decision:
-- Retain both remaining exceptions.
-- Proceed to financial period alignment validation.

-- Limitation:
-- ECL FY2020 net income remains unavailable
-- under the current transformation rules.
-- GS fiscal year-end transition requires
-- independent source confirmation.

-- Check 08: Compare annual revenue and
-- net income reporting period coverage.

WITH period_alignment AS (
    SELECT
        COALESCE(r.ticker, n.ticker) AS ticker,
        COALESCE(r.end_date, n.end_date) AS end_date,
        CASE
            WHEN r.ticker IS NULL THEN 'net_income_only'
            WHEN n.ticker IS NULL THEN 'revenue_only'
            ELSE 'matched'
        END AS alignment_status
    FROM staging.int_annual_revenue r
    FULL OUTER JOIN staging.int_annual_net_income n
        ON r.ticker = n.ticker
        AND r.end_date = n.end_date
)

SELECT
    alignment_status,
    COUNT(*) AS total_periods,
    COUNT(DISTINCT ticker) AS company_count
FROM period_alignment
GROUP BY alignment_status
ORDER BY alignment_status;

-- Findings:
-- 870 company-period combinations have both
-- revenue and net income available.
-- 27 periods contain net income only.
-- 6 periods contain revenue only.
-- All 50 companies have matched periods.
-- Overall reporting period alignment is 96.3%.
-- Model record counts reconcile correctly.

-- Decision:
-- Investigate unmatched periods at company level
-- before finalizing financial period alignment.

-- Limitation:
-- Matching reporting end dates do not independently
-- establish accounting comparability or identical
-- reporting start dates.
-- Unmatched periods may represent missing metrics
-- or reporting date inconsistencies.


-- Check 09: Identify unmatched revenue
-- and net income reporting periods.

SELECT
    COALESCE(r.ticker, n.ticker) AS ticker,
    COALESCE(r.end_date, n.end_date) AS end_date,
    r.revenue,
    n.net_income,
    CASE
        WHEN r.ticker IS NULL THEN 'net_income_only'
        WHEN n.ticker IS NULL THEN 'revenue_only'
    END AS alignment_status
FROM staging.int_annual_revenue r
FULL OUTER JOIN staging.int_annual_net_income n
    ON r.ticker = n.ticker
    AND r.end_date = n.end_date
WHERE r.ticker IS NULL
    OR n.ticker IS NULL
ORDER BY ticker, end_date;

-- Findings:
-- 33 unmatched company-period combinations exist
-- across 10 companies.
-- 27 periods contain net income only.
-- 6 periods contain revenue only.
-- Most unmatched periods occur in earlier
-- historical reporting years.
-- No obvious alternative fiscal date pairs
-- were identified among the unmatched records.

-- Decision:
-- Retain unmatched financial periods.
-- Represent unavailable metrics as NULL
-- in the future financial fact table.
-- Avoid further historical recovery for now.

-- Limitation:
-- The exact causes of all missing metrics
-- have not been independently investigated.
-- Financial ratios requiring missing metrics
-- cannot be calculated for those periods.

-- Check 10: Identify conflicting net income values
-- within the same annual reporting interval
-- and SEC filing.

SELECT
    ticker,
    start_date,
    end_date,
    accession_number,
    tag,
    COUNT(DISTINCT value) AS distinct_values,
    MIN(value) AS minimum_value,
    MAX(value) AS maximum_value
FROM staging.stg_sec_facts
WHERE tag IN (
    'NetIncomeLoss',
    'ProfitLoss',
    'NetIncomeLossAttributableToNoncontrollingInterest'
)
    AND unit = 'USD'
    AND form IN ('10-K', '10-K/A')
    AND period_duration_days BETWEEN 350 AND 380
    AND end_date <= filed_date
GROUP BY
    ticker,
    start_date,
    end_date,
    accession_number,
    tag
HAVING COUNT(DISTINCT value) > 1
ORDER BY ticker, end_date, tag;

-- Findings:
-- No conflicting values were identified within
-- the same annual reporting interval, accounting
-- tag and SEC filing.

-- Decision:
-- Retain the current net income selection logic.
-- Complete the planned net income validation.

-- Limitation:
-- This check does not establish consistency
-- across different filings or independently
-- verify the accuracy of fallback calculations.