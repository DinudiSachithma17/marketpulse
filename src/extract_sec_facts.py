
import csv
import json
from pathlib import Path


# Project directories
ROOT = Path(__file__).resolve().parents[1]

INPUT_DIR = ROOT / "data" / "raw" / "company_financials"
OUTPUT_DIR = ROOT / "data" / "staging"

COMPANY_MASTER = INPUT_DIR / "company_master.csv"
OUTPUT_FILE = OUTPUT_DIR / "sec_company_facts.csv"
ERROR_FILE = OUTPUT_DIR / "sec_extraction_errors.csv"


# Columns in the extracted dataset
COLUMNS = [
    "ticker",
    "cik",
    "company_name",
    "taxonomy",
    "tag",
    "label",
    "description",
    "unit",
    "value",
    "start_date",
    "end_date",
    "accession_number",
    "fiscal_year",
    "fiscal_period",
    "form",
    "filed_date",
    "frame"
]


def load_company_master():
    """Load ticker, CIK and company name information."""

    companies = {}

    with open(COMPANY_MASTER, "r", encoding="utf-8-sig", newline="") as file:
        reader = csv.DictReader(file)

        for row in reader:
            ticker = row["ticker"].strip().upper()
            companies[ticker] = row

    return companies


def extract_facts():

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    companies = load_company_master()

    company_files = sorted(INPUT_DIR.glob("*_companyfacts.json"))

    if not company_files:
        print("ERROR: No Company Facts JSON files found.")
        return

    total_rows = 0
    total_concepts = 0
    companies_processed = 0
    errors = []

    with open(
        OUTPUT_FILE,
        "w",
        encoding="utf-8-sig",
        newline=""
    ) as output:

        writer = csv.DictWriter(output, fieldnames=COLUMNS)
        writer.writeheader()

        for file_path in company_files:

            ticker = file_path.name.replace("_companyfacts.json", "")

            print(f"Processing: {ticker}")

            try:
                with open(file_path, "r", encoding="utf-8") as file:
                    data = json.load(file)

                company = companies.get(ticker, {})

                cik = str(data.get("cik", company.get("cik", "")))
                cik = cik.zfill(10)

                company_name = data.get(
                    "entityName",
                    company.get("company_name", "")
                )

                us_gaap = data.get("facts", {}).get("us-gaap", {})

                if not us_gaap:
                    raise ValueError("No us-gaap facts found.")

                company_rows = 0

                # Loop through every financial concept
                for tag, concept in us_gaap.items():

                    total_concepts += 1

                    label = concept.get("label", "")
                    description = concept.get("description", "")

                    units = concept.get("units", {})

                    # Loop through every unit of measurement
                    for unit, observations in units.items():

                        # Loop through every reported observation
                        for fact in observations:

                            row = {
                                "ticker": ticker,
                                "cik": cik,
                                "company_name": company_name,
                                "taxonomy": "us-gaap",
                                "tag": tag,
                                "label": label,
                                "description": description,
                                "unit": unit,
                                "value": fact.get("val"),
                                "start_date": fact.get("start"),
                                "end_date": fact.get("end"),
                                "accession_number": fact.get("accn"),
                                "fiscal_year": fact.get("fy"),
                                "fiscal_period": fact.get("fp"),
                                "form": fact.get("form"),
                                "filed_date": fact.get("filed"),
                                "frame": fact.get("frame")
                            }

                            writer.writerow(row)

                            total_rows += 1
                            company_rows += 1

                companies_processed += 1

                print(
                    f"SUCCESS: {ticker} | "
                    f"Facts extracted: {company_rows:,}"
                )

            except (OSError, json.JSONDecodeError, ValueError, KeyError) as error:

                print(f"FAILED: {ticker} | {error}")

                errors.append({
                    "ticker": ticker,
                    "error": str(error)
                })

    # Save any extraction errors
    with open(
        ERROR_FILE,
        "w",
        encoding="utf-8-sig",
        newline=""
    ) as error_file:

        error_writer = csv.DictWriter(
            error_file,
            fieldnames=["ticker", "error"]
        )

        error_writer.writeheader()
        error_writer.writerows(errors)

    # Final summary
    print("\n" + "=" * 45)
    print("       SEC EXTRACTION SUMMARY")
    print("=" * 45)

    print(f"Companies processed: {companies_processed}")
    print(f"Companies failed: {len(errors)}")
    print(f"Financial concepts extracted: {total_concepts:,}")
    print(f"Total fact observations: {total_rows:,}")

    print(f"\nOutput file: {OUTPUT_FILE}")
    print(f"Error file: {ERROR_FILE}")

    print("\nSEC extraction completed.")


if __name__ == "__main__":
    extract_facts()
