{{ config(materialized='table') }}

WITH sec_facts AS (
    SELECT *
    FROM {{ ref('stg_sec_facts') }}
),

fallback_rules AS (
    SELECT *
    FROM {{ ref('net_income_fallback_rules') }}
),

fiscal_period_overrides AS (
    SELECT *
    FROM {{ ref('fiscal_period_overrides') }}
),

-- Select relevant annual financial observations.
annual_facts AS (
    SELECT
        ticker,
        start_date,
        end_date,
        tag,
        value,
        unit,
        filed_date,
        accession_number,
        form,
        period_duration_days
    FROM sec_facts
    WHERE tag IN (
        'NetIncomeLoss',
        'ProfitLoss',
        'NetIncomeLossAttributableToNoncontrollingInterest'
    )
        AND unit = 'USD'
        AND form IN ('10-K', '10-K/A')
        AND period_duration_days BETWEEN 350 AND 380
        AND end_date <= filed_date
),

-- Priority 1: Directly reported net income.
reported_income AS (
    SELECT
        ticker,
        start_date,
        end_date AS reported_end_date,
        value AS net_income,
        unit,
        tag AS source_tag,
        filed_date,
        accession_number,
        form,
        period_duration_days,
        'reported' AS calculation_method,
        1 AS source_priority
    FROM annual_facts
    WHERE tag = 'NetIncomeLoss'
),

-- Priority 2: Direct ProfitLoss fallback for MA.
direct_fallback AS (
    SELECT
        f.ticker,
        f.start_date,
        f.end_date AS reported_end_date,
        f.value AS net_income,
        f.unit,
        f.tag AS source_tag,
        f.filed_date,
        f.accession_number,
        f.form,
        f.period_duration_days,
        'direct_profit_loss' AS calculation_method,
        2 AS source_priority
    FROM annual_facts f
    INNER JOIN fallback_rules r
        ON f.ticker = r.ticker
        AND r.fallback_method = 'direct_profit_loss'
        AND f.end_date BETWEEN
            r.valid_from::date AND r.valid_to::date
    WHERE f.tag = 'ProfitLoss'
),

-- Identify components for calculated fallbacks.
calculation_components AS (
    SELECT
        f.ticker,
        f.start_date,
        f.end_date,
        f.unit,
        f.filed_date,
        f.accession_number,
        f.form,
        f.period_duration_days,

        MAX(f.value) FILTER (
            WHERE f.tag = 'ProfitLoss'
        ) AS consolidated_net_income,

        MAX(f.value) FILTER (
            WHERE f.tag =
                'NetIncomeLossAttributableToNoncontrollingInterest'
        ) AS noncontrolling_income

    FROM annual_facts f
    INNER JOIN fallback_rules r
        ON f.ticker = r.ticker
        AND r.fallback_method = 'calculated'
        AND f.end_date BETWEEN
            r.valid_from::date AND r.valid_to::date

    WHERE f.tag IN (
        'ProfitLoss',
        'NetIncomeLossAttributableToNoncontrollingInterest'
    )

    GROUP BY
        f.ticker,
        f.start_date,
        f.end_date,
        f.unit,
        f.filed_date,
        f.accession_number,
        f.form,
        f.period_duration_days

    HAVING COUNT(DISTINCT f.tag) = 2
        AND COUNT(DISTINCT f.value) FILTER (
            WHERE f.tag = 'ProfitLoss'
        ) = 1
        AND COUNT(DISTINCT f.value) FILTER (
            WHERE f.tag =
                'NetIncomeLossAttributableToNoncontrollingInterest'
        ) = 1
),

-- Priority 2: Calculated parent net income.
calculated_fallback AS (
    SELECT
        ticker,
        start_date,
        end_date AS reported_end_date,
        consolidated_net_income - noncontrolling_income
            AS net_income,
        unit,
        'ProfitLoss - NetIncomeLossAttributableToNoncontrollingInterest'
            AS source_tag,
        filed_date,
        accession_number,
        form,
        period_duration_days,
        'calculated' AS calculation_method,
        2 AS source_priority
    FROM calculation_components
),

-- Combine all candidate observations.
combined AS (
    SELECT * FROM reported_income

    UNION ALL

    SELECT * FROM direct_fallback

    UNION ALL

    SELECT * FROM calculated_fallback
),

-- Apply known fiscal period corrections.
standardized AS (
    SELECT
        c.*,
        COALESCE(
            o.canonical_end_date::date,
            c.reported_end_date
        ) AS end_date
    FROM combined c
    LEFT JOIN fiscal_period_overrides o
        ON c.ticker = o.ticker
        AND c.reported_end_date =
            o.reported_end_date::date
),

-- Select one observation per company and annual period.
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY ticker, end_date
            ORDER BY
                source_priority ASC,
                filed_date DESC,
                accession_number DESC,
                start_date ASC,
                net_income DESC
        ) AS row_num
    FROM standardized
)

SELECT
    ticker,
    start_date,
    reported_end_date,
    end_date,
    net_income,
    unit,
    source_tag,
    period_duration_days,
    filed_date,
    accession_number,
    form,
    calculation_method,
    source_priority
FROM ranked
WHERE row_num = 1