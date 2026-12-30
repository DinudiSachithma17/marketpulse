{{ config(materialized='table') }}

WITH stock_prices AS (

    SELECT *
    FROM {{ ref('stg_stock_prices_weekly') }}

),

trading_calendar AS (

    SELECT *
    FROM {{ ref('weekly_trading_calendar') }}

),

complete_weeks AS (

    SELECT
        s.ticker,
        s.week_start,
        s.trading_date,
        s.open,
        s.high,
        s.low,
        s.close,
        s.adjusted_close,
        s.volume,
        s.dividend_amount,
        s.downloaded_at,
        c.expected_market_close,
        c.trading_sessions

    FROM stock_prices s

    INNER JOIN trading_calendar c
        ON s.week_start = c.week_start

    WHERE s.trading_date = c.expected_trading_date
        AND s.downloaded_at >= c.expected_market_close

)

SELECT *
FROM complete_weeks
