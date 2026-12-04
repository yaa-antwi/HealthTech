from pathlib import Path
import re
import sys

PROJECT_ROOT = Path(__file__).resolve().parent.parent

SOURCE_FILE = (
    PROJECT_ROOT / "sql" / "improvements" / "01_analyst_views.sql"
)

OUTPUT_DIR = (
    PROJECT_ROOT / "sql" / "improvements" / "analyst_views"
)

EXPECTED_VIEWS = {
    "v_analyst_encounters": "01_v_analyst_encounters.sql",
    "v_analyst_diagnoses": "02_v_analyst_diagnoses.sql",
    "v_analyst_procedures": "03_v_analyst_procedures.sql",
    "v_analyst_billing": "04_v_analyst_billing.sql",
}


def main():
    if not SOURCE_FILE.exists():
        print(f"ERROR: Source file not found: {SOURCE_FILE}")
        sys.exit(1)

    sql = SOURCE_FILE.read_text(encoding="utf-8")

    pattern = re.compile(
        r"CREATE\s+OR\s+REPLACE\s+VIEW\s+"
        r"reporting\.(v_analyst_[a-z_]+)\s+AS\b.*?;",
        re.IGNORECASE | re.DOTALL,
    )

    matches = pattern.findall(sql)
    statements = pattern.finditer(sql)

    extracted = {
        match.group(1).lower(): match.group(0).strip()
        for match in pattern.finditer(sql)
    }

    if set(extracted) != set(EXPECTED_VIEWS):
        print("ERROR: The expected four view definitions were not found.")
        print(f"Found: {sorted(extracted)}")
        sys.exit(1)

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    for view_name, filename in EXPECTED_VIEWS.items():
        output_file = OUTPUT_DIR / filename

        content = (
            f"-- HealthTech Analytics\n"
            f"-- Self-service analytical view: {view_name}\n"
            f"-- Source: sql/improvements/01_analyst_views.sql\n\n"
            f"{extracted[view_name]}\n"
        )

        output_file.write_text(content, encoding="utf-8")
        print(f"Created: {output_file.relative_to(PROJECT_ROOT)}")

    print(f"\nSuccessfully exported {len(extracted)} analyst views.")


if __name__ == "__main__":
    main()
