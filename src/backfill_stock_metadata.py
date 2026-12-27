import csv
import os
from pathlib import Path
from datetime import datetime, timezone, timedelta

import psycopg2
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parent.parent
load_dotenv(ROOT / ".env")

MANIFEST = (
    ROOT / "data" / "raw" / "stock_prices"
    / "ingestion_manifest.csv"
)

# Timezone used during the original downloads
SRI_LANKA_TZ = timezone(timedelta(hours=5, minutes=30))


def main():
    conn = psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        dbname=os.getenv("PGDATABASE", "marketpulse"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD"),
    )

    total_updated = 0

    try:
        with conn, conn.cursor() as cur:
            with MANIFEST.open(
                "r", encoding="utf-8-sig", newline=""
            ) as f:

                for row in csv.DictReader(f):
                    if row["status"] != "success":
                        continue

                    ticker = row["ticker"]

                    downloaded_at = datetime.fromisoformat(
                        row["fetched_at"]
                    )

                    # Assign Sri Lanka timezone to legacy timestamps
                    if downloaded_at.tzinfo is None:
                        downloaded_at = downloaded_at.replace(
                            tzinfo=SRI_LANKA_TZ
                        )

                    # Convert timestamp to UTC
                    downloaded_at = downloaded_at.astimezone(
                        timezone.utc
                    )

                    # Populate missing ingestion timestamps
                    cur.execute("""
                        UPDATE raw.stock_prices_weekly
                        SET downloaded_at = %s
                        WHERE ticker = %s
                          AND downloaded_at IS NULL
                    """, (downloaded_at, ticker))

                    total_updated += cur.rowcount

                    print(
                        f"{ticker}: {cur.rowcount} records updated"
                    )

        print(f"Total records updated: {total_updated:,}")

    finally:
        conn.close()


if __name__ == "__main__":
    main()