-- Check 01: Identify future-dated financial observations

SELECT
    ticker,
    tag,
    label,
    value,
    start_date,
    end_date,
    filed_date,
    form
FROM raw.sec_facts
WHERE end_date > CURRENT_DATE
ORDER BY end_date DESC;

-- Validation findings:
-- Company: ORCL
-- Tag: RestructuringAndRelatedCostExpectedCost
-- Value: 1097000000 USD
-- Start date: 1900-01-01
-- End date: 2199-12-31
-- Accession number: 0001193125-10-219697
--
-- Investigation:
-- Verified the observation against the original SEC JSON.
-- The concept represents expected restructuring costs.
-- The unusual dates exist in the source data.
-- Possible placeholder dates, but the cause is unconfirmed.
--
-- Decision:
-- Retain the original observation in the raw layer.
-- Do not use it as a historical actual expense observation.

-- Check 02: Missing value profiling

SELECT
    COUNT(*) AS total_records,
    COUNT(*) - COUNT(ticker) AS missing_ticker,
    COUNT(*) - COUNT(cik) AS missing_cik,
    COUNT(*) - COUNT(company_name) AS missing_company_name,
    COUNT(*) - COUNT(taxonomy) AS missing_taxonomy,
    COUNT(*) - COUNT(tag) AS missing_tag,
    COUNT(*) - COUNT(label) AS missing_label,
    COUNT(*) - COUNT(unit) AS missing_unit,
    COUNT(*) - COUNT(value) AS missing_value,
    COUNT(*) - COUNT(start_date) AS missing_start_date,
    COUNT(*) - COUNT(end_date) AS missing_end_date,
    COUNT(*) - COUNT(accession_number) AS missing_accession,
    COUNT(*) - COUNT(fiscal_year) AS missing_fiscal_year,
    COUNT(*) - COUNT(fiscal_period) AS missing_fiscal_period,
    COUNT(*) - COUNT(form) AS missing_form,
    COUNT(*) - COUNT(filed_date) AS missing_filed_date,
    COUNT(*) - COUNT(frame) AS missing_frame
FROM raw.sec_facts;

-- Check 03: Investigate missing financial concept labels

SELECT
    tag,
    COUNT(*) AS missing_label_count,
    COUNT(DISTINCT ticker) AS affected_companies
FROM raw.sec_facts
WHERE label IS NULL
GROUP BY tag
ORDER BY missing_label_count DESC;

-- Check 04: Investigate label availability
-- for financial concepts with missing labels

SELECT
    tag,
    COUNT(*) AS total_observations,
    COUNT(label) AS available_labels,
    COUNT(*) - COUNT(label) AS missing_labels,
    COUNT(DISTINCT label) AS distinct_labels
FROM raw.sec_facts
GROUP BY tag
HAVING COUNT(*) - COUNT(label) > 0
ORDER BY missing_labels DESC;

-- Check 05: Identify companies affected by missing labels
-- for the most affected financial concept

SELECT
    ticker,
    COUNT(*) AS missing_label_count
FROM raw.sec_facts
WHERE tag = 'InterestExpenseNonoperating'
    AND label IS NULL
GROUP BY ticker
ORDER BY missing_label_count DESC;

-- Check 06: Missing fiscal metadata by filing type

SELECT
    form,
    COUNT(*) AS total_observations,
    COUNT(*) - COUNT(fiscal_year) AS missing_fiscal_year,
    COUNT(*) - COUNT(fiscal_period) AS missing_fiscal_period
FROM raw.sec_facts
GROUP BY form
ORDER BY missing_fiscal_period DESC;

-- Validation findings:
-- Missing fiscal year: 11645 observations.
-- Missing fiscal period: 13370 observations.
--
-- Missing fiscal metadata is concentrated in
-- 8-K, DEF 14A, PRE 14A, DEF 14C and PRE 14C filings.
--
-- No missing fiscal metadata was identified in
-- 10-K, 10-K/A, 10-Q or 10-Q/A filings.
--
-- Possible explanation:
-- Other filing types may not require the same
-- fiscal reporting context as periodic reports.
-- Source-level cause has not been verified.
--
-- Decision:
-- Preserve all observations in the raw layer.
-- Prioritize periodic financial reports during
-- financial metric transformation.
-- Do not impute missing fiscal metadata.

-- Check 07: Investigate missing start dates
-- by financial concept

SELECT
    tag,
    COUNT(*) AS total_observations,
    COUNT(start_date) AS available_start_dates,
    COUNT(*) - COUNT(start_date) AS missing_start_dates,
    ROUND(
        100.0 * (COUNT(*) - COUNT(start_date))
        / COUNT(*), 2
    ) AS missing_percentage
FROM raw.sec_facts
GROUP BY tag
HAVING COUNT(*) - COUNT(start_date) > 0
ORDER BY missing_start_dates DESC;


-- Check 08: Identify financial concepts with
-- mixed start-date availability

SELECT
    tag,
    COUNT(*) AS total_observations,
    COUNT(start_date) AS available_start_dates,
    COUNT(*) - COUNT(start_date) AS missing_start_dates,
    ROUND(
        100.0 * (COUNT(*) - COUNT(start_date))
        / COUNT(*), 2
    ) AS missing_percentage
FROM raw.sec_facts
GROUP BY tag
HAVING COUNT(start_date) > 0
   AND COUNT(start_date) < COUNT(*)
ORDER BY missing_start_dates DESC;

-- Check 09: Investigate net income with missing start date

SELECT
    ticker,
    tag,
    label,
    value,
    unit,
    start_date,
    end_date,
    fiscal_year,
    fiscal_period,
    form,
    filed_date,
    accession_number,
    frame
FROM raw.sec_facts
WHERE tag = 'NetIncomeLoss'
    AND start_date IS NULL;


    -- Check 10: Compare Goldman Sachs net income observations

SELECT
    ticker,
    value,
    unit,
    start_date,
    end_date,
    fiscal_year,
    fiscal_period,
    form,
    filed_date,
    accession_number,
    frame
FROM raw.sec_facts
WHERE ticker = 'GS'
    AND tag = 'NetIncomeLoss'
    AND end_date = '2008-12-31'
ORDER BY filed_date, start_date;

-- Validation findings:
-- 151 financial concepts have mixed start-date availability.
-- NetIncomeLoss has 12758 observations.
-- Only one NetIncomeLoss observation has a missing start date.

-- Affected observation:
-- Company: GS
-- Tag: NetIncomeLoss
-- Value: -780000000 USD
-- End date: 2008-12-31
-- Frame: CY2008Q4I
-- Accession number: 0000950123-11-020067

-- Investigation:
-- No alternative observation was found for the same
-- company, tag and end date.
-- Verified the observation against the original SEC JSON.
-- The start field is absent in the source observation.

-- Conclusion:
-- The missing start date was not introduced by
-- the extraction or loading process.
-- The intended reporting duration remains unknown.

-- Decision:
-- Preserve the observation in the raw layer.
-- Do not impute the missing start date.
-- Exclude from duration-based net income calculations
-- during transformation.

-- Check 11: Identify invalid financial reporting date ranges

SELECT
    ticker,
    tag,
    label,
    value,
    start_date,
    end_date,
    form,
    filed_date,
    accession_number
FROM raw.sec_facts
WHERE start_date IS NOT NULL
    AND start_date > end_date
ORDER BY ticker, tag;

-- Validation findings:
-- No observations have a start date later than the end date.
-- Date order validation passed.

-- Check 12: Profile financial reporting period durations

SELECT
    ticker,
    tag,
    label,
    value,
    start_date,
    end_date,
    end_date - start_date + 1 AS duration_days,
    form,
    filed_date
FROM raw.sec_facts
WHERE start_date IS NOT NULL
ORDER BY duration_days DESC
LIMIT 30;

-- Validation findings:
-- The longest reporting duration is 109573 days,
-- associated with the previously investigated ORCL observation.

-- Other long-duration observations include treasury stock
-- acquisitions, restructuring costs, share-based compensation
-- and cash flow disclosures.

-- Repeated reporting periods and financial values
-- were also identified across different filings.

-- Possible explanation:
-- Some financial concepts represent cumulative
-- or multi-year financial activities.

-- Decision:
-- Do not classify all multi-year observations as invalid.
-- Preserve original observations in the raw layer.
-- Apply metric-specific duration rules during transformation.

-- Check 13: Identify observations ending after the filing date

SELECT
    ticker,
    tag,
    label,
    value,
    start_date,
    end_date,
    filed_date,
    end_date - filed_date AS days_after_filing,
    form
FROM raw.sec_facts
WHERE end_date > filed_date
ORDER BY days_after_filing DESC
LIMIT 30;

-- Validation findings:
-- Observations with end dates later than their filing
-- dates were identified.

-- The 30 largest exceptions include expected expenses,
-- future debt maturities, lease payments and financial
-- assumptions.

-- The previously investigated ORCL observation
-- remains the most extreme exception.

-- Possible explanation:
-- Financial filings may contain forward-looking
-- estimates and future contractual obligations.

-- Decision:
-- Do not automatically classify these observations
-- as invalid.
-- Preserve all observations in the raw layer.
-- Distinguish historical actuals from future estimates
-- during transformation.
-- Consider filing dates when aligning financial
-- observations with historical stock prices.

-- Check 14: Identify exact duplicate observations

SELECT
    ticker,
    cik,
    company_name,
    taxonomy,
    tag,
    label,
    unit,
    value,
    start_date,
    end_date,
    accession_number,
    fiscal_year,
    fiscal_period,
    form,
    filed_date,
    frame,
    COUNT(*) AS occurrence_count
FROM raw.sec_facts
GROUP BY
    ticker,
    cik,
    company_name,
    taxonomy,
    tag,
    label,
    unit,
    value,
    start_date,
    end_date,
    accession_number,
    fiscal_year,
    fiscal_period,
    form,
    filed_date,
    frame
HAVING COUNT(*) > 1
ORDER BY occurrence_count DESC
LIMIT 30;

-- Validation findings:
-- No exact duplicate observations were identified
-- across all 16 columns.
-- Exact duplicate validation passed.

-- Repeated financial disclosures across different
-- filings require separate investigation.

-- Check 15: Identify repeated financial observations
-- across different filings

SELECT
    ticker,
    taxonomy,
    tag,
    unit,
    start_date,
    end_date,
    value,
    COUNT(*) AS observation_count,
    COUNT(DISTINCT accession_number) AS filing_count,
    MIN(filed_date) AS earliest_filing,
    MAX(filed_date) AS latest_filing
FROM raw.sec_facts
GROUP BY
    ticker,
    taxonomy,
    tag,
    unit,
    start_date,
    end_date,
    value
HAVING COUNT(DISTINCT accession_number) > 1
ORDER BY filing_count DESC
LIMIT 30;

-- Validation findings:
-- Repeated financial observations were identified
-- across different SEC filings.

-- Some matching observations appear in 19
-- distinct filings within the inspected results.

-- Example:
-- Company: GE
-- Tag: StockholdersEquity
-- End date: 2014-12-31
-- Value: 128159000000 USD
-- Distinct filings: 14

-- Risk:
-- Direct aggregation of repeated observations
-- may cause double counting.

-- Decision:
-- Preserve all filing versions in the raw layer.
-- Apply observation selection rules during
-- transformation according to the analytical grain.

-- Check 16: Identify conflicting financial values
-- across different filings

SELECT
    ticker,
    taxonomy,
    tag,
    unit,
    start_date,
    end_date,
    COUNT(*) AS observation_count,
    COUNT(DISTINCT accession_number) AS filing_count,
    COUNT(DISTINCT value) AS distinct_values,
    MIN(value) AS minimum_value,
    MAX(value) AS maximum_value,
    MIN(filed_date) AS earliest_filing,
    MAX(filed_date) AS latest_filing
FROM raw.sec_facts
GROUP BY
    ticker,
    taxonomy,
    tag,
    unit,
    start_date,
    end_date
HAVING COUNT(DISTINCT value) > 1
    AND COUNT(DISTINCT accession_number) > 1
ORDER BY distinct_values DESC, filing_count DESC
LIMIT 30;

-- Check 17: Investigate changes in GE historical revenue

SELECT
    ticker,
    tag,
    value,
    ROUND(value / 1000000000.0, 3) AS revenue_billions,
    start_date,
    end_date,
    fiscal_year,
    fiscal_period,
    form,
    filed_date,
    accession_number,
    frame
FROM raw.sec_facts
WHERE ticker = 'GE'
    AND taxonomy = 'us-gaap'
    AND tag = 'Revenues'
    AND unit = 'USD'
    AND start_date = '2011-01-01'
    AND end_date = '2011-12-31'
ORDER BY filed_date, accession_number;

-- Validation findings:
-- Different financial values were identified for
-- identical financial concepts and reporting periods
-- across multiple SEC filings.

-- GE accounts for 29 of the top 30 conflicting
-- observation groups returned by Check 16.

-- Investigated example:
-- Company: GE
-- Tag: Revenues
-- Reporting period: 2011-01-01 to 2011-12-31
-- Total observations: 8
-- Distinct values: 6
-- Earliest reported value: 147300000000 USD
-- Latest reported value: 110062000000 USD
-- Difference: 37238000000 USD

-- Possible explanations:
-- Changes in financial presentation, discontinued
-- operations, accounting adjustments or restatements.
-- Exact cause has not been verified.

-- Decision:
-- Preserve all financial reporting versions.
-- Do not automatically classify changed values as errors.
-- Apply point-in-time selection rules where appropriate
-- during transformation to avoid look-ahead bias.

-- Check 18: Profile financial measurement units

SELECT
    unit,
    COUNT(*) AS total_observations,
    COUNT(DISTINCT tag) AS financial_concepts,
    COUNT(DISTINCT ticker) AS affected_companies
FROM raw.sec_facts
GROUP BY unit
ORDER BY total_observations DESC;

-- Check 18: Profile financial measurement units

SELECT
    unit,
    COUNT(*) AS total_observations,
    COUNT(DISTINCT tag) AS financial_concepts,
    COUNT(DISTINCT ticker) AS affected_companies
FROM raw.sec_facts
GROUP BY unit
ORDER BY total_observations DESC;

-- Validation findings:
-- USD is the dominant measurement unit.
-- USD, shares, USD/shares and pure account for
-- approximately 99.74% of all observations.

-- Multiple currencies and industry-specific
-- measurement units were identified.

-- Potential standardization issues:
-- Case variations: Employee, employee
-- Naming variations: segment, segments
-- Possible spelling inconsistency: segement

-- Risks:
-- Incorrect aggregation of incompatible units.
-- Incomplete filtering due to naming variations.

-- Decision:
-- Preserve original measurement units in the raw layer.
-- Validate units according to financial concept.
-- Standardize equivalent units only after verifying
-- their semantic meaning.

-- Check 19: Identify financial concepts
-- with multiple measurement units

SELECT
    taxonomy,
    tag,
    COUNT(*) AS total_observations,
    COUNT(DISTINCT unit) AS distinct_units,
    STRING_AGG(DISTINCT unit, ', ' ORDER BY unit) AS units,
    COUNT(DISTINCT ticker) AS affected_companies
FROM raw.sec_facts
GROUP BY taxonomy, tag
HAVING COUNT(DISTINCT unit) > 1
ORDER BY distinct_units DESC, total_observations DESC
LIMIT 30;

-- Validation findings:
-- Multiple measurement units were identified
-- for individual financial concepts.

-- NumberOfReportableSegments contains 19 distinct units.
-- NumberOfOperatingSegments contains 13 distinct units.

-- Identified patterns:
-- 1. Potentially equivalent unit naming variations.
-- 2. Legitimate differences in currency measurements.
-- 3. Potentially inappropriate measurement units.

-- Example:
-- NumberOfReportableSegments includes USD,
-- although the concept represents a count.

-- Decision:
-- Do not automatically standardize all units.
-- Define concept-specific unit validation rules.
-- Preserve original observations in the raw layer.

-- Check 20: Investigate unexpected measurement units

SELECT
    ticker,
    tag,
    label,
    value,
    unit,
    start_date,
    end_date,
    form,
    filed_date,
    accession_number
FROM raw.sec_facts
WHERE tag = 'NumberOfReportableSegments'
    AND unit = 'USD'
ORDER BY ticker, filed_date;

-- Validation findings:
-- Company: DE (Deere & Company)
-- Tag: NumberOfReportableSegments
-- Four observations use USD as the measurement unit.
-- All four observations contain the value 4.

-- Source investigation:
-- Original SEC JSON contains five observations.
-- One observation uses the unit segment.
-- Four observations use the unit USD.
-- The concept description confirms that the
-- financial concept represents a segment count.

-- Conclusion:
-- The unit inconsistency exists in the source data.
-- It was not introduced by our extraction or loading.
-- The underlying source-level cause remains unverified.

-- Decision:
-- Preserve original observations in the raw layer.
-- Apply concept-specific unit validation during
-- transformation.
-- Do not automatically replace USD with segment.