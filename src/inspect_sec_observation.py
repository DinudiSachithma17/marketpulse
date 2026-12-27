import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent

while ROOT.name != "MarketPulse" and ROOT != ROOT.parent:
    ROOT = ROOT.parent

DATA_FOLDER = ROOT / "data" / "raw" / "company_financials"

def main():
    ticker = input("Enter company ticker: ").strip().upper()
    tag = input("Enter financial tag: ").strip()
    end_date = input("Enter end date (YYYY-MM-DD): ").strip()

    file_path = DATA_FOLDER / f"{ticker}_companyfacts.json"

    # Debug file path
    print("\nFILE PATH DEBUGGING")
    print("=" * 60)
    print("Root directory:", ROOT)
    print("Data folder:", DATA_FOLDER)
    print("Expected file path:", file_path)
    print("File exists:", file_path.exists())

    if not file_path.exists():
        print("Company JSON file not found.")
        return

    with file_path.open("r", encoding="utf-8") as file:
        data = json.load(file)

    concept = data["facts"]["us-gaap"].get(tag)

    if concept is None:
        print("Financial concept not found.")
        return

    print("\nFINANCIAL OBSERVATION INSPECTION")
    print("=" * 60)
    print("Company:", data["entityName"])
    print("Tag:", tag)
    print("Label:", concept.get("label"))
    print("Description:", concept.get("description"))

    matches = 0

    for unit, records in concept.get("units", {}).items():
        for record in records:
            if record.get("end") == end_date:
                print("\nUnit:", unit)
                print(json.dumps(record, indent=4))
                matches += 1

    print("\nTotal matching observations:", matches)


if __name__ == "__main__":
    main()