{{ config(materialized='table') }}

WITH sec_facts AS (
    SELECT * FROM {{ ref('stg_sec_facts') }}
),

revenue_mapping AS (
    SELECT *
    FROM {{ source('config', 'revenue_mapping') }}
    WHERE metric = 'revenue'
),

fiscal_period_overrides AS (
    SELECT *
    FROM {{ ref('fiscal_period_overrides') }}
),

annual_candidates AS (
    SELECT
        f.ticker,
        f.start_date,
        f.end_date AS reported_end_date,
        COALESCE(
            o.canonical_end_date::date,
            f.end_date
        ) AS end_date,
        f.value AS revenue,
        f.unit,
        f.tag AS source_tag,
        f.period_duration_days,
        f.filed_date,
        f.accession_number,
        f.form,
        m.priority AS mapping_priority
    FROM sec_facts f
    INNER JOIN revenue_mapping m
        ON f.ticker = m.ticker
        AND f.tag = m.source_tag
        AND f.unit = m.unit
    LEFT JOIN fiscal_period_overrides o
        ON f.ticker = o.ticker
        AND f.end_date = o.reported_end_date::date
    WHERE f.form IN ('10-K', '10-K/A')
        AND f.period_duration_days BETWEEN 350 AND 380
        AND f.end_date <= f.filed_date
        AND (m.valid_from IS NULL OR f.end_date >= m.valid_from)
        AND (m.valid_to IS NULL OR f.end_date <= m.valid_to)
),

ranked AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY ticker, end_date
            ORDER BY
                mapping_priority ASC,
                filed_date DESC,
                accession_number DESC,
                start_date ASC,
                revenue DESC
        ) AS row_num
    FROM annual_candidates
)

SELECT
    ticker,
    start_date,
    reported_end_date,
    end_date,
    revenue,
    unit,
    source_tag,
    period_duration_days,
    filed_date,
    accession_number,
    form,
    mapping_priority
FROM ranked
WHERE row_num = 1