// Adds the names in data/daily/*.csv to the live Firestore `names` collection.
// Run by .github/workflows/import-daily-names.yml when a daily file is pushed.
//
//   cd functions
//   node scripts/import-daily.js --dry-run   # show what would be added
//   node scripts/import-daily.js             # write
//
// Only ADDS names. A row is skipped if its id already exists in `names` or
// `name_drafts`, or if its Latin name / a spelling / its Ge'ez spelling is
// already used by a live name, so edits made in the admin app are never
// overwritten. Safe to re-run.
//
// Credentials: FIREBASE_SERVICE_ACCOUNT (the key's JSON, as in GitHub
// Actions), GOOGLE_APPLICATION_CREDENTIALS, or functions/service-account.json.
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { initializeApp, cert, applicationDefault } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");

const PROJECT_ID = "habesha-baby-names";
const DAILY_DIR = path.resolve(__dirname, "../../data/daily");
const KEY_PATH = path.resolve(__dirname, "../service-account.json");
const LISTS = ["spellings", "languages", "faiths", "themes", "nicknames", "similar", "famous"];
const BOOLS = ["easy_abroad", "verified", "modern"];
const INTS = ["syllables", "popularity"];
const dryRun = process.argv.includes("--dry-run");

function credential() {
  if (process.env.FIREBASE_SERVICE_ACCOUNT) {
    return cert(JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT));
  }
  if (process.env.GOOGLE_APPLICATION_CREDENTIALS) return applicationDefault();
  if (fs.existsSync(KEY_PATH)) return cert(require(KEY_PATH));
  console.error("No credentials: set the FIREBASE_SERVICE_ACCOUNT secret.");
  process.exit(1);
}

/** RFC 4180 CSV: quoted fields, "" escapes, commas/newlines inside quotes. */
function parseCsv(text) {
  text = text.replace(/^﻿/, "");
  const rows = [];
  let row = [], field = "", q = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) {
      if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (c === '"') q = false;
      else field += c;
    } else if (c === '"') q = true;
    else if (c === ",") { row.push(field); field = ""; }
    else if (c === "\n" || c === "\r") {
      if (c === "\r" && text[i + 1] === "\n") i++;
      row.push(field); field = "";
      if (row.some((f) => f !== "")) rows.push(row);
      row = [];
    } else field += c;
  }
  row.push(field);
  if (row.some((f) => f !== "")) rows.push(row);
  const [header, ...body] = rows;
  return body.map((r) => Object.fromEntries(header.map((h, i) => [h, r[i] ?? ""])));
}

function toDoc(r) {
  const d = { ...r };
  for (const f of LISTS) d[f] = (r[f] || "").split("|").map((s) => s.trim()).filter(Boolean);
  for (const f of BOOLS) d[f] = r[f] === "true";
  for (const f of INTS) d[f] = parseInt(r[f], 10) || 0;
  d.audio_url = r.audio_url ? r.audio_url : null;
  d.pronunciation = r.pronunciation || null;
  return d;
}

const norm = (s) => (s || "").toLowerCase().replace(/[^a-z]/g, "");

async function main() {
  const files = fs.existsSync(DAILY_DIR)
    ? fs.readdirSync(DAILY_DIR).filter((f) => f.endsWith(".csv")).sort()
    : [];
  const rows = [];
  for (const f of files) {
    for (const r of parseCsv(fs.readFileSync(path.join(DAILY_DIR, f), "utf8"))) {
      rows.push([f, r]);
    }
  }
  console.log(`${rows.length} rows in ${files.length} daily file(s).`);

  initializeApp({ credential: credential(), projectId: PROJECT_ID });
  const db = getFirestore();
  const [live, drafts] = await Promise.all([
    db.collection("names").get(),
    db.collection("name_drafts").select().get(),
  ]);
  const ids = new Set([...live.docs, ...drafts.docs].map((d) => d.id));
  const forms = new Map();
  const geez = new Map();
  for (const d of live.docs) {
    const n = d.data();
    for (const s of [n.name_latin, ...(n.spellings || [])]) {
      if (norm(s)) forms.set(norm(s), d.id);
    }
    if (n.name_geez) geez.set(n.name_geez, d.id);
  }

  const add = [];
  let already = 0;
  for (const [file, r] of rows) {
    if (!r.id || !r.name_latin || !["girl", "boy", "unisex"].includes(r.gender)) {
      console.log(`  skip   ${file}: bad row ${JSON.stringify(r.id)}`);
      continue;
    }
    if (ids.has(r.id)) { already++; continue; }
    const clash =
      [r.name_latin, ...r.spellings.split("|")].map(norm).find((n) => n && forms.has(n));
    if (clash || geez.has(r.name_geez)) {
      console.log(`  skip   ${r.id}: same name as ${forms.get(clash) ?? geez.get(r.name_geez)}`);
      continue;
    }
    const doc = toDoc(r);
    add.push(doc);
    ids.add(r.id);
    for (const s of [doc.name_latin, ...doc.spellings]) forms.set(norm(s), r.id);
    geez.set(doc.name_geez, r.id);
  }
  console.log(`${live.size} live names. ${already} already in Firestore, ${add.length} to add.`);
  for (const d of add) console.log(`  add    ${d.id}`);
  if (dryRun) { console.log("Dry run — nothing written."); return; }

  const now = Timestamp.now();
  for (let i = 0; i < add.length; i += 400) {
    const batch = db.batch();
    for (const d of add.slice(i, i + 400)) {
      batch.set(db.collection("names").doc(d.id), { ...d, deleted: false, updated_at: now });
    }
    await batch.commit();
  }
  console.log(add.length ? `Added ${add.length} names.` : "Nothing to add.");
}

main().catch((e) => {
  console.error(e.message ?? e);
  process.exit(1);
});
