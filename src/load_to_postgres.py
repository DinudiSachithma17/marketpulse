import csv
import os
import tempfile
from pathlib import Path
from datetime import datetime, timezone, timedelta

import psycopg2
from dotenv import load_dotenv


ROOT = Path(__file__).resolve().parent.parent
load_dotenv(ROOT / ".env")

SEC_CSV = ROOT / "data" / "staging" / "sec_company_facts.csv"

STOCK_DIR = ROOT / "data" / "raw" / "stock_prices"
STOCK_MANIFEST = STOCK_DIR / "ingestion_manifest.csv"

# Timezone for legacy ingestion timestamps
SRI_LANKA_TZ = timezone(timedelta(hours=5, minutes=30))


SEC_COLUMNS = [
    "ticker", "cik", "company_name", "taxonomy",
    "tag", "label", "unit", "value",
    "start_date", "end_date", "accession_number",
    "fiscal_year", "fiscal_period",
    "form", "filed_date", "frame",
]

STOCK_COLUMNS = [
    "ticker", "date", "open", "high", "low", "close",
    "adjusted_close", "volume", "dividend_amount",
    "downloaded_at",
]


CREATE_SQL = """
CREATE SCHEMA IF NOT EXISTS raw;

CREATE TABLE IF NOT EXISTS raw.sec_facts (
    ticker text,
    cik text,
    company_name text,
    taxonomy text,
    tag text,
    label text,
    unit text,
    value numeric,
    start_date date,
    end_date date,
    accession_number text,
    fiscal_year integer,
    fiscal_period text,
    form text,
    filed_date date,
    frame text
);

CREATE TABLE IF NOT EXISTS raw.stock_prices_weekly (
    ticker text,
    date date,
    open numeric,
    high numeric,
    low numeric,
    close numeric,
    adjusted_close numeric,
    volume numeric,
    dividend_amount numeric,
    downloaded_at TIMESTAMPTZ
);

ALTER TABLE raw.stock_prices_weekly
ADD COLUMN IF NOT EXISTS downloaded_at TIMESTAMPTZ;
"""


def load_stock_manifest():
    """Read ingestion metadata and normalize timestamps to UTC."""

    manifest = {}

    with STOCK_MANIFEST.open(
        "r", encoding="utf-8-sig", newline=""
    ) as f:

        for row in csv.DictReader(f):

            if row["status"] != "success":
                continue

            ticker = row["ticker"].strip().upper()

            if ticker in manifest:
                raise ValueError(
                    f"Duplicate manifest entry: {ticker}"
                )

            downloaded_at = datetime.fromisoformat(
                row["fetched_at"]
            )

            # Assign Sri Lanka timezone to legacy timestamps
            if downloaded_at.tzinfo is None:
                downloaded_at = downloaded_at.replace(
                    tzinfo=SRI_LANKA_TZ
                )

            # Normalize to UTC
            downloaded_at = downloaded_at.astimezone(
                timezone.utc
            )

            manifest[ticker] = {
                "downloaded_at": downloaded_at.isoformat(),
                "record_count": int(row["record_count"]),
            }

    return manifest


def copy_rows(cur, table, columns, rows):
    """Load records into PostgreSQL using COPY."""

    with tempfile.TemporaryFile(
        mode="w+",
        newline="",
        encoding="utf-8",
        dir=ROOT,
    ) as temp:

        writer = csv.writer(temp)
        count = 0

        for row in rows:
            writer.writerow(row)
            count += 1

        temp.seek(0)

        cur.copy_expert(
            f"COPY {table} ({', '.join(columns)}) "
            "FROM STDIN WITH (FORMAT csv, NULL '')",
            temp,
        )

    return count


def sec_rows():
    """Read SEC financial observations."""

    with SEC_CSV.open(
        "r", encoding="utf-8-sig", newline=""
    ) as f:

        for row in csv.DictReader(f):
            yield [row[c] for c in SEC_COLUMNS]


def stock_rows():
    """Read stock records and attach ingestion metadata."""

    manifest = load_stock_manifest()

    stock_files = sorted(
        STOCK_DIR.glob("*_stock_weekly_adjusted.csv")
    )

    if not stock_files:
        raise ValueError("No stock CSV files found.")

    processed_tickers = set()

    for path in stock_files:

        ticker = path.name.split("_")[0].upper()

        if ticker not in manifest:
            raise ValueError(
                f"No successful ingestion metadata for {ticker}"
            )

        if ticker in processed_tickers:
            raise ValueError(
                f"Multiple stock files found for {ticker}"
            )

        metadata = manifest[ticker]
        downloaded_at = metadata["downloaded_at"]
        expected_count = metadata["record_count"]

        actual_count = 0

        with path.open(
            "r", encoding="utf-8-sig", newline=""
        ) as f:

            for row in csv.DictReader(f):

                yield (
                    [ticker]
                    + [row[c] for c in STOCK_COLUMNS[1:-1]]
                    + [downloaded_at]
                )

                actual_count += 1

        # Reconcile CSV count against manifest count
        if actual_count != expected_count:
            raise ValueError(
                f"Record count mismatch for {ticker}: "
                f"expected {expected_count}, "
                f"found {actual_count}"
            )

        processed_tickers.add(ticker)

    # Verify that all successful manifest entries have files
    missing_tickers = set(manifest) - processed_tickers

    if missing_tickers:
        raise ValueError(
            f"Missing stock files: {sorted(missing_tickers)}"
        )


def main():

    conn = psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        dbname=os.getenv("PGDATABASE", "marketpulse"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD"),
    )

    try:

        # One transaction: all changes succeed or roll back
        with conn, conn.cursor() as cur:

            cur.execute(CREATE_SQL)

            # Full reload to prevent duplicate records
            cur.execute(
                "TRUNCATE raw.sec_facts, raw.stock_prices_weekly"
            )

            print("Loading SEC facts. Please wait...")

            n = copy_rows(
                cur,
                "raw.sec_facts",
                SEC_COLUMNS,
                sec_rows(),
            )

            print(f"raw.sec_facts: {n:,} rows")

            print("Loading stock prices with ingestion metadata...")

            n = copy_rows(
                cur,
                "raw.stock_prices_weekly",
                STOCK_COLUMNS,
                stock_rows(),
            )

            print(f"raw.stock_prices_weekly: {n:,} rows")

            # Verify loaded metadata completeness
            cur.execute("""
                SELECT COUNT(*)
                FROM raw.stock_prices_weekly
                WHERE downloaded_at IS NULL
            """)

            missing_metadata = cur.fetchone()[0]

            if missing_metadata > 0:
                raise ValueError(
                    f"{missing_metadata} records "
                    "have missing ingestion metadata."
                )

            print("Missing ingestion metadata: 0")

        print("Data loading completed successfully.")

    finally:
        conn.close()


if __name__ == "__main__":
    main()