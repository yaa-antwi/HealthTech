#!/usr/bin/env python3
"""
scale_up.py - build a larger copy of the HealthTech CSV extract for performance tests.

PURPOSE
  Repeat the supplied sample's reporting patterns at larger volume.
  It does NOT simulate a larger hospital network. Do not use results to claim
  how a real, bigger network would behave.

WHAT IT DOES
  - specialties, departments, providers: copied once, unchanged (fixed reference data).
  - patients, encounters, diagnoses, procedures, billing: copied FACTOR times.
  - IDs are shifted by block using the maximum found in any mapped column.

SAFETY
  - Never writes to the source folder. Stops if the output folder is not empty.
  - Re-reads its own output and compares it to the input row by row.
"""
import argparse
import filecmp
import os
import shutil
import sys

DEFAULT_FACTOR = 4
FIXED_TABLES = ["specialties", "departments", "providers"]
COPIED_TABLES = ["patients", "encounters", "diagnoses", "procedures", "billing"]
ID_KIND = {
    ("patients", "patient_id"): "patient",
    ("encounters", "encounter_id"): "encounter",
    ("encounters", "patient_id"): "patient",
    ("diagnoses", "diagnosis_id"): "diagnosis",
    ("diagnoses", "encounter_id"): "encounter",
    ("procedures", "procedure_id"): "procedure",
    ("procedures", "encounter_id"): "encounter",
    ("billing", "billing_id"): "billing",
    ("billing", "encounter_id"): "encounter",
}
PRIMARY_KEY = {
    "patients": "patient_id", "encounters": "encounter_id",
    "diagnoses": "diagnosis_id", "procedures": "procedure_id",
    "billing": "billing_id",
}
REFERENCES = [
    ("encounters", "patient_id", "patients", "patient_id", True),
    ("encounters", "provider_id", "providers", "provider_id", False),
    ("diagnoses", "encounter_id", "encounters", "encounter_id", True),
    ("procedures", "encounter_id", "encounters", "encounter_id", True),
    ("procedures", "provider_id", "providers", "provider_id", False),
    ("billing", "encounter_id", "encounters", "encounter_id", True),
]
class ScaleError(Exception): pass

def split_fields(text):
    fields, start, in_q, i, n = [], 0, False, 0, len(text)
    while i < n:
        c = text[i]
        if in_q:
            if c == '"':
                if i + 1 < n and text[i + 1] == '"': i += 1
                else: in_q = False
        elif c == '"': in_q = True
        elif c == ',':
            fields.append(text[start:i]); start = i + 1
        i += 1
    fields.append(text[start:])
    return fields

def iter_records(path):
    with open(path, "r", encoding="utf-8", newline="\n") as f:
        pending = None
        for piece in f:
            line = piece[:-1] if piece.endswith("\n") else piece
            term = "\n"
            if line.endswith("\r"): line, term = line[:-1], "\r\n"
            if pending is not None:
                pending += term_prev + line; term_prev = term
                if pending.count('"') % 2 == 0:
                    yield split_fields(pending); pending = None
            elif '"' not in line:
                if line != "": yield line.split(",")
            elif line.count('"') % 2 == 0: yield split_fields(line)
            else: pending, term_prev = line, term
        if pending is not None: raise ScaleError(f"{path}: unclosed quote at end of file")

def read_records(path): return list(iter_records(path))
def detect_newline(path):
    with open(path, "r", encoding="utf-8", newline="") as f: first = f.readline()
    return "\r\n" if first.endswith("\r\n") else "\n"
def clean_name(raw): return raw.replace("\ufeff", "").strip()
def to_int(raw, table, col, row_no):
    if raw == "": return None
    if raw.isascii() and raw.isdigit(): return int(raw)
    raise ScaleError(f"{table}.{col} row {row_no}: ID value {raw!r} is not a plain whole number")
def load_input(src):
    data = {}
    for table in FIXED_TABLES + COPIED_TABLES:
        path = os.path.join(src, table + ".csv")
        if not os.path.isfile(path): raise ScaleError(f"missing input file: {path}")
        recs = read_records(path)
        if not recs: raise ScaleError(f"{path} is empty")
        header, rows = recs[0], recs[1:]
        names = [clean_name(h) for h in header]
        for i, r in enumerate(rows, start=2):
            if len(r) != len(header): raise ScaleError(f"{path} line-record {i}: {len(r)} fields, header has {len(header)}")
        data[table] = {"header_raw": header, "names": names, "rows": rows, "nl": detect_newline(path)}
    for (table, col) in ID_KIND:
        if col not in data[table]["names"]: raise ScaleError(f"{table}.csv has no column named {col}")
    return data
def compute_shifts(data):
    maxima = {}
    for (table, col), kind in ID_KIND.items():
        idx = data[table]["names"].index(col)
        for n, r in enumerate(data[table]["rows"], start=2):
            v = to_int(r[idx], table, col, n)
            if v is not None and v > maxima.get(kind, 0): maxima[kind] = v
    return {kind: m + 1 for kind, m in maxima.items()}
def id_columns(data, table):
    return {data[table]["names"].index(c): k for (t, c), k in ID_KIND.items() if t == table}
def make_block(data, table, block, shifts):
    cols = id_columns(data, table); out = []
    for n, r in enumerate(data[table]["rows"], start=2):
        new = list(r)
        for idx, kind in cols.items():
            v = to_int(r[idx], table, data[table]["names"][idx], n)
            if v is not None: new[idx] = str(v + block * shifts[kind])
        out.append(new)
    return out
def write_output(data, shifts, factor, out):
    for table in FIXED_TABLES:
        shutil.copyfile(os.path.join(args_src, table + ".csv"), os.path.join(out, table + ".csv"))
    for table in COPIED_TABLES:
        path = os.path.join(out, table + ".csv")
        with open(path, "w", encoding="utf-8", newline="") as f:
            nl = data[table]["nl"]
            f.write(",".join(data[table]["header_raw"]) + nl)
            for block in range(factor):
                for r in make_block(data, table, block, shifts): f.write(",".join(r) + nl)
def count_orphans(child_vals, parent_set): return sum(1 for v in child_vals if v is not None and v not in parent_set)
def verify(data, shifts, factor, out):
    report = []
    for table in FIXED_TABLES:
        if not filecmp.cmp(os.path.join(args_src, table + ".csv"), os.path.join(out, table + ".csv"), shallow=False):
            raise ScaleError(f"{table}.csv was changed")
        report.append(f"OK  {table}: fixed table, byte-identical copy, {len(data[table]['rows'])} rows")
    parent_ids = {"providers": {int(r[data["providers"]["names"].index("provider_id")]) for r in data["providers"]["rows"]}}
    blank_report, orphan_out = [], {}
    for table in COPIED_TABLES:
        names = data[table]["names"]; in_rows = data[table]["rows"]; n = len(in_rows)
        cols = id_columns(data, table); pk = names.index(PRIMARY_KEY[table]); in_pk = [r[pk] for r in in_rows]
        if len(set(in_pk)) != len(in_pk) or "" in in_pk: raise ScaleError(f"{table}: input primary key is not unique/complete")
        blanks_out = [0] * len(names)
        my_refs = [(cc, pt, pc) for ct, cc, pt, pc, _ in REFERENCES if ct == table]
        orphans = {(cc, pt): 0 for cc, pt, pc in my_refs}
        keep_pk = table in ("patients", "encounters"); pk_set = set(); count = 0
        stream = iter_records(os.path.join(out, table + ".csv")); header = next(stream)
        if [clean_name(h) for h in header] != names: raise ScaleError(f"{table}: output header differs from input header")
        for i, r in enumerate(stream):
            if i >= factor * n: raise ScaleError(f"{table}: more than {factor * n} rows in output")
            block, src = divmod(i, n); s = in_rows[src]
            if len(r) != len(s): raise ScaleError(f"{table} output row {i + 2}: wrong number of fields")
            for c in range(len(s)):
                if c in cols:
                    v = to_int(s[c], table, names[c], src + 2); expected = "" if v is None else str(v + block * shifts[cols[c]])
                else: expected = s[c]
                if r[c] != expected: raise ScaleError(f"{table} output row {i + 2}, column {names[c]}: expected {expected!r}, found {r[c]!r}")
                if r[c] == "": blanks_out[c] += 1
            if keep_pk: pk_set.add(int(r[pk]))
            for cc, pt, pc in my_refs:
                raw = r[names.index(cc)]
                if raw != "" and int(raw) not in parent_ids.get(pt, ()): orphans[(cc, pt)] += 1
            count += 1
        if count != factor * n: raise ScaleError(f"{table}: expected {factor * n} rows, found {count}")
        if keep_pk: parent_ids[table] = pk_set
        for k, v in orphans.items(): orphan_out[(table,) + k] = v
        report.append(f"OK  {table}: {count} rows = {factor} x {n}; every value matches its source row; primary key unique by construction")
        for c, name in enumerate(names):
            a = sum(1 for r in in_rows if r[c] == "")
            if a or blanks_out[c]:
                if blanks_out[c] != a * factor: raise ScaleError(f"{table}.{name}: blanks {a} x {factor} != {blanks_out[c]}")
                blank_report.append(f"OK  {table}.{name}: {a} blank -> {blanks_out[c]}")
    report.append("Blank-value counts (input x factor must equal output):"); report += blank_report
    report.append("Orphan references (rows pointing at a parent that does not exist):")
    for ct, cc, pt, pc, _ in REFERENCES:
        ci = data[ct]["names"].index(cc); pi = data[pt]["names"].index(pc)
        parents = {int(r[pi]) for r in data[pt]["rows"] if r[pi] != ""}
        a = sum(1 for r in data[ct]["rows"] if r[ci] != "" and int(r[ci]) not in parents)
        b = orphan_out[(ct, cc, pt)]
        if b != a * factor: raise ScaleError(f"orphans {ct}.{cc} -> {pt}.{pc}: {a} x {factor} != {b}")
        report.append(f"OK  {ct}.{cc} -> {pt}.{pc}: {a} orphans -> {b}")
    return report
def main():
    global args_src
    p = argparse.ArgumentParser(description="Scale the HealthTech CSV extract (see file header).")
    p.add_argument("--src", default="resources/data", help="folder with the 8 sample CSVs")
    p.add_argument("--factor", type=int, default=DEFAULT_FACTOR, help=f"copies (default {DEFAULT_FACTOR})")
    p.add_argument("--out", default=None, help="output folder (default scaled_data/factor_<N>)")
    a = p.parse_args(); args_src = a.src; out = a.out or os.path.join("scaled_data", f"factor_{a.factor}")
    try:
        if a.factor < 1: raise ScaleError("factor must be 1 or more")
        if os.path.abspath(out) == os.path.abspath(a.src): raise ScaleError("output folder must not be the source folder")
        if os.path.isdir(out) and os.listdir(out): raise ScaleError(f"output folder {out} is not empty; choose another or remove it yourself")
        os.makedirs(out, exist_ok=True)
        data = load_input(a.src); shifts = compute_shifts(data)
        lines = [f"scale_up.py  factor={a.factor}  source={a.src}  output={out}", "ID shift sizes S (block k adds k*S): " + ", ".join(f"{k}={v}" for k, v in sorted(shifts.items()))]
        write_output(data, shifts, a.factor, out); lines += verify(data, shifts, a.factor, out)
        lines.append("ALL CHECKS PASSED. Next: load, then run 04_stored_twice.sql and expect factor x the sample counts.")
        with open(os.path.join(out, "scale_summary.txt"), "w", encoding="utf-8") as f: f.write("\n".join(lines) + "\n")
        print("\n".join(lines))
    except ScaleError as e:
        print("STOPPED: " + str(e), file=sys.stderr); sys.exit(1)
args_src = ""
if __name__ == "__main__": main()
