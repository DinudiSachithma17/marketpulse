-- Check 01: Profile standard balance sheet tags.

SELECT
    tag,
    COUNT(*) AS total_observations,
    COUNT(DISTINCT ticker) AS company_count,
    COUNT(*) FILTER (
        WHERE start_date IS NULL
    ) AS instant_observations
FROM staging.stg_sec_facts
WHERE tag IN (
    'Assets',
    'Liabilities',
    'StockholdersEquity',
    'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest',
    'LiabilitiesAndStockholdersEquity'
)
    AND unit = 'USD'
GROUP BY tag
ORDER BY company_count DESC, tag;

-- Findings:
-- All five selected balance sheet tags contain
-- exclusively instant observations.
-- Assets and LiabilitiesAndStockholdersEquity
-- cover all 50 companies.
-- Liabilities covers only 35 companies.
-- StockholdersEquity covers 48 companies.
-- Equity including noncontrolling interests
-- covers 38 companies.

-- Decision:
-- Retain all five tags for further analysis.
-- Investigate annual reporting period coverage
-- and potential accounting equation fallbacks.

-- Limitation:
-- Overall tag coverage does not establish
-- annual fiscal year-end coverage.
-- Parent equity and total equity must not
-- be treated as automatically interchangeable.


-- Check 02: Profile balance sheet tag coverage
-- against established annual financial periods.

WITH annual_periods AS (
    SELECT ticker, end_date
    FROM staging.int_annual_revenue

    UNION

    SELECT ticker, end_date
    FROM staging.int_annual_net_income
),

balance_sheet_facts AS (
    SELECT
        f.ticker,
        COALESCE(
            o.canonical_end_date::date,
            f.end_date
        ) AS end_date,
        f.tag
    FROM staging.stg_sec_facts f
    LEFT JOIN staging.fiscal_period_overrides o
        ON f.ticker = o.ticker
        AND f.end_date = o.reported_end_date::date
    WHERE f.tag IN (
        'Assets',
        'Liabilities',
        'StockholdersEquity',
        'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest',
        'LiabilitiesAndStockholdersEquity'
    )
        AND f.unit = 'USD'
        AND f.start_date IS NULL
        AND f.form IN ('10-K', '10-K/A')
        AND f.end_date <= f.filed_date
)

SELECT
    b.tag,
    COUNT(DISTINCT b.ticker) AS company_count,
    COUNT(DISTINCT (b.ticker, b.end_date))
        AS annual_period_count,
    ROUND(
        100.0 *
        COUNT(DISTINCT (b.ticker, b.end_date))
        / (SELECT COUNT(*) FROM annual_periods),
        2
    ) AS coverage_pct
FROM balance_sheet_facts b
INNER JOIN annual_periods p
    ON b.ticker = p.ticker
    AND b.end_date = p.end_date
GROUP BY b.tag
ORDER BY annual_period_count DESC;

-- Findings:
-- The annual reference population contains
-- 903 unique company-period combinations.
-- Assets covers 858 periods (95.02%).
-- LiabilitiesAndStockholdersEquity covers
-- 856 periods (94.80%).
-- Parent equity covers 779 periods (86.27%).
-- Total equity including NCI covers
-- 607 periods (67.22%).
-- Liabilities covers 563 periods (62.35%).

-- Decision:
-- Investigate accounting-based fallback methods
-- to improve balance sheet metric coverage.

-- Limitation:
-- Coverage is measured against established
-- revenue and net income reporting periods.
-- Individual tag coverage does not establish
-- availability of compatible calculation components.


-- Check 03: Compare Assets with
-- LiabilitiesAndStockholdersEquity
-- within the same reporting date and filing.

WITH comparable_facts AS (
    SELECT
        ticker,
        end_date,
        accession_number,

        MAX(value) FILTER (
            WHERE tag = 'Assets'
        ) AS assets,

        MAX(value) FILTER (
            WHERE tag = 'LiabilitiesAndStockholdersEquity'
        ) AS liabilities_and_equity

    FROM staging.stg_sec_facts
    WHERE tag IN (
        'Assets',
        'LiabilitiesAndStockholdersEquity'
    )
        AND unit = 'USD'
        AND start_date IS NULL
        AND form IN ('10-K', '10-K/A')
        AND end_date <= filed_date

    GROUP BY
        ticker,
        end_date,
        accession_number

    HAVING COUNT(DISTINCT tag) = 2

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'Assets'
        ) = 1

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'LiabilitiesAndStockholdersEquity'
        ) = 1
)

SELECT
    COUNT(*) AS total_comparisons,

    COUNT(DISTINCT ticker) AS company_count,

    COUNT(*) FILTER (
        WHERE assets = liabilities_and_equity
    ) AS matching_values,

    COUNT(*) FILTER (
        WHERE assets <> liabilities_and_equity
    ) AS different_values

FROM comparable_facts;


-- Findings:
-- 1,652 comparable observations across 50 companies.
-- Assets and LiabilitiesAndStockholdersEquity
-- matched in every comparison.
-- No differences were identified.

-- Decision:
-- Use Assets as the primary source.
-- Use LiabilitiesAndStockholdersEquity as a
-- fallback when Assets is unavailable.

-- Limitation:
-- Agreement is established for overlapping
-- observations only.
-- Coverage improvement has not yet been measured.


-- Check 04: Validate calculated total liabilities
-- against directly reported liabilities.

WITH comparable_facts AS (
    SELECT
        ticker,
        end_date,
        accession_number,

        MAX(value) FILTER (
            WHERE tag = 'Assets'
        ) AS assets,

        MAX(value) FILTER (
            WHERE tag = 'Liabilities'
        ) AS reported_liabilities,

        MAX(value) FILTER (
            WHERE tag =
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        ) AS total_equity

    FROM staging.stg_sec_facts
    WHERE tag IN (
        'Assets',
        'Liabilities',
        'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
    )
        AND unit = 'USD'
        AND start_date IS NULL
        AND form IN ('10-K', '10-K/A')
        AND end_date <= filed_date

    GROUP BY
        ticker,
        end_date,
        accession_number

    HAVING COUNT(DISTINCT tag) = 3

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'Assets'
        ) = 1

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'Liabilities'
        ) = 1

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag =
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        ) = 1
),

calculated AS (
    SELECT
        *,
        assets - total_equity AS calculated_liabilities
    FROM comparable_facts
)

SELECT
    COUNT(*) AS total_comparisons,
    COUNT(DISTINCT ticker) AS company_count,

    COUNT(*) FILTER (
        WHERE reported_liabilities = calculated_liabilities
    ) AS matching_values,

    COUNT(*) FILTER (
        WHERE reported_liabilities <> calculated_liabilities
    ) AS different_values,

    MAX(
        ABS(reported_liabilities - calculated_liabilities)
    ) AS maximum_difference

FROM calculated;


-- Findings:
-- 711 comparable observations across 25 companies.
-- 525 calculated liabilities match reported values.
-- 186 comparisons contain differences.
-- Agreement rate is approximately 73.84%.
-- Maximum absolute difference is USD 4.897 billion.

-- Decision:
-- Do not apply Assets minus Total Equity as an
-- unrestricted liabilities fallback.
-- Investigate the company-level mismatch pattern.

-- Limitation:
-- The underlying causes of the differences
-- have not yet been established.
-- Temporary equity is a possible explanation.

-- Check 04A: Identify companies with
-- liabilities calculation discrepancies.

WITH comparable_facts AS (
    SELECT
        ticker,
        end_date,
        accession_number,

        MAX(value) FILTER (
            WHERE tag = 'Assets'
        ) AS assets,

        MAX(value) FILTER (
            WHERE tag = 'Liabilities'
        ) AS reported_liabilities,

        MAX(value) FILTER (
            WHERE tag =
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        ) AS total_equity

    FROM staging.stg_sec_facts
    WHERE tag IN (
        'Assets',
        'Liabilities',
        'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
    )
        AND unit = 'USD'
        AND start_date IS NULL
        AND form IN ('10-K', '10-K/A')
        AND end_date <= filed_date

    GROUP BY ticker, end_date, accession_number

    HAVING COUNT(DISTINCT tag) = 3
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'Assets'
        ) = 1
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'Liabilities'
        ) = 1
        AND COUNT(DISTINCT value) FILTER (
            WHERE tag =
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        ) = 1
)

SELECT
    ticker,
    COUNT(*) AS total_comparisons,

    COUNT(*) FILTER (
        WHERE assets - total_equity = reported_liabilities
    ) AS matching_values,

    COUNT(*) FILTER (
        WHERE assets - total_equity <> reported_liabilities
    ) AS different_values,

    MAX(
        ABS(assets - total_equity - reported_liabilities)
    ) AS maximum_difference

FROM comparable_facts
GROUP BY ticker
ORDER BY different_values DESC, ticker;


-- Findings:
-- 10 companies show complete agreement between
-- reported and calculated liabilities.
-- 12 companies show partial agreement.
-- 3 companies show no agreement.
-- The remaining 25 companies were not evaluated
-- by this comparison.

-- Decision:
-- Reject an unrestricted liabilities fallback.
-- Consider company-specific calculated fallbacks
-- only where supported by observed agreement.
-- Prioritize directly reported liabilities.

-- Limitation:
-- Historical agreement does not guarantee
-- correctness in unobserved reporting periods.
-- The underlying causes of discrepancies
-- remain unverified.


-- Check 04B: Identify potentially recoverable
-- annual liabilities for validated companies.

WITH annual_periods AS (
    SELECT ticker, end_date
    FROM staging.int_annual_revenue

    UNION

    SELECT ticker, end_date
    FROM staging.int_annual_net_income
),

eligible_facts AS (
    SELECT
        f.ticker,
        f.end_date AS reported_end_date,
        COALESCE(
            o.canonical_end_date::date,
            f.end_date
        ) AS end_date,
        f.accession_number,
        f.tag,
        f.value
    FROM staging.stg_sec_facts f
    LEFT JOIN staging.fiscal_period_overrides o
        ON f.ticker = o.ticker
        AND f.end_date = o.reported_end_date::date
    WHERE f.ticker IN (
        'CEG', 'COP', 'COST', 'CVX', 'ECL',
        'JNJ', 'PEP', 'SLB', 'V', 'XOM'
    )
        AND f.tag IN (
            'Assets',
            'Liabilities',
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        )
        AND f.unit = 'USD'
        AND f.start_date IS NULL
        AND f.form IN ('10-K', '10-K/A')
        AND f.end_date <= f.filed_date
),

reported_liabilities AS (
    SELECT DISTINCT ticker, end_date
    FROM eligible_facts
    WHERE tag = 'Liabilities'
),

calculation_candidates AS (
    SELECT
        ticker,
        end_date,
        reported_end_date,
        accession_number,

        MAX(value) FILTER (
            WHERE tag = 'Assets'
        ) -

        MAX(value) FILTER (
            WHERE tag =
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        ) AS calculated_liabilities

    FROM eligible_facts
    GROUP BY
        ticker,
        end_date,
        reported_end_date,
        accession_number

    HAVING COUNT(DISTINCT value) FILTER (
        WHERE tag = 'Assets'
    ) = 1

    AND COUNT(DISTINCT value) FILTER (
        WHERE tag =
        'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
    ) = 1
)

SELECT
    c.ticker,
    COUNT(DISTINCT c.end_date)
        AS potentially_recoverable_periods
FROM calculation_candidates c
INNER JOIN annual_periods p
    ON c.ticker = p.ticker
    AND c.end_date = p.end_date
LEFT JOIN reported_liabilities r
    ON c.ticker = r.ticker
    AND c.end_date = r.end_date
WHERE r.ticker IS NULL
    AND c.calculated_liabilities >= 0
GROUP BY c.ticker
ORDER BY c.ticker;


-- Findings:
-- The restricted liabilities fallback could
-- recover four additional annual periods.
-- COST: 1 period.
-- ECL: 3 periods.
-- Potential coverage increases from 62.35%
-- to 62.79%.

-- Decision:
-- Use directly reported Liabilities only.
-- Defer calculated liabilities fallbacks.
-- Preserve unavailable liabilities as NULL.

-- Limitation:
-- Annual liabilities coverage remains 62.35%.
-- Additional accounting-based recovery may
-- be possible but has not been investigated.
-- Liabilities-based ratios will have
-- restricted historical coverage.

-- Check 05: Validate calculated parent equity
-- against directly reported parent equity.

WITH comparable_facts AS (
    SELECT
        ticker,
        end_date,
        accession_number,

        MAX(value) FILTER (
            WHERE tag = 'StockholdersEquity'
        ) AS parent_equity,

        MAX(value) FILTER (
            WHERE tag =
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        ) AS total_equity,

        MAX(value) FILTER (
            WHERE tag = 'MinorityInterest'
        ) AS noncontrolling_interest

    FROM staging.stg_sec_facts
    WHERE tag IN (
        'StockholdersEquity',
        'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest',
        'MinorityInterest'
    )
        AND unit = 'USD'
        AND start_date IS NULL
        AND form IN ('10-K', '10-K/A')
        AND end_date <= filed_date

    GROUP BY ticker, end_date, accession_number

    HAVING COUNT(DISTINCT tag) = 3

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'StockholdersEquity'
        ) = 1

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag =
            'StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest'
        ) = 1

        AND COUNT(DISTINCT value) FILTER (
            WHERE tag = 'MinorityInterest'
        ) = 1
)

SELECT
    COUNT(*) AS total_comparisons,
    COUNT(DISTINCT ticker) AS company_count,

    COUNT(*) FILTER (
        WHERE parent_equity =
            total_equity - noncontrolling_interest
    ) AS matching_values,

    COUNT(*) FILTER (
        WHERE parent_equity <>
            total_equity - noncontrolling_interest
    ) AS different_values,

    MAX(
        ABS(
            parent_equity -
            (total_equity - noncontrolling_interest)
        )
    ) AS maximum_difference

FROM comparable_facts;


-- Findings:
-- 830 comparable observations across 30 companies.
-- 805 calculated parent equity values match
-- directly reported values.
-- 25 comparisons contain differences.
-- Agreement rate is approximately 96.99%.
-- Maximum absolute difference is USD 367,039,000.

-- Decision:
-- Use directly reported StockholdersEquity.
-- Defer calculated parent equity fallbacks.
-- Preserve unavailable equity values as NULL.

-- Limitation:
-- Causes of the discrepancies remain unverified.
-- Additional annual equity periods may be
-- recoverable through further investigation.


-- Check 06: Measure expected annual balance sheet
-- coverage using the selected transformation rules.

WITH annual_periods AS (
    SELECT ticker, end_date
    FROM staging.int_annual_revenue

    UNION

    SELECT ticker, end_date
    FROM staging.int_annual_net_income
),

eligible_facts AS (
    SELECT
        f.ticker,
        COALESCE(
            o.canonical_end_date::date,
            f.end_date
        ) AS end_date,
        f.tag
    FROM staging.stg_sec_facts f
    LEFT JOIN staging.fiscal_period_overrides o
        ON f.ticker = o.ticker
        AND f.end_date = o.reported_end_date::date
    WHERE f.tag IN (
        'Assets',
        'LiabilitiesAndStockholdersEquity',
        'Liabilities',
        'StockholdersEquity'
    )
        AND f.unit = 'USD'
        AND f.start_date IS NULL
        AND f.form IN ('10-K', '10-K/A')
        AND f.end_date <= f.filed_date
        AND f.value IS NOT NULL
),

period_coverage AS (
    SELECT
        p.ticker,
        p.end_date,

        COUNT(*) FILTER (
            WHERE f.tag = 'Assets'
        ) > 0 AS has_reported_assets,

        COUNT(*) FILTER (
            WHERE f.tag = 'LiabilitiesAndStockholdersEquity'
        ) > 0 AS has_assets_fallback,

        COUNT(*) FILTER (
            WHERE f.tag = 'Liabilities'
        ) > 0 AS has_liabilities,

        COUNT(*) FILTER (
            WHERE f.tag = 'StockholdersEquity'
        ) > 0 AS has_parent_equity

    FROM annual_periods p
    LEFT JOIN eligible_facts f
        ON p.ticker = f.ticker
        AND p.end_date = f.end_date
    GROUP BY p.ticker, p.end_date
)

SELECT
    COUNT(*) AS total_annual_periods,

    COUNT(*) FILTER (
        WHERE has_reported_assets
    ) AS reported_assets_periods,

    COUNT(*) FILTER (
        WHERE NOT has_reported_assets
            AND has_assets_fallback
    ) AS recovered_assets_periods,

    COUNT(*) FILTER (
        WHERE has_reported_assets
            OR has_assets_fallback
    ) AS total_assets_coverage,

    COUNT(*) FILTER (
        WHERE has_liabilities
    ) AS liabilities_coverage,

    COUNT(*) FILTER (
        WHERE has_parent_equity
    ) AS parent_equity_coverage,

    COUNT(*) FILTER (
        WHERE (has_reported_assets OR has_assets_fallback)
            AND has_liabilities
            AND has_parent_equity
    ) AS complete_balance_sheet_periods

FROM period_coverage;


-- Findings:
-- The annual reference population contains 903 periods.
-- Directly reported assets cover 858 periods.
-- The assets fallback recovers zero additional periods.
-- Directly reported liabilities cover 563 periods.
-- Directly reported parent equity covers 779 periods.
-- 480 periods contain all three balance sheet metrics.

-- Decision:
-- Use directly reported balance sheet metrics only.
-- Defer all balance sheet fallback implementations.
-- Preserve incomplete annual periods and NULL values.

-- Limitation:
-- Complete balance sheet metric coverage is 53.16%.
-- Individual financial ratios have different
-- data availability requirements.
-- Further historical recovery may improve coverage.

