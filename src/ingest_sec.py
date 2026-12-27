import csv
import json
import os
import time
from pathlib import Path

import requests
from dotenv import load_dotenv


# --------------------------------------------------
# 1. PROJECT CONFIGURATION
# --------------------------------------------------

ROOT = Path(__file__).resolve().parent.parent

load_dotenv(ROOT / ".env")

OUTPUT = ROOT / "data" / "raw" / "company_financials"

USER_AGENT = os.getenv("SEC_USER_AGENT")

TICKERS = [
    # Information Technology
    "AAPL", "MSFT", "NVDA", "ORCL", "CRM",

    # Communication Services
    "GOOGL", "META", "NFLX", "DIS", "TMUS",

    # Consumer Discretionary
    "AMZN", "TSLA", "HD", "MCD", "NKE",

    # Consumer Staples
    "WMT", "COST", "KO", "PG", "PEP",

    # Financials
    "JPM", "BAC", "V", "MA", "GS",

    # Healthcare
    "JNJ", "LLY", "UNH", "ABBV", "MRK",

    # Energy
    "XOM", "CVX", "COP", "SLB", "EOG",

    # Industrials
    "CAT", "GE", "HON", "UPS", "DE",

    # Materials
    "LIN", "SHW", "APD", "NEM", "ECL",

    # Utilities
    "NEE", "DUK", "SO", "CEG", "AEP"
]


# --------------------------------------------------
# 2. SEC API REQUEST
# --------------------------------------------------

def get_json(url):
    try:
        response = requests.get(
            url,
            headers={"User-Agent": USER_AGENT},
            timeout=60
        )

        response.raise_for_status()

        return response.json()

    finally:
        # Keep requests within SEC's fair-access guidelines.
        time.sleep(0.5)


# --------------------------------------------------
# 3. VALIDATE EXISTING COMPANY FACTS FILES
# --------------------------------------------------

def is_valid_json(path):

    if not path.exists():
        return False

    try:
        with path.open("r", encoding="utf-8") as file:
            data = json.load(file)

        return bool(data.get("facts", {}).get("us-gaap"))

    except (ValueError, OSError):
        return False


# --------------------------------------------------
# 4. MAIN INGESTION PROCESS
# --------------------------------------------------

def main():

    if not USER_AGENT:
        raise ValueError(
            "SEC_USER_AGENT is missing from your .env file."
        )

    OUTPUT.mkdir(parents=True, exist_ok=True)

    print("Starting SEC EDGAR ingestion...")
    print(f"Companies to process: {len(TICKERS)}")

    # ----------------------------------------------
    # Download SEC ticker-to-CIK mapping
    # ----------------------------------------------

    print("\nDownloading SEC company ticker mapping...")

    listing = get_json(
        "https://www.sec.gov/files/company_tickers.json"
    )

    lookup = {
        row["ticker"]: row
        for row in listing.values()
    }

    # Exxon moved to a new holding company in July 2026.
    # Its financial history is under the old company record.
    lookup["XOM"]["cik_str"] = 34088

    # ----------------------------------------------
    # Create company master file
    # ----------------------------------------------

    master_path = OUTPUT / "company_master.csv"

    with master_path.open(
        "w",
        newline="",
        encoding="utf-8"
    ) as file:

        writer = csv.DictWriter(
            file,
            fieldnames=["ticker", "cik", "company_name"]
        )

        writer.writeheader()

        for ticker in TICKERS:

            if ticker not in lookup:
                continue

            row = lookup[ticker]

            writer.writerow({
                "ticker": ticker,
                "cik": f"{row['cik_str']:010d}",
                "company_name": row["title"]
            })

    print("Company master file created.")

    # ----------------------------------------------
    # Download Company Facts for each company
    # ----------------------------------------------

    failed = {}

    for index, ticker in enumerate(TICKERS, start=1):

        print(
            f"\n[{index}/{len(TICKERS)}] Processing {ticker}..."
        )

        path = OUTPUT / f"{ticker}_companyfacts.json"

        # Skip companies already downloaded successfully
        if is_valid_json(path):

            print(f"SKIPPED: {ticker} already available.")
            continue

        try:

            # Get company CIK
            row = lookup[ticker]
            cik = row["cik_str"]

            cik_formatted = f"{cik:010d}"

            # Build Company Facts API URL
            url = (
                "https://data.sec.gov/api/xbrl/companyfacts/"
                f"CIK{cik_formatted}.json"
            )

            # Request company financial data
            data = get_json(url)

            # Validate response
            if not data.get("facts", {}).get("us-gaap"):

                raise ValueError(
                    "Company Facts response has no usable US-GAAP facts."
                )

            # Save atomically to avoid leaving incomplete JSON files
            temp_path = path.with_suffix(".tmp")

            temp_path.write_text(
                json.dumps(data),
                encoding="utf-8"
            )

            temp_path.replace(path)

            print(f"SUCCESS: {ticker}")

        except (
            KeyError,
            ValueError,
            requests.RequestException,
            OSError
        ) as error:

            failed[ticker] = str(error)

            print(f"FAILED: {ticker}")
            print(f"Reason: {error}")

    # ----------------------------------------------
    # Save failure report
    # ----------------------------------------------

    failure_path = OUTPUT / "sec_failures.csv"

    with failure_path.open(
        "w",
        newline="",
        encoding="utf-8"
    ) as file:

        writer = csv.DictWriter(
            file,
            fieldnames=["ticker", "error"]
        )

        writer.writeheader()

        for ticker, error in failed.items():

            writer.writerow({
                "ticker": ticker,
                "error": error
            })

    # ----------------------------------------------
    # INGESTION SUMMARY
    # ----------------------------------------------

    available = len(TICKERS) - len(failed)

    print("\n" + "=" * 45)
    print("SEC INGESTION SUMMARY")
    print("=" * 45)

    print(f"Total companies: {len(TICKERS)}")
    print(f"Companies available: {available}")
    print(f"Failed companies: {len(failed)}")

    if failed:

        print("\nFailed tickers:")

        for ticker in failed:
            print(f"- {ticker}")

    print("\nSEC ingestion process completed.")


# --------------------------------------------------
# 5. RUN SCRIPT
# --------------------------------------------------

if __name__ == "__main__":
    main()