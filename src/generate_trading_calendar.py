from pathlib import Path

import pandas as pd
import pandas_market_calendars as mcal


# Project paths
PROJECT_ROOT = Path(__file__).resolve().parents[1]

OUTPUT_PATH = (
    PROJECT_ROOT
    / "marketpulse_dbt"
    / "seeds"
    / "weekly_trading_calendar.csv"
)


# Load exchange calendar
nyse = mcal.get_calendar("NYSE")


# Generate daily trading sessions
schedule = nyse.schedule(
    start_date="1999-01-01",
    end_date="2027-01-03"
)


# Convert the index into a regular column
daily_calendar = (
    schedule
    .rename_axis("trading_date")
    .reset_index()
)


# Calculate Monday of each trading week
daily_calendar["week_start"] = (
    daily_calendar["trading_date"]
    - pd.to_timedelta(
        daily_calendar["trading_date"].dt.day_of_week,
        unit="D"
    )
)


# Aggregate daily sessions into weekly records
weekly_calendar = (
    daily_calendar
    .groupby("week_start", as_index=False)
    .agg(
        expected_trading_date=("trading_date", "max"),
        expected_market_close=("market_close", "max"),
        trading_sessions=("trading_date", "count")
    )
)


# Export the reference dataset
OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)

weekly_calendar.to_csv(
    OUTPUT_PATH,
    index=False
)


# Display generation summary
print("Weekly trading calendar generated.")
print("Total weeks:", len(weekly_calendar))
print("Earliest week:", weekly_calendar["week_start"].min())
print("Latest week:", weekly_calendar["week_start"].max())

print("\nFirst five records:")
print(weekly_calendar.head().to_string(index=False))

print("\nLast five records:")
print(weekly_calendar.tail().to_string(index=False))

print("\nOutput file:", OUTPUT_PATH)