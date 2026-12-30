{{ config(materialized='table') }}

WITH annual_periods AS (

    SELECT ticker, end_date
    FROM {{ ref('int_annual_revenue') }}

    UNION

    SELECT ticker, end_date
    FROM {{ ref('int_annual_net_income') }}

),

sec_facts AS (

    SELECT *
    FROM {{ ref('stg_sec_facts') }}

),

fiscal_period_overrides AS (

    SELECT *
    FROM {{ ref('fiscal_period_overrides') }}

),

annual_candidates AS (

    SELECT
        f.ticker,
        f.end_date AS reported_end_date,

        COALESCE(
            o.canonical_end_date::date,
            f.end_date
        ) AS end_date,

        f.tag,
        f.value,
        f.unit,
        f.filed_date,
        f.accession_number,
        f.form

    FROM sec_facts f

    LEFT JOIN fiscal_period_overrides o
        ON f.ticker = o.ticker
        AND f.end_date = o.reported_end_date::date

    WHERE f.tag IN (
        'Assets',
        'Liabilities',
        'StockholdersEquity'
    )
        AND f.unit = 'USD'
        AND f.start_date IS NULL
        AND f.form IN ('10-K', '10-K/A')
        AND f.end_date <= f.filed_date
        AND f.value IS NOT NULL

-- Exclude nonpositive total assets before ranking.
AND (
    f.tag <> 'Assets'
    OR f.value > 0
)

),

eligible_facts AS (

    SELECT c.*
    FROM annual_candidates c

    INNER JOIN annual_periods p
        ON c.ticker = p.ticker
        AND c.end_date = p.end_date

),

ranked AS (

    SELECT
        *,

        ROW_NUMBER() OVER (
            PARTITION BY ticker, end_date, tag
            ORDER BY
                filed_date DESC,
                accession_number DESC,
                reported_end_date DESC,
                value DESC
        ) AS row_num

    FROM eligible_facts

),

selected_facts AS (

    SELECT *
    FROM ranked
    WHERE row_num = 1

),

final AS (

    SELECT
        p.ticker,
        p.end_date,

        a.value AS total_assets,
        l.value AS total_liabilities,
        e.value AS parent_equity,

        a.reported_end_date AS assets_reported_end_date,
        l.reported_end_date AS liabilities_reported_end_date,
        e.reported_end_date AS equity_reported_end_date,

        a.filed_date AS assets_filed_date,
        l.filed_date AS liabilities_filed_date,
        e.filed_date AS equity_filed_date,

        a.accession_number AS assets_accession_number,
        l.accession_number AS liabilities_accession_number,
        e.accession_number AS equity_accession_number,

        'USD' AS unit

    FROM annual_periods p

    LEFT JOIN selected_facts a
        ON p.ticker = a.ticker
        AND p.end_date = a.end_date
        AND a.tag = 'Assets'

    LEFT JOIN selected_facts l
        ON p.ticker = l.ticker
        AND p.end_date = l.end_date
        AND l.tag = 'Liabilities'

    LEFT JOIN selected_facts e
        ON p.ticker = e.ticker
        AND p.end_date = e.end_date
        AND e.tag = 'StockholdersEquity'

)

SELECT *
FROM final