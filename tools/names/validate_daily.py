#!/usr/bin/env python3
"""Checks a new daily names CSV before it is committed.

    python3 tools/names/validate_daily.py data/daily/2026-12-05.csv

Compares it with every name already known: data/names.csv (Firestore export)
and the other files in data/daily/. Exits 1 and lists every problem if
anything is wrong. --fix removes `similar` ids that don't exist, which is the
only thing it fixes on its own.
"""
import csv, glob, os, re, sys

HEADER = ("id,name_latin,name_geez,spellings,gender,languages,faiths,meaning_en,meaning_am,"
          "themes,pronunciation,audio_url,syllables,easy_abroad,origin_en,origin_am,nicknames,"
          "similar,famous,verified,popularity,modern").split(",")
ALLOWED = {
    "gender": {"girl", "boy", "unisex"},
    "languages": {"amharic", "tigrinya", "oromo"},
    "faiths": {"orthodox", "protestant", "catholic", "muslim", "neutral"},
    "themes": {"nature", "faith", "peace", "love", "light", "hope", "strength", "joy",
               "life", "virtue", "history"},
}
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
norm = lambda s: re.sub(r"[^a-z]", "", s.lower())


def read(path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def known(exclude):
    rows = read(os.path.join(ROOT, "data", "names.csv"))
    for p in sorted(glob.glob(os.path.join(ROOT, "data", "daily", "*.csv"))):
        if os.path.abspath(p) != os.path.abspath(exclude):
            rows += read(p)
    return rows


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    fix = "--fix" in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    path = args[0]
    with open(path, encoding="utf-8", newline="") as f:
        raw = list(csv.reader(f))
    errors = []
    if raw[0] != HEADER:
        errors.append("header is not the 22-column header")
    for i, r in enumerate(raw[1:], 2):
        if len(r) != 22:
            errors.append(f"line {i}: {len(r)} columns, expected 22")
    if errors:
        print("\n".join(errors)); sys.exit(1)

    new = read(path)
    old = known(path)
    old_ids = {r["id"] for r in old}
    forms, geez = {}, {}
    for r in old:
        for s in [r["name_latin"]] + r["spellings"].split("|"):
            if s:
                forms.setdefault(norm(s), r["id"])
        geez.setdefault(r["name_geez"], r["id"])
    all_ids = old_ids | {r["id"] for r in new}

    seen_ids, seen_forms, seen_geez = set(), {}, {}
    for r in new:
        i = r["id"]
        e = lambda msg: errors.append(f"{i}: {msg}")
        if not re.fullmatch(r"[a-z0-9-]+", i): e("id must be lowercase a-z, 0-9, -")
        if i in old_ids: e("id already exists")
        if i in seen_ids: e("id repeated in this file")
        seen_ids.add(i)
        for s in [r["name_latin"]] + r["spellings"].split("|"):
            if not s: continue
            n = norm(s)
            if n in forms: e(f"'{s}' clashes with existing name {forms[n]}")
            if n in seen_forms and seen_forms[n] != i: e(f"'{s}' clashes with {seen_forms[n]} in this file")
            seen_forms[n] = i
        if r["name_geez"] in geez: e(f"Ge'ez {r['name_geez']} clashes with {geez[r['name_geez']]}")
        if r["name_geez"] in seen_geez: e(f"Ge'ez repeated in this file ({seen_geez[r['name_geez']]})")
        seen_geez[r["name_geez"]] = i
        if not r["name_geez"] or re.search(r"[A-Za-z]", r["name_geez"]): e("name_geez must be Ge'ez script only")
        if not r["meaning_am"] or re.search(r"[A-Za-z]", r["meaning_am"]): e("meaning_am must be Ge'ez script")
        if r["gender"] not in ALLOWED["gender"]: e(f"bad gender {r['gender']}")
        for col in ("languages", "faiths", "themes"):
            vals = [v for v in r[col].split("|") if v]
            if col != "themes" and not vals: e(f"{col} is empty")
            bad = [v for v in vals if v not in ALLOWED[col]]
            if bad: e(f"bad {col}: {bad}")
        w = len(r["meaning_en"].split())
        if not 1 <= w <= 10: e(f"meaning_en has {w} words (1-10)")
        if r["audio_url"]: e("audio_url must be empty")
        if r["verified"] != "false": e("verified must be false")
        for col, lo, hi in (("syllables", 1, 12), ("popularity", 0, 100)):
            if not r[col].isdigit() or not lo <= int(r[col]) <= hi: e(f"{col} must be {lo}-{hi}")
        for col in ("easy_abroad", "modern"):
            if r[col] not in ("true", "false"): e(f"{col} must be true/false")
        if not r["pronunciation"]: e("pronunciation is empty")
        missing = [s for s in r["similar"].split("|") if s and s not in all_ids]
        if missing:
            if fix:
                r["similar"] = "|".join(s for s in r["similar"].split("|") if s and s in all_ids)
            else:
                e(f"similar ids don't exist: {missing}")

    if fix and not errors:
        with open(path, "w", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=HEADER, lineterminator="\n")
            w.writeheader(); w.writerows(new)
    if errors:
        print(f"{len(errors)} problem(s):"); print("\n".join(errors)); sys.exit(1)
    print(f"OK: {len(new)} new names ({sum(r['gender']=='girl' for r in new)} girls, "
          f"{sum(r['gender']=='boy' for r in new)} boys, {sum(r['gender']=='unisex' for r in new)} unisex). "
          f"Total known after this: {len(old) + len(new)}.")


if __name__ == "__main__":
    main()
