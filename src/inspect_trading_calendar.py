import pandas_market_calendars as mcal


# Load the New York Stock Exchange calendar
nyse = mcal.get_calendar("NYSE")


# Define three representative trading weeks
test_periods = [
    ("Exceptional market closure", "2001-09-10", "2001-09-14"),
    ("Holiday-shortened week", "2024-03-25", "2024-03-29"),
    ("Normal trading week", "2026-12-14", "2026-12-18"),
]


for description, start_date, end_date in test_periods:

    schedule = nyse.schedule(
        start_date=start_date,
        end_date=end_date
    )

    print(f"\n{description}")
    print(schedule)

    if not schedule.empty:
        print("Final trading date:", schedule.index[-1].date())
        print("Final market close:", schedule["market_close"].iloc[-1])
        