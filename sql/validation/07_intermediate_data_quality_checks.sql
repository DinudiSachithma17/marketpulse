-- Check 01: Verify annual revenue record count
-- and company coverage.

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT ticker) AS total_companies,
    MIN(end_date) AS earliest_period,
    MAX(end_date) AS latest_period
FROM staging.int_annual_revenue;

-- Findings:
-- Total annual revenue records: 878
-- Total companies: 50
-- Earliest reporting period end: 2007-09-29
-- Latest reporting period end: 2026-10-03
-- All 50 selected companies are represented.

-- Conclusion:
-- The annual revenue transformation achieves
-- 100% company-level coverage.

-- Limitation:
-- Company-level coverage does not guarantee complete
-- historical coverage or financial value accuracy.


-- Check 02: Verify that there is only one
-- revenue record per company and reporting end date.

SELECT
    ticker,
    end_date,
    COUNT(*) AS record_count
FROM staging.int_annual_revenue
GROUP BY ticker, end_date
HAVING COUNT(*) > 1;

-- Findings:
-- No duplicate ticker and end_date combinations found.

-- Conclusion:
-- The intended model grain is satisfied:
-- One record per company per annual reporting end date.

-- Limitation:
-- Different end dates may still represent the same fiscal year.

-- Check 03: Identify unusual gaps between
-- consecutive annual reporting end dates.

WITH period_gaps AS (

    SELECT
        ticker,
        end_date,
        LAG(end_date) OVER (
            PARTITION BY ticker
            ORDER BY end_date
        ) AS previous_end_date

    FROM staging.int_annual_revenue

)

SELECT
    ticker,
    previous_end_date,
    end_date,
    end_date - previous_end_date AS gap_days
FROM period_gaps
WHERE end_date - previous_end_date NOT BETWEEN 350 AND 380
ORDER BY ticker, end_date;


-- Findings:
-- Two unusual reporting period gaps were identified for DE.
-- Both gaps are one day.
-- No gaps greater than 380 days were detected.

-- Potential issue:
-- Different reporting end dates may represent
-- the same fiscal year.

-- Decision:
-- Investigate the underlying financial observations
-- before applying any deduplication rules.

-- Post-correction findings:
-- No annual period gaps outside 350-380 days remain.
-- Both one-day gaps identified for DE are resolved.

-- Decision:
-- Retain the fiscal period override configuration.
-- Proceed with the remaining financial metrics.

-- Limitation:
-- Period continuity does not guarantee complete
-- historical coverage or financial accuracy.


-- Check 04: Investigate alternative annual reporting
-- end dates identified for Deere & Company.

SELECT
    ticker,
    start_date,
    end_date,
    revenue,
    source_tag,
    period_duration_days,
    filed_date,
    accession_number,
    form,
    mapping_priority
FROM staging.int_annual_revenue
WHERE ticker = 'DE'
    AND EXTRACT(YEAR FROM end_date) IN (2015, 2016)
ORDER BY end_date;

-- Findings:
-- DE has two annual revenue observations with
-- different reporting end dates for both 2015 and 2016.
-- Revenue values match within each year.
-- All four observations use the same source tag
-- and mapping priority.
-- Observations originate from different SEC filings.

-- Potential issue:
-- Alternative reporting dates may cause the same
-- fiscal year's revenue to appear more than once.

-- Decision:
-- Investigate original filing observations before
-- selecting canonical reporting dates.



-- Check 05: Investigate original annual revenue
-- reporting dates for Deere & Company.

SELECT
    ticker,
    start_date,
    end_date,
    value AS revenue,
    filed_date,
    fiscal_year,
    fiscal_period,
    accession_number,
    frame
FROM staging.stg_sec_facts
WHERE ticker = 'DE'
    AND tag = 'Revenues'
    AND unit = 'USD'
    AND form IN ('10-K', '10-K/A')
    AND period_duration_days BETWEEN 350 AND 380
    AND EXTRACT(YEAR FROM end_date) IN (2015, 2016)
ORDER BY
    EXTRACT(YEAR FROM end_date),
    filed_date,
    end_date;


    -- Findings:
-- DE uses a 52/53-week fiscal calendar.
-- Earlier financial statements used October 31
-- for presentation convenience.
-- Later filings use actual fiscal year-end dates.
-- Revenue values remain consistent across these dates.

-- Verified actual fiscal year ends:
-- FY2015: 2015-11-01
-- FY2016: 2016-10-30

-- Source:
-- Deere 2016 Form 10-K, Note 1, Fiscal Year.
-- https://www.sec.gov/Archives/edgar/data/315189/000104746916017244/R8.htm

-- Decision:
-- Standardize alternative reporting dates to
-- verified actual fiscal year-end dates.
-- Preserve original SEC observations.

-- Check 06: Validate fiscal period standardization
-- for Deere & Company.

SELECT
    ticker,
    start_date,
    reported_end_date,
    end_date,
    revenue,
    filed_date
FROM staging.int_annual_revenue
WHERE ticker = 'DE'
    AND EXTRACT(YEAR FROM end_date) IN (2015, 2016)


-- Findings:
-- Both DE fiscal periods now contain one record each.
-- Standardized end dates match actual fiscal year ends.
-- Original revenue values remain unchanged.
-- Total annual revenue records reduced from 878 to 876.

-- Decision:
-- Retain configuration-driven fiscal period standardization.
-- Preserve source-reported dates for traceability.

-- Limitation:
-- Correction rules address only the identified fiscal
-- period inconsistencies.
-- Latest filing selection does not represent
-- point-in-time financial information.