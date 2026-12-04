# Daily names

Every day a scheduled Claude task adds about 25 new names here as
`data/daily/YYYY-MM-DD.csv`. Pushing a file to `main` runs
`.github/workflows/import-daily-names.yml`, which adds the new names to the
live Firestore `names` collection. It only adds new ids, and existing names are
never changed. New names are `verified=false`. To remove a bad one, delete it
in the admin app.

## Rules for each day's file (the scheduled task follows these)

- Use the same 22 columns and allowed values as `data/AI_NAMES_PROMPT.md`.
- Add 25 names. Fewer is fine if not enough good ones are left, and 0 is fine too.
  **Only use names you're confident about**: the name must be a real name used
  in Ethiopia or Eritrea (or used by Ethiopian Muslims), and you must be sure of
  its meaning and Ge'ez spelling. If you're unsure, leave the name out.
  Never invent names.
- Keep girls and boys roughly balanced: there are fewer girls' names, so lean
  towards girls. Mix sources across days: Amharic/Ge'ez, Biblical/Orthodox,
  Muslim/Arabic, Afaan Oromo, Tigrinya, modern and trending names.
- Avoid names that mean something awkward in Amharic (for example አያት
  means "grandparent" and ሃያ means "twenty").
- `similar` must only use ids that already exist. Fill in `nicknames` and
  `famous` when you know them, and leave them empty when you don't.
- Run `python3 tools/names/validate_daily.py data/daily/<date>.csv --fix`
  and fix every problem it lists. If the problem is a duplicate, drop that
  row. Only commit once it prints `OK`.
- `data/daily/log.md` tracks what each day covered, so the next day can
  choose a different area.
