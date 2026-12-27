import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

DATA_FOLDER = ROOT / "data" / "raw" / "company_financials"


def main():

    ticker = input("Enter company ticker: ").strip().upper()
    tag = input("Enter financial tag: ").strip()

    file_path = DATA_FOLDER / f"{ticker}_companyfacts.json"

    if not file_path.exists():
        print("Company JSON file not found.")
        return

    with file_path.open("r", encoding="utf-8") as file:
        data = json.load(file)

    us_gaap = data["facts"]["us-gaap"]

    if tag not in us_gaap:
        print("Financial tag not available.")
        return

    concept = us_gaap[tag]

    print("\nFINANCIAL CONCEPT INSPECTION")
    print("=" * 60)

    print("Company:", data["entityName"])
    print("Tag:", tag)
    print("Label:", concept.get("label"))
    print("Description:", concept.get("description"))

    for unit, records in concept.get("units", {}).items():

        print("\nUnit:", unit)
        print("Total observations:", len(records))

        print("\nSample observations:")

        for record in records[-5:]:
            print(record)


if __name__ == "__main__":
    main()