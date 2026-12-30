-- Check 01: Validate overall net income model coverage.

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT ticker) AS company_count,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM staging.int_annual_net_income;

-- Findings:
-- The annual net income model contains 898 records.
-- All 50 companies are represented.
-- Reporting periods range from 2007-09-29
-- to 2026-10-03.
-- Net income contains 22 more records than revenue.

-- Decision:
-- Accept overall company coverage.
-- Continue with fallback and uniqueness validation.

-- Limitation:
-- Record counts alone do not establish uniqueness,
-- financial accuracy or alignment with revenue periods.
-- The reason for the record count difference
-- has not yet been established.

SELECT
    ticker,
    calculation_method,
    COUNT(*) AS total_periods,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM staging.int_annual_net_income
WHERE calculation_method <> 'reported'
GROUP BY
    ticker,
    calculation_method
ORDER BY ticker;

-- Findings:
-- All 64 expected fallback records were recovered.
-- 52 records use the calculated fallback method.
-- 12 records use the direct ProfitLoss fallback.
-- All company-level counts and date ranges
-- match the earlier profiling results.

-- Decision:
-- Accept fallback rule execution.
-- Retain calculation methods for traceability.

-- Limitation:
-- Matching counts confirms transformation coverage,
-- not independent financial accuracy.

-- Check 03: Validate the intended model grain.

SELECT
    ticker,
    end_date,
    COUNT(*) AS record_count
FROM staging.int_annual_net_income
GROUP BY
    ticker,
    end_date
HAVING COUNT(*) > 1
ORDER BY ticker, end_date;

-- Findings:
-- No duplicate ticker and end_date combinations
-- were identified among the 898 records.

-- Decision:
-- Accept the model's grain and uniqueness.

-- Limitation:
-- Unique reporting end dates do not guarantee
-- unique fiscal years because alternative dates
-- may represent the same fiscal year.

-- Check 04: Identify unusual gaps between
-- consecutive annual reporting periods.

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
-- Three unusual annual reporting gaps were identified.
-- ECL has a missing 2020 net income period.
-- GS has two reporting end dates separated by 2 days.
-- GS also has a 396-day reporting period gap.

-- Decision:
-- Retain ECL 2020 as missing for now.
-- Investigate GS reporting dates before applying
-- any fiscal period corrections.

-- Limitation:
-- Unusual reporting gaps do not necessarily
-- indicate data errors.
-- The cause of GS reporting date differences
-- has not yet been verified.

-- Check 05: Investigate GS annual reporting dates.

SELECT
    ticker,
    start_date,
    reported_end_date,
    end_date,
    net_income,
    period_duration_days,
    source_tag,
    filed_date,
    accession_number
FROM staging.int_annual_net_income
WHERE ticker = 'GS'
    AND end_date BETWEEN '2007-01-01'
                     AND '2010-12-31'
ORDER BY end_date;

-- Findings:
-- GS has two FY2008 observations with identical
-- net income of USD 2,322 million.
-- Official annual reports confirm that the actual
-- FY2008 end date was 2008-11-28.
-- GS changed its fiscal year-end from November
-- to December, explaining the longer annual gap.

-- Decision:
-- Standardize GS 2008-11-30 to 2008-11-28.
-- Retain the genuine fiscal year-end transition.

-- Source:
-- Goldman Sachs 2009 Form 10-K, Item 1
-- and Notes to Consolidated Financial Statements.
-- https://www.goldmansachs.com/investor-relations/financials/10k/docs/2009-10-k-doc.pdf

-- Limitation:
-- The exact reason for the alternative date in
-- the SEC extracted observations is unverified.
-- The short transition period is outside our
-- current annual duration filter.