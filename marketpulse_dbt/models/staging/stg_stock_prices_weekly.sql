{{ config(materialized='view') }}

WITH source_data AS (

    SELECT *
    FROM {{ source('raw', 'stock_prices_weekly') }}

),

standardized AS (

    SELECT
        UPPER(TRIM(ticker)) AS ticker,
        date AS trading_date,
        open,
        high,
        low,
        close,
        adjusted_close,
        volume,
        dividend_amount,
        downloaded_at,

        DATE_TRUNC('week', date)::date AS week_start,

        downloaded_at AT TIME ZONE 'America/New_York'
            AS downloaded_at_ny

    FROM source_data

)

SELECT *
FROM standardized