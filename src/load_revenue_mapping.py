import os
from pathlib import Path

import psycopg2
from dotenv import load_dotenv


# Project paths
ROOT = Path(__file__).resolve().parent.parent
CSV_PATH = ROOT / "config" / "revenue_mapping.csv"

# Load environment variables
load_dotenv(ROOT / ".env")


def main():

    conn = psycopg2.connect(
        host="localhost",
        port=5432,
        database="marketpulse",
        user="postgres",
        password=os.getenv("PGPASSWORD")
    )

    try:
        with conn.cursor() as cursor:

            # Clear existing mapping records
            cursor.execute("""
                TRUNCATE TABLE config.revenue_mapping;
            """)

            # Load mapping records from CSV
            with open(CSV_PATH, "r", encoding="utf-8-sig") as file:
                cursor.copy_expert("""
                    COPY config.revenue_mapping (
                        ticker,
                        metric,
                        source_tag,
                        priority,
                        unit,
                        mapping_reason,
                        valid_from,
                        valid_to
                    )
                    FROM STDIN
                    WITH (FORMAT CSV, HEADER TRUE);
                """, file)

            # Verify loaded records
            cursor.execute("""
                SELECT
                    COUNT(*),
                    COUNT(DISTINCT ticker),
                    COUNT(DISTINCT source_tag)
                FROM config.revenue_mapping;
            """)

            records, companies, tags = cursor.fetchone()

            if (records, companies, tags) != (83, 50, 6):
                raise ValueError("Unexpected mapping coverage")

        conn.commit()

        print("Revenue mapping loaded successfully.")
        print(f"Mapping rules: {records}")
        print(f"Companies: {companies}")
        print(f"Revenue tags: {tags}")

    except Exception as error:
        conn.rollback()
        print(f"Loading failed: {error}")
        raise

    finally:
        conn.close()


if __name__ == "__main__":
    main()