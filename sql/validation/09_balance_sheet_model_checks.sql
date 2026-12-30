-- Check 01: Validate annual balance sheet model
-- record counts and financial metric coverage.

SELECT
    COUNT(*) AS total_records,

    COUNT(DISTINCT ticker) AS company_count,

    COUNT(total_assets) AS assets_available,

    COUNT(total_liabilities) AS liabilities_available,

    COUNT(parent_equity) AS equity_available,

    COUNT(*) FILTER (
        WHERE total_assets IS NOT NULL
            AND total_liabilities IS NOT NULL
            AND parent_equity IS NOT NULL
    ) AS complete_periods,

    MIN(end_date) AS earliest_period,

    MAX(end_date) AS latest_period

FROM staging.int_annual_balance_sheet;


-- Findings:
-- The model contains 903 annual reporting periods
-- across all 50 companies.
-- Assets are available for 858 periods.
-- Liabilities are available for 563 periods.
-- Parent equity is available for 779 periods.
-- 480 periods contain all three metrics.
-- All coverage counts and date boundaries
-- match the profiling expectations.

-- Decision:
-- Accept the model coverage.
-- Proceed to grain and uniqueness validation.

-- Limitation:
-- Matching coverage counts do not establish
-- individual financial value accuracy.
-- Incomplete periods are intentionally retained.

-- Check 02: Validate annual balance sheet grain
-- and identify duplicate company-period records.

SELECT
    ticker,
    end_date,
    COUNT(*) AS record_count
FROM staging.int_annual_balance_sheet
GROUP BY ticker, end_date
HAVING COUNT(*) > 1
    OR ticker IS NULL
    OR end_date IS NULL
ORDER BY ticker, end_date;

-- Findings:
-- No duplicate ticker and end_date combinations.
-- No NULL ticker or end_date values.
-- The intended annual company-period grain
-- is maintained.

-- Decision:
-- Accept the model grain and uniqueness.
-- Proceed to accounting consistency validation.

-- Limitation:
-- Grain uniqueness does not establish
-- financial value accuracy.

-- Check 03: Identify potentially invalid
-- balance sheet values.

SELECT
    ticker,
    end_date,
    total_assets,
    total_liabilities,
    parent_equity,

    CASE
        WHEN total_assets <= 0
            THEN 'Nonpositive assets'

        WHEN total_liabilities < 0
            THEN 'Negative liabilities'
    END AS issue_type

FROM staging.int_annual_balance_sheet

WHERE total_assets <= 0
    OR total_liabilities < 0

ORDER BY ticker, end_date;

-- Findings:
-- One potentially invalid balance sheet record
-- was identified.
-- BAC FY2008 contains zero total assets.
-- No negative liabilities were identified.

-- Decision:
-- Investigate the original SEC observations
-- and selected filing before correcting the value.

-- Limitation:
-- The cause of the zero assets value
-- has not yet been established.


-- Check 03A: Investigate BAC FY2008 assets
-- and identify the selected source observation.

SELECT
    f.ticker,
    f.tag,
    f.end_date,
    f.value,
    f.filed_date,
    f.accession_number,
    f.form,

    CASE
        WHEN f.accession_number = b.assets_accession_number
            AND f.value = b.total_assets
            AND f.end_date = b.assets_reported_end_date
            AND f.tag = 'Assets'
        THEN 'Selected by model'
        ELSE 'Alternative observation'
    END AS selection_status

FROM staging.stg_sec_facts f

INNER JOIN staging.int_annual_balance_sheet b
    ON f.ticker = b.ticker
    AND f.end_date = b.end_date

WHERE f.ticker = 'BAC'
    AND f.end_date = '2008-12-31'
    AND f.tag IN (
        'Assets',
        'LiabilitiesAndStockholdersEquity'
    )
    AND f.unit = 'USD'
    AND f.start_date IS NULL
    AND f.form IN ('10-K', '10-K/A')

ORDER BY f.filed_date DESC, f.tag, f.value;

-- Findings:
-- BAC FY2008 zero assets originated from
-- the filing dated 2011-02-25.
-- An earlier filing dated 2010-02-26 reports
-- assets of USD 1,817,943,000,000.
-- The earlier assets value matches
-- LiabilitiesAndStockholdersEquity exactly.
-- Latest-filing ranking selected the zero value.

-- Decision:
-- Introduce a positive-assets eligibility rule
-- before ranking annual balance sheet facts.
-- Preserve all original observations in raw
-- and staging layers.

-- Limitation:
-- The underlying reason for the zero value
-- in the later SEC filing remains unverified.
-- The earlier value is supported by overlapping
-- SEC facts but not independently verified
-- against the original financial statement.

-- Check 03B: Validate BAC FY2008 assets
-- after applying the positive-assets filter.

SELECT
    ticker,
    end_date,
    total_assets,
    total_liabilities,
    parent_equity,
    assets_filed_date,
    assets_accession_number
FROM staging.int_annual_balance_sheet
WHERE ticker = 'BAC'
    AND end_date = '2008-12-31';


    -- Findings:
-- BAC FY2008 total assets corrected from zero
-- to USD 1,817,943,000,000.
-- The eligible filing dated 2010-02-26 was selected.
-- Source accession number is preserved.
-- Liabilities and parent equity remain unchanged.
-- Total model records remain at 903.

-- Decision:
-- Retain the positive-assets eligibility rule.
-- Preserve original observations in raw and
-- staging layers for traceability.

-- Limitation:
-- The original cause of the zero assets value
-- remains unverified.
-- The correction is supported by SEC observations
-- but not independently verified against
-- the original financial statement.

-- Post-correction findings:
-- No nonpositive assets remain.
-- No negative liabilities were identified.
-- BAC FY2008 correction was successful.

-- Decision:
-- Accept the financial value validity check.
-- Retain the positive-assets eligibility rule.

-- Limitation:
-- Passing the validity check does not establish
-- the accuracy of every financial observation.

-- Check 04: Identify conflicting balance sheet
-- values within the same reporting date,
-- accounting tag and SEC filing.

SELECT
    ticker,
    end_date,
    accession_number,
    tag,
    COUNT(DISTINCT value) AS distinct_values,
    MIN(value) AS minimum_value,
    MAX(value) AS maximum_value

FROM staging.stg_sec_facts

WHERE tag IN (
    'Assets',
    'Liabilities',
    'StockholdersEquity'
)
    AND unit = 'USD'
    AND start_date IS NULL
    AND form IN ('10-K', '10-K/A')
    AND end_date <= filed_date

GROUP BY
    ticker,
    end_date,
    accession_number,
    tag

HAVING COUNT(DISTINCT value) > 1

ORDER BY ticker, end_date, tag;


-- Findings:
-- No conflicting source values were identified
-- for Assets, Liabilities or StockholdersEquity
-- within the same reporting date and SEC filing.

-- Decision:
-- Retain the current ranking and selection logic.

-- Limitation:
-- This check does not establish consistency
-- across different SEC filings or independently
-- verify individual financial values.

-- Check 05: Reconfirm balance sheet coverage
-- after applying financial validity rules.

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT ticker) AS company_count,
    COUNT(total_assets) AS assets_available,
    COUNT(total_liabilities) AS liabilities_available,
    COUNT(parent_equity) AS equity_available,

    COUNT(*) FILTER (
        WHERE total_assets IS NOT NULL
            AND total_liabilities IS NOT NULL
            AND parent_equity IS NOT NULL
    ) AS complete_periods

FROM staging.int_annual_balance_sheet;

-- Findings:
-- All 903 annual company-period records are retained.
-- All 50 companies remain represented.
-- Assets coverage remains at 858 periods.
-- Liabilities coverage remains at 563 periods.
-- Parent equity coverage remains at 779 periods.
-- Complete balance sheet coverage remains at 480 periods.
-- The positive-assets filter did not reduce coverage.

-- Decision:
-- Accept the annual balance sheet model.
-- Complete the planned balance sheet validation.
-- Proceed to weekly stock price transformation.

-- Limitation:
-- Historical metric coverage remains incomplete.
-- Missing financial values are intentionally retained.
-- Further historical recovery is deferred.