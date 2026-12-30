{{ config(materialized='view') }}

WITH source_data AS (

    SELECT *
    FROM {{ source('raw', 'sec_facts') }}

),

standardized AS (

    SELECT
        UPPER(TRIM(ticker)) AS ticker,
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
        end_date - start_date AS period_duration_days

    FROM source_data

)

SELECT *
FROM standardized