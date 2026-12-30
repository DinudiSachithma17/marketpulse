-- Check 01: Discover revenue-related financial concepts

SELECT
    tag,
    COUNT(*) AS total_observations,
    COUNT(DISTINCT ticker) AS company_count
FROM raw.sec_facts
WHERE tag ILIKE '%revenue%'
GROUP BY tag
ORDER BY
    company_count DESC,
    total_observations DESC;

    -- Findings:
-- Revenues has the highest company coverage:
-- 45 companies and 7,998 observations.
--
-- RevenueFromContractWithCustomerExcludingAssessedTax
-- covers 32 companies with 3,112 observations.
--
-- SalesRevenueNet covers 24 companies
-- with 2,939 observations.
--
-- Revenue-related tags include total revenue,
-- revenue components, deferred revenue, costs,
-- and pro forma financial information.
--
-- Company coverage alone is insufficient to
-- determine the correct revenue mapping.
--
-- Decision:
-- Shortlist the three main revenue tags for
-- further company-level and period-level analysis.
-- Investigate alternative tags where necessary.
-- Do not aggregate different revenue tags directly.

-- Check 02: Company-level coverage of candidate revenue tags

SELECT
    ticker,

    COUNT(*) FILTER (
        WHERE tag = 'Revenues'
    ) AS revenues_count,

    COUNT(*) FILTER (
        WHERE tag = 
        'RevenueFromContractWithCustomerExcludingAssessedTax'
    ) AS contract_revenue_count,

    COUNT(*) FILTER (
        WHERE tag = 'SalesRevenueNet'
    ) AS sales_revenue_count

FROM raw.sec_facts
GROUP BY ticker
ORDER BY ticker;

-- Findings:
-- At least one of the three candidate revenue tags
-- is available for 49 out of 50 companies (98%).
--
-- AMZN, ECL, LIN and NKE do not use the Revenues
-- tag but have alternative candidate revenue tags.
--
-- GS has no observations under any of the three
-- shortlisted revenue tags.
--
-- Several companies use multiple candidate tags.
--
-- Decision:
-- Investigate alternative revenue tags for GS.
-- Examine historical coverage and overlapping
-- reporting periods before defining mapping rules.
--
-- Limitation:
-- Company-level tag availability does not guarantee
-- complete historical coverage or semantic equivalence.

-- Check 03: Discover alternative revenue tags for GS

SELECT
    tag,
    label,
    unit,
    COUNT(*) AS total_observations,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM raw.sec_facts
WHERE ticker = 'GS'
    AND tag ILIKE '%revenue%'
GROUP BY
    tag,
    label,
    unit
ORDER BY total_observations DESC;

-- Findings:
-- GS has no observations under the three original
-- candidate revenue tags.
--
-- RevenuesNetOfInterestExpense is a potential
-- alternative revenue measure for GS.
--
-- Unit: USD
-- Total observations: 176
-- Earliest period: 2011-12-31
-- Latest period: 2026-09-30
--
-- Brokerage and investment banking revenue
-- represent individual revenue components.
--
-- Decision:
-- Include RevenuesNetOfInterestExpense as an
-- additional candidate for further investigation.
--
-- Limitation:
-- Financial sector revenue may not be directly
-- comparable with conventional sales revenue.
-- Candidate availability does not guarantee
-- complete reporting period coverage.


-- Check 04: Verify GS revenue concept definition
-- Inspection method: src/inspect_sec_data.py
-- Ticker: GS
-- Tag: RevenuesNetOfInterestExpense

-- Findings:
-- The source description confirms that this concept
-- includes recognized revenue, net interest income,
-- and sales and trading gains or losses.
--
-- Sample observations contain both individual
-- quarterly and cumulative year-to-date revenue.
--
-- Decision:
-- Retain RevenuesNetOfInterestExpense as a
-- candidate for GS net revenue.
-- Distinguish reporting durations during transformation.
--
-- Limitation:
-- Comparability with non-financial companies and
-- complete historical coverage require further analysis.

-- Check 05: Verify candidate revenue definitions
-- Inspection method: src/inspect_sec_data.py
-- Ticker: AAPL

-- Findings:
-- Revenues represents a broad revenue concept.
--
-- RevenueFromContractWithCustomerExcludingAssessedTax
-- represents customer contract revenue excluding
-- taxes collected from customers.
--
-- SalesRevenueNet represents net sales revenue
-- and was deprecated on 2018-01-31.
--
-- Identical revenue values were observed under
-- Revenues and SalesRevenueNet for three matching
-- reporting periods in Apple's historical data.
--
-- Apple's fiscal year differs from the calendar year.

-- Decision:
-- Preserve historical observations under deprecated tags.
-- Do not sum alternative revenue tags for the same period.
-- Retain actual reporting start and end dates.

-- Limitation:
-- Matching values for Apple do not establish
-- equivalence across all companies and periods.

-- Check 06: Historical coverage of candidate revenue tags

SELECT
    ticker,
    tag,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period,
    COUNT(*) AS total_observations
FROM raw.sec_facts
WHERE tag IN (
    'Revenues',
    'RevenueFromContractWithCustomerExcludingAssessedTax',
    'SalesRevenueNet',
    'RevenuesNetOfInterestExpense'
)
AND unit = 'USD'
GROUP BY ticker, tag
ORDER BY ticker, earliest_period;

-- Findings:
-- Several companies show historical transitions
-- between revenue tags, including AAPL and AMZN.
--
-- Some companies retain long-term coverage under
-- the Revenues tag, including NFLX, MCD and LLY.
--
-- Multiple candidate tags have overlapping
-- reporting date ranges for several companies.
--
-- RevenuesNetOfInterestExpense is available
-- for both GS and JPM.
--
-- Potential recent revenue coverage gaps:
-- NEE: latest candidate period 2013-09-30.
-- DUK: latest candidate period 2018-03-31.
--
-- Decision:
-- Investigate alternative revenue concepts
-- for NEE and DUK.
-- Compare overlapping revenue observations
-- before defining tag selection rules.
--
-- Limitation:
-- Minimum and maximum reporting dates do not
-- establish continuous historical coverage.

-- Check 07: Discover alternative utility revenue tags

SELECT
    ticker,
    tag,
    label,
    unit,
    COUNT(*) AS total_observations,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM raw.sec_facts
WHERE ticker IN ('NEE', 'DUK')
    AND tag ILIKE '%revenue%'
    AND unit = 'USD'
GROUP BY
    ticker,
    tag,
    label,
    unit
ORDER BY
    ticker,
    latest_period DESC,
    total_observations DESC;

    -- Findings:
-- RegulatedAndUnregulatedOperatingRevenue is
-- available for both DUK and NEE.
--
-- DUK:
-- 170 observations from 2015-12-31 to 2026-03-31.
--
-- NEE:
-- 251 observations from 2009-12-31 to 2026-03-31.
--
-- Both companies have more recent coverage under
-- this tag than under the original candidates.
--
-- DUK also reports customer contract revenue
-- and revenue not from customer contracts.

-- Decision:
-- Shortlist RegulatedAndUnregulatedOperatingRevenue
-- as an additional revenue candidate.
-- Verify its original source definition.

-- Limitation:
-- Historical continuity and equivalence with
-- other revenue concepts are not yet verified.

-- Check 08: Verify utility revenue concept definition
-- Inspection method: src/inspect_sec_data.py
-- Tickers: DUK, NEE
-- Tag: RegulatedAndUnregulatedOperatingRevenue

-- Findings:
-- The source definition confirms that this concept
-- represents total operating revenue recognized
-- during the reporting period.
--
-- Both companies report quarterly, cumulative
-- and annual observations in USD.

-- Decision:
-- Retain RegulatedAndUnregulatedOperatingRevenue
-- as a revenue candidate for DUK and NEE.

-- Limitation:
-- Historical continuity and equivalence with
-- other revenue tags still require verification.

-- Check 09: Compare overlapping revenue observations
-- Within the same financial filing

SELECT
    ticker,
    start_date,
    end_date,
    accession_number,
    filed_date,
    COUNT(DISTINCT tag) AS tag_count,
    COUNT(DISTINCT value) AS distinct_values,
    MIN(value) AS minimum_revenue,
    MAX(value) AS maximum_revenue,
    MAX(value) - MIN(value) AS revenue_difference
FROM raw.sec_facts
WHERE tag IN (
    'Revenues',
    'RevenueFromContractWithCustomerExcludingAssessedTax',
    'SalesRevenueNet',
    'RevenuesNetOfInterestExpense',
    'RegulatedAndUnregulatedOperatingRevenue'
)
AND unit = 'USD'
AND start_date IS NOT NULL
AND form IN ('10-K', '10-Q', '10-K/A', '10-Q/A')
GROUP BY
    ticker,
    start_date,
    end_date,
    accession_number,
    filed_date
HAVING COUNT(DISTINCT tag) > 1
ORDER BY revenue_difference DESC;

-- Finding:
-- Different candidate revenue tags can report different
-- values for the same company, reporting period and filing.

-- Decision:
-- Revenue tags must not be treated as interchangeable
-- or aggregated together without semantic validation.

-- Limitation:
-- Differences alone do not establish which revenue
-- tag correctly represents total reported revenue.

SELECT
    ticker,
    tag,
    label,
    value,
    unit,
    start_date,
    end_date,
    accession_number,
    filed_date
FROM raw.sec_facts
WHERE ticker = 'WMT'
    AND start_date = '2023-02-01'
    AND end_date = '2024-01-31'
    AND accession_number = '0000104169-24-000056'
    AND tag IN (
        'Revenues',
        'RevenueFromContractWithCustomerExcludingAssessedTax',
        'SalesRevenueNet',
        'RevenuesNetOfInterestExpense'
    )
ORDER BY value DESC;

-- Investigate the components of Walmart's total revenue

SELECT
    tag,
    label,
    value,
    unit
FROM raw.sec_facts
WHERE ticker = 'WMT'
    AND start_date = '2023-02-01'
    AND end_date = '2024-01-31'
    AND accession_number = '0000104169-24-000056'
    AND unit = 'USD'
    AND (
        tag ILIKE '%membership%'
        OR tag ILIKE '%revenue%'
        OR tag ILIKE '%otherincome%'
    )
ORDER BY value DESC;

-- Findings:
-- WMT reported the following values for the
-- financial year ending 2024-01-31:
--
-- Revenues: 648125000000 USD
-- Customer contract revenue: 642637000000 USD
-- OtherIncome: 5488000000 USD
--
-- Customer contract revenue + OtherIncome
-- equals the reported Revenues value.

-- Decision:
-- Prefer the Revenues tag for WMT when
-- measuring total reported revenue.
--
-- Do not automatically treat customer contract
-- revenue as equivalent to total revenue.

-- Limitation:
-- The exact composition of OtherIncome has
-- not been verified against the financial statement.
-- This finding should not automatically be
-- generalized to all companies.

-- Check 11: Summarize revenue tag agreement by company

WITH revenue_comparison AS (
    SELECT
        ticker,
        start_date,
        end_date,
        accession_number,
        COUNT(DISTINCT tag) AS tag_count,
        COUNT(DISTINCT value) AS distinct_values,
        MAX(value) - MIN(value) AS revenue_difference
    FROM raw.sec_facts
    WHERE tag IN (
        'Revenues',
        'RevenueFromContractWithCustomerExcludingAssessedTax',
        'SalesRevenueNet',
        'RevenuesNetOfInterestExpense',
        'RegulatedAndUnregulatedOperatingRevenue'
    )
    AND unit = 'USD'
    AND start_date IS NOT NULL
    AND form IN ('10-K', '10-Q', '10-K/A', '10-Q/A')
    GROUP BY
        ticker,
        start_date,
        end_date,
        accession_number
    HAVING COUNT(DISTINCT tag) > 1
)

SELECT
    ticker,
    COUNT(*) AS overlapping_groups,
    COUNT(*) FILTER (
        WHERE distinct_values = 1
    ) AS matching_groups,
    COUNT(*) FILTER (
        WHERE distinct_values > 1
    ) AS differing_groups,
    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE distinct_values > 1
        ) / COUNT(*), 2
    ) AS difference_percentage,
    MAX(revenue_difference) AS maximum_difference
FROM revenue_comparison
GROUP BY ticker
ORDER BY difference_percentage DESC;

-- Findings:
-- 25 companies have overlapping candidate revenue
-- observations within the same filing and period.
--
-- 10 companies have differing values in all groups.
-- 5 companies have a mixture of matching and
-- differing values.
-- 10 companies have matching values in all groups.
--
-- Revenue tag equivalence varies by company.

-- Decision:
-- Use company-specific revenue mapping rules.
-- Consider concept meaning and historical coverage
-- when selecting revenue tags.

-- Limitations:
-- Matching values do not prove semantic equivalence.
-- Differing values do not necessarily indicate errors.
-- Companies without overlapping tags are excluded.
-- Reporting periods may repeat across filings.

-- Check 12: Annual coverage of candidate revenue tags

SELECT
    ticker,
    tag,
    COUNT(DISTINCT end_date) AS annual_periods,
    MIN(end_date) AS earliest_annual_period,
    MAX(end_date) AS latest_annual_period
FROM raw.sec_facts
WHERE tag IN (
    'Revenues',
    'RevenueFromContractWithCustomerExcludingAssessedTax',
    'SalesRevenueNet',
    'RevenuesNetOfInterestExpense',
    'RegulatedAndUnregulatedOperatingRevenue'
)
AND unit = 'USD'
AND form IN ('10-K', '10-K/A')
AND start_date IS NOT NULL
AND end_date - start_date BETWEEN 350 AND 380
GROUP BY ticker, tag
ORDER BY ticker, latest_annual_period DESC;

-- Findings:
-- All 50 companies have annual revenue observations
-- under at least one of the five candidate tags.
--
-- Some companies maintain consistent revenue tags,
-- while others change tags over time.
--
-- Industry-specific revenue tags improve coverage
-- for financial institutions and utility companies.
--
-- Annual period counts indicate potential gaps
-- and alternative fiscal reporting dates.

-- Decision:
-- Support company-specific revenue tag priorities
-- and historical tag transitions.
--
-- Preserve actual reporting period dates.

-- Limitations:
-- Earliest and latest dates do not guarantee
-- continuous annual coverage.
--
-- Distinct end dates do not necessarily represent
-- distinct fiscal years.
--
-- The 350-380 day duration filter may exclude
-- legitimate non-standard fiscal years.