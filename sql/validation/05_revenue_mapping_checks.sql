-- Check 01: Annual revenue mapping coverage

SELECT
    m.ticker,
    COUNT(DISTINCT f.end_date) AS annual_periods,
    MIN(f.end_date) AS earliest_period,
    MAX(f.end_date) AS latest_period
FROM config.revenue_mapping m
LEFT JOIN raw.sec_facts f
    ON m.ticker = f.ticker
    AND m.source_tag = f.tag
    AND m.unit = f.unit
    AND f.form IN ('10-K', '10-K/A')
    AND f.start_date IS NOT NULL
    AND f.end_date - f.start_date BETWEEN 350 AND 380
WHERE m.metric = 'revenue'
GROUP BY m.ticker
ORDER BY m.ticker;

-- Findings:
-- All 50 companies have matching annual revenue
-- observations under the configured mapping rules.
--
-- Historical tag alternatives improve available
-- revenue coverage for several companies.
--
-- Annual historical coverage varies by company.

-- Decision:
-- Retain all available historical observations.
-- Do not impose a fixed common starting year
-- at the transformation layer.

-- Limitations:
-- This check validates candidate coverage only.
-- Tag priorities and filing versions have not
-- yet been resolved.
-- Distinct end dates may not represent distinct
-- fiscal years.
-- Historical tag equivalence is not fully verified.


-- Check 02: Identify mapping rules without annual observations

SELECT
    m.ticker,
    m.source_tag,
    m.priority,
    COUNT(f.ticker) AS matching_observations
FROM config.revenue_mapping m
LEFT JOIN raw.sec_facts f
    ON m.ticker = f.ticker
    AND m.source_tag = f.tag
    AND m.unit = f.unit
    AND f.form IN ('10-K', '10-K/A')
    AND f.start_date IS NOT NULL
    AND f.end_date - f.start_date BETWEEN 350 AND 380
WHERE m.metric = 'revenue'
GROUP BY
    m.ticker,
    m.source_tag,
    m.priority
HAVING COUNT(f.ticker) = 0
ORDER BY m.ticker, m.priority;

-- Findings:
-- No mapping rules without matching annual
-- revenue observations were identified.
-- All 79 configured mapping rules have matches.

-- Decision:
-- Retain all mapping rules as candidates
-- for the transformation stage.

-- Limitation:
-- Matching observations do not guarantee
-- financial equivalence between source tags.

-- Check 03: Identify potential gaps in annual revenue coverage

WITH annual_periods AS (
    SELECT DISTINCT
        f.ticker,
        f.end_date
    FROM raw.sec_facts f
    JOIN config.revenue_mapping m
        ON f.ticker = m.ticker
        AND f.tag = m.source_tag
        AND f.unit = m.unit
    WHERE m.metric = 'revenue'
        AND f.form IN ('10-K', '10-K/A')
        AND f.start_date IS NOT NULL
        AND f.end_date - f.start_date BETWEEN 350 AND 380
),
previous_periods AS (
    SELECT
        ticker,
        end_date,
        LAG(end_date) OVER (
            PARTITION BY ticker
            ORDER BY end_date
        ) AS previous_end_date
    FROM annual_periods
)
SELECT
    ticker,
    previous_end_date,
    end_date,
    end_date - previous_end_date AS gap_days
FROM previous_periods
WHERE end_date - previous_end_date > 380
ORDER BY ticker, end_date;

-- Findings:
-- Four companies have potential internal gaps
-- in mapped annual revenue coverage:
-- MA: 2015
-- MRK: 2011-2015
-- NVDA: 2019
-- ORCL: 2020

-- Decision:
-- Verify consecutive annual periods before
-- calculating year-over-year revenue growth.
-- Do not automatically impute missing revenue.

-- Limitation:
-- These gaps indicate missing mapped observations,
-- not necessarily missing source financial data.
-- The exact causes require further investigation.

-- Check 04: Search for alternative annual revenue tags
-- within the identified coverage gaps

SELECT
    ticker,
    tag,
    COUNT(DISTINCT end_date) AS annual_periods,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM raw.sec_facts
WHERE tag ILIKE '%revenue%'
    AND unit = 'USD'
    AND form IN ('10-K', '10-K/A')
    AND start_date IS NOT NULL
    AND end_date - start_date BETWEEN 350 AND 380
    AND (
        (ticker = 'MA'
            AND EXTRACT(YEAR FROM end_date) = 2015)
        OR
        (ticker = 'MRK'
            AND EXTRACT(YEAR FROM end_date)
                BETWEEN 2011 AND 2015)
        OR
        (ticker = 'NVDA'
            AND EXTRACT(YEAR FROM end_date) = 2019)
        OR
        (ticker = 'ORCL'
            AND EXTRACT(YEAR FROM end_date) = 2020)
    )
GROUP BY ticker, tag
ORDER BY ticker, annual_periods DESC, tag;

-- Findings:
-- Alternative revenue tags were identified for
-- all four companies with annual coverage gaps.
--
-- MA: SalesRevenueNet
-- MRK: SalesRevenueGoodsNet
-- NVDA: RevenueFromContractWithCustomerExcludingAssessedTax
-- ORCL: RevenueFromContractWithCustomerExcludingAssessedTax
--
-- These candidates potentially cover all eight
-- missing annual periods.

-- Decision:
-- Exclude component-level and pro forma revenue
-- tags from standalone total revenue mapping.
-- Verify candidate tags before updating the mapping.

-- Limitation:
-- Candidate availability does not establish
-- financial equivalence with total revenue.

-- Check 05: Compare alternative revenue tags
-- against the existing revenue concept

WITH candidates AS (
    SELECT *
    FROM (VALUES
        ('MA', 'SalesRevenueNet'),
        ('MRK', 'SalesRevenueGoodsNet'),
        ('NVDA', 'RevenueFromContractWithCustomerExcludingAssessedTax'),
        ('ORCL', 'RevenueFromContractWithCustomerExcludingAssessedTax')
    ) AS c(ticker, source_tag)
)
SELECT DISTINCT
    a.ticker,
    a.tag AS alternative_tag,
    a.end_date,
    a.filed_date,
    a.value AS alternative_revenue,
    r.value AS existing_revenue,
    a.value - r.value AS difference
FROM candidates c
JOIN raw.sec_facts a
    ON a.ticker = c.ticker
    AND a.tag = c.source_tag
JOIN raw.sec_facts r
    ON a.ticker = r.ticker
    AND a.start_date = r.start_date
    AND a.end_date = r.end_date
    AND a.accession_number = r.accession_number
    AND a.unit = r.unit
    AND r.tag = 'Revenues'
WHERE a.unit = 'USD'
    AND a.form IN ('10-K', '10-K/A')
    AND a.end_date - a.start_date BETWEEN 350 AND 380
ORDER BY a.ticker, a.end_date, a.filed_date;

-- Findings:
-- NVDA: 3 matching comparisons with zero differences.
-- ORCL: 15 matching comparisons with zero differences.
-- MA and MRK: No matching same-filing comparisons.

-- Decision:
-- NVDA and ORCL alternative tags are supported
-- as potential fallback revenue concepts.
-- MA and MRK require further verification.

-- Limitation:
-- Matching values in overlapping periods do not
-- guarantee equivalence in every historical period.
-- No matching comparisons do not indicate
-- that an alternative tag is incorrect.

-- Check 06: Retrieve candidate revenue values
-- for missing annual periods

SELECT
    ticker,
    tag,
    label,
    start_date,
    end_date,
    value,
    filed_date,
    accession_number
FROM raw.sec_facts
WHERE unit = 'USD'
    AND form IN ('10-K', '10-K/A')
    AND end_date - start_date BETWEEN 350 AND 380
    AND (
        (ticker = 'MA'
            AND tag = 'SalesRevenueNet'
            AND EXTRACT(YEAR FROM end_date) = 2015)
        OR
        (ticker = 'MRK'
            AND tag = 'SalesRevenueGoodsNet'
            AND EXTRACT(YEAR FROM end_date)
                BETWEEN 2011 AND 2015)
        OR
        (ticker = 'NVDA'
            AND tag = 'RevenueFromContractWithCustomerExcludingAssessedTax'
            AND EXTRACT(YEAR FROM end_date) = 2019)
        OR
        (ticker = 'ORCL'
            AND tag = 'RevenueFromContractWithCustomerExcludingAssessedTax'
            AND EXTRACT(YEAR FROM end_date) = 2020)
    )
ORDER BY ticker, end_date, filed_date;

-- Findings:
-- Retrieved 24 observations covering 8 distinct
-- annual reporting periods.
-- Each period has consistent values across
-- three separate filings.
--
-- All eight candidate values match the
-- published consolidated financial statements.

-- Decision:
-- Approve the four alternative revenue tags
-- for the verified historical periods.
-- Retain original source tags and filing metadata.
-- Do not sum repeated filing observations.

-- Limitation:
-- Verification applies to the eight investigated
-- periods, not every observation under these tags.

-- Verification sources:
-- Mastercard 2015 Annual Report
-- Merck 2013 and 2015 Form 10-K
-- NVIDIA 2019 Form 10-K
-- Oracle 2020 Form 10-K

-- CHECK 07: Validate date-restricted revenue mappings
-- Purpose: Confirm that the newly added mapping rules
-- recover the missing annual revenue periods.

SELECT
    m.ticker,
    m.source_tag,
    m.valid_from,
    m.valid_to,
    COUNT(DISTINCT f.end_date) AS recovered_periods,
    MIN(f.end_date) AS earliest_period,
    MAX(f.end_date) AS latest_period
FROM config.revenue_mapping m
LEFT JOIN raw.sec_facts f
    ON m.ticker = f.ticker
    AND m.source_tag = f.tag
    AND m.unit = f.unit
    AND f.form IN ('10-K', '10-K/A')
    AND f.end_date - f.start_date BETWEEN 350 AND 380
    AND (m.valid_from IS NULL OR f.end_date >= m.valid_from)
    AND (m.valid_to IS NULL OR f.end_date <= m.valid_to)
WHERE m.valid_from IS NOT NULL
   OR m.valid_to IS NOT NULL
GROUP BY
    m.ticker,
    m.source_tag,
    m.valid_from,
    m.valid_to
ORDER BY m.ticker;


-- Findings:
-- No internal annual revenue gaps exceeding 380 days
-- were identified after updating the mapping configuration.
-- All eight previously missing annual periods are now covered.

-- Decision:
-- Retain the updated 83 revenue mapping rules
-- covering 50 companies and 6 SEC revenue tags.
-- Apply mapping priorities and date restrictions
-- during financial data transformation.

-- Limitation:
-- Continuous candidate coverage does not guarantee
-- complete historical coverage or financial accuracy.
-- Repeated filing observations still require deduplication.