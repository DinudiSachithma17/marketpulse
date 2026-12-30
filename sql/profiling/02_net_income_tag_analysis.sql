-- Check 01: Discover potential net income tags
-- and their company coverage.

SELECT
    tag,
    COUNT(*) AS total_observations,
    COUNT(DISTINCT ticker) AS company_count
FROM staging.stg_sec_facts
WHERE tag ILIKE '%NetIncome%'
    AND unit = 'USD'
GROUP BY tag

-- Findings:
-- NetIncomeLoss contains 12,758 observations
-- across all 50 companies.
-- Other tags represent different income concepts,
-- components or accounting adjustments.

-- Decision:
-- Select NetIncomeLoss as the primary candidate
-- for annual net income transformation.

-- Limitation:
-- Current coverage includes different reporting
-- durations and repeated filing observations.
-- Annual coverage requires further validation.

-- Check 02: Validate annual net income coverage
-- across the company universe.

SELECT
    ticker,
    COUNT(*) AS total_observations,
    COUNT(DISTINCT end_date) AS distinct_periods,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM staging.stg_sec_facts
WHERE tag = 'NetIncomeLoss'
    AND unit = 'USD'
    AND form IN ('10-K', '10-K/A')
    AND period_duration_days BETWEEN 350 AND 380
    AND end_date <= filed_date
GROUP BY ticker


-- Findings:
-- All 50 companies have annual NetIncomeLoss observations.
-- Most companies have extensive historical coverage.
-- AEP, CAT and MA have limited recent coverage.
-- ECL has relatively few distinct reporting periods.
-- SO has limited historical coverage.

-- Decision:
-- Investigate alternative income tags for companies
-- with insufficient historical coverage.

-- Limitation:
-- Distinct end dates may include alternative dates
-- representing the same fiscal year.

-- Check 03: Investigate alternative income tags
-- for companies with limited annual coverage.

SELECT
    ticker,
    tag,
    COUNT(DISTINCT end_date) AS distinct_periods,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM staging.stg_sec_facts
WHERE ticker IN ('AEP', 'CAT', 'MA', 'ECL', 'SO')
    AND (
        tag ILIKE '%NetIncome%'
        OR tag ILIKE '%ProfitLoss%'
    )
    AND unit = 'USD'
    AND form IN ('10-K', '10-K/A')
    AND period_duration_days BETWEEN 350 AND 380
    AND end_date <= filed_date
GROUP BY ticker, tag


-- Findings:
-- ProfitLoss provides greater historical coverage
-- for AEP, CAT, ECL, MA and SO.
-- Noncontrolling interest income is also available
-- across many of these reporting periods.

-- Decision:
-- Investigate whether parent net income can be
-- derived from consolidated net income and
-- noncontrolling interest income.

-- Limitation:
-- ProfitLoss and NetIncomeLoss represent different
-- accounting concepts and cannot be directly substituted.

-- Check 04: Compare reported parent net income
-- with calculated parent net income.

WITH annual_income AS (
    SELECT
        ticker,
        start_date,
        end_date,
        accession_number,
        MAX(value) FILTER (
            WHERE tag = 'NetIncomeLoss'
        ) AS reported_net_income,

        MAX(value) FILTER (
            WHERE tag = 'ProfitLoss'
        ) AS consolidated_net_income,

        MAX(value) FILTER (
            WHERE tag =
                'NetIncomeLossAttributableToNoncontrollingInterest'
        ) AS noncontrolling_income

    FROM staging.stg_sec_facts
    WHERE ticker IN ('AEP', 'CAT', 'ECL', 'MA', 'SO')
        AND tag IN (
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
        accession_number

    HAVING COUNT(DISTINCT tag) = 3
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'NetIncomeLoss'
        ) = 1
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'ProfitLoss'
        ) = 1
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag =
                'NetIncomeLossAttributableToNoncontrollingInterest'
        ) = 1
)

SELECT
    ticker,
    end_date,
    accession_number,
    reported_net_income,
    consolidated_net_income,
    noncontrolling_income,
    consolidated_net_income - noncontrolling_income
        AS calculated_net_income,
    reported_net_income -
        (consolidated_net_income - noncontrolling_income)
        AS difference
FROM annual_income
ORDER BY ticker, end_date;

-- Findings:
-- 48 filing-level comparisons were evaluated.
-- 45 calculated values match reported net income.
-- Three mismatches were identified for MA.
-- All three mismatches originate from accession
-- 0001141391-14-000003.
-- AEP, CAT, ECL and SO have no observed mismatches.

-- Decision:
-- Retain directly reported NetIncomeLoss as
-- the preferred source.
-- Investigate calculated fallback coverage.
-- Treat MA separately until its reporting
-- inconsistencies are resolved.

-- Limitation:
-- Matching historical observations do not guarantee
-- that the calculation is valid for every period.
-- The root cause of MA mismatches is unverified.

-- Check 05: Identify missing annual net income
-- periods with available calculation components.

WITH annual_income AS (
    SELECT
        ticker,
        start_date,
        end_date,
        accession_number,
        MAX(value) FILTER (
            WHERE tag = 'ProfitLoss'
        ) AS consolidated_net_income,
        MAX(value) FILTER (
            WHERE tag =
                'NetIncomeLossAttributableToNoncontrollingInterest'
        ) AS noncontrolling_income
    FROM staging.stg_sec_facts
    WHERE ticker IN ('AEP', 'CAT', 'ECL', 'MA', 'SO')
        AND tag IN (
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
        accession_number
    HAVING COUNT(DISTINCT tag) = 2
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'ProfitLoss'
        ) = 1
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag =
                'NetIncomeLossAttributableToNoncontrollingInterest'
        ) = 1
),

reported_periods AS (
    SELECT DISTINCT
        ticker,
        end_date
    FROM staging.stg_sec_facts
    WHERE tag = 'NetIncomeLoss'
        AND unit = 'USD'
        AND form IN ('10-K', '10-K/A')
        AND period_duration_days BETWEEN 350 AND 380
        AND end_date <= filed_date
)

SELECT
    a.ticker,
    COUNT(DISTINCT a.end_date) AS recoverable_periods,
    MIN(a.end_date) AS earliest_period,
    MAX(a.end_date) AS latest_period
FROM annual_income a
LEFT JOIN reported_periods r
    ON a.ticker = r.ticker
    AND a.end_date = r.end_date
WHERE r.ticker IS NULL
GROUP BY a.ticker
ORDER BY a.ticker;

-- Findings:
-- 64 potentially recoverable annual periods identified.
-- AEP: 12
-- CAT: 15
-- ECL: 9
-- MA: 12
-- SO: 16
-- Both calculation components are available within
-- the same filing and reporting interval.

-- Decision:
-- Consider calculated parent net income as a fallback
-- when directly reported net income is unavailable.

-- Limitation:
-- Component availability does not guarantee accuracy.
-- MA requires additional verification due to the
-- mismatches identified in Check 04.
-- ECL may still have a missing annual period.

-- Check 06: Investigate MA net income components
-- for recent annual reporting periods.

SELECT
    end_date,
    filed_date,
    accession_number,
    tag,
    label,
    value
FROM staging.stg_sec_facts
WHERE ticker = 'MA'
    AND tag IN (
        'NetIncomeLoss',
        'ProfitLoss',
        'NetIncomeLossAttributableToNoncontrollingInterest',
        'NetIncomeLossAttributableToRedeemableNoncontrollingInterest'
    )
    AND unit = 'USD'
    AND form IN ('10-K', '10-K/A')
    AND period_duration_days BETWEEN 350 AND 380
    AND end_date <= filed_date
    AND end_date = '2025-12-31'
ORDER BY filed_date, accession_number, tag;


-- Findings:
-- MA FY2025 ProfitLoss is USD 14,968 million.
-- Noncontrolling interest observation is USD 21 million.
-- Calculated parent net income is USD 14,947 million.
-- Official annual report shows USD 14,968 million
-- as reported net income and the EPS numerator.

-- Decision:
-- Do not automatically subtract noncontrolling
-- interest income for MA.
-- Consider ProfitLoss as a company-specific fallback
-- for verified reporting periods.

-- Source:
-- Mastercard 2025 Form 10-K, Item 8 and Note 4.
-- https://www.sec.gov/Archives/edgar/data/1141391/000114139126000013/ma-20251231.htm

-- Limitation:
-- FY2025 verification does not establish that the
-- same reporting treatment applies to all years.

-- Check 07: Retrieve historical ProfitLoss values
-- for MA during missing net income periods.

WITH ranked AS (
    SELECT
        ticker,
        start_date,
        end_date,
        value AS net_income_candidate,
        filed_date,
        accession_number,
        ROW_NUMBER() OVER (
            PARTITION BY ticker, end_date
            ORDER BY filed_date DESC,
                     accession_number DESC
        ) AS row_num
    FROM staging.stg_sec_facts
    WHERE ticker = 'MA'
        AND tag = 'ProfitLoss'
        AND unit = 'USD'
        AND form IN ('10-K', '10-K/A')
        AND period_duration_days BETWEEN 350 AND 380
        AND end_date <= filed_date
        AND end_date BETWEEN '2014-01-01'
                         AND '2025-12-31'
)

SELECT
    ticker,
    start_date,
    end_date,
    net_income_candidate,
    filed_date,
    accession_number
FROM ranked
WHERE row_num = 1
ORDER BY end_date;

-- Findings:
-- All 12 missing annual periods for MA have
-- available ProfitLoss observations.
-- Values were compared against Mastercard's
-- 2016, 2019, 2022 and 2025 annual reports.
-- All 12 values match reported net income.

-- Decision:
-- Use ProfitLoss directly as a fallback for MA
-- for fiscal periods ending in 2014-2025.
-- Do not subtract noncontrolling interest income.

-- Limitation:
-- This fallback is verified only for the
-- identified historical periods.
-- Future reporting periods require validation.