/*
 * prepare-data.js  (FranchiseOps Hub seed data preparation)
 *
 * What it does
 *  1. Asks your org (through the Salesforce CLI) for the IDs it needs:
 *       - the five persona users, found by their ROLE name
 *       - the three Franchise_Outlet__c record types
 *  2. Replaces the {{PLACEHOLDERS}} in every file in ./templates
 *  3. Writes the finished files to ./out      (headers for Data Loader)
 *     and to ./out-cli                        (headers for "sf data upsert bulk")
 *
 * Run it from the repository root:
 *     node scripts/data/prepare-data.js
 *     node scripts/data/prepare-data.js --org franchiseops-dev
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

const argIndex = process.argv.indexOf('--org');
const ORG = argIndex > -1 ? process.argv[argIndex + 1] : 'franchiseops-dev';
const TEMPLATES = path.join(__dirname, 'templates');
const OUT_DL = path.join(__dirname, 'out');
const OUT_CLI = path.join(__dirname, 'out-cli');

// Role name (set up in Phase P5) -> placeholder used inside the CSV templates
const ROLE_TO_PLACEHOLDER = {
  'VP Franchise Operations': 'USER_VP',
  'Regional Expansion Manager North': 'USER_NORTH',
  'Regional Expansion Manager South': 'USER_SOUTH',
  'Field Quality Auditor': 'USER_AUDITOR',
  'Finance and Royalty Controller': 'USER_FINANCE'
};
// Record type developer name -> placeholder
const RT_TO_PLACEHOLDER = {
  Flagship_Store: 'RT_FLAGSHIP',
  Express_Kiosk: 'RT_EXPRESS',
  Cloud_Kitchen: 'RT_CLOUD'
};

/** Runs a SOQL query through the CLI and returns the record array. */
function query(soql) {
  const cmd = `sf data query --query "${soql}" --target-org ${ORG} --json`;
  let raw;
  try {
    raw = execSync(cmd, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
  } catch (e) {
    // The CLI prints its JSON error on stdout even when it exits with a failure code.
    raw = e.stdout ? e.stdout.toString() : '';
    if (!raw) { console.error('Could not run the Salesforce CLI. Is "sf" installed and is the org alias correct?'); process.exit(1); }
  }
  const parsed = JSON.parse(raw);
  if (parsed.status !== 0) { console.error('Query failed: ' + (parsed.message || raw)); process.exit(1); }
  return parsed.result.records;
}

/** Builds the placeholder -> value map from the org. */
function buildValues() {
  const values = {};
  const users = query('SELECT Id, UserRole.Name FROM User WHERE IsActive = true AND UserRoleId != null');
  for (const u of users) {
    const key = ROLE_TO_PLACEHOLDER[u.UserRole && u.UserRole.Name];
    if (key) values[key] = u.Id;
  }
  const rts = query("SELECT Id, DeveloperName FROM RecordType WHERE SobjectType = 'Franchise_Outlet__c' AND IsActive = true");
  for (const rt of rts) {
    const key = RT_TO_PLACEHOLDER[rt.DeveloperName];
    if (key) values[key] = rt.Id;
  }
  const wanted = [...Object.values(ROLE_TO_PLACEHOLDER), ...Object.values(RT_TO_PLACEHOLDER)];
  const missing = wanted.filter((k) => !values[k]);
  if (missing.length) {
    console.error('Missing values from the org: ' + missing.join(', '));
    console.error('Check that each persona user is Active and has the exact role name, and that the three outlet record types exist.');
    process.exit(1);
  }
  return values;
}

/** Splits one CSV line into fields (handles quotes and commas inside quotes). */
function splitCsvLine(line) {
  const fields = []; let cur = ''; let inQuotes = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (inQuotes) {
      if (ch === '"' && line[i + 1] === '"') { cur += '"'; i++; }
      else if (ch === '"') inQuotes = false;
      else cur += ch;
    } else if (ch === '"') inQuotes = true;
    else if (ch === ',') { fields.push(cur); cur = ''; }
    else cur += ch;
  }
  fields.push(cur);
  return fields;
}

/** "Franchisee__r:Account:Franchisee_Code__c" -> "Franchisee__r.Franchisee_Code__c" (CLI bulk format). */
function toCliHeader(header) {
  return header.split(',').map((h) => {
    const parts = h.split(':');
    return parts.length === 3 ? `${parts[0]}.${parts[2]}` : h;
  }).join(',');
}

function main() {
  fs.mkdirSync(OUT_DL, { recursive: true });
  fs.mkdirSync(OUT_CLI, { recursive: true });
  const values = buildValues();
  const files = fs.readdirSync(TEMPLATES).filter((f) => f.endsWith('.csv')).sort();
  console.log(`Org: ${ORG}`);
  for (const file of files) {
    let text = fs.readFileSync(path.join(TEMPLATES, file), 'utf8');
    text = text.replace(/\{\{([A-Z_]+)\}\}/g, (m, key) => values[key] || m);
    const leftover = text.match(/\{\{[A-Z_]+\}\}/g);
    if (leftover) { console.error(`Unresolved placeholder in ${file}: ${[...new Set(leftover)].join(', ')}`); process.exit(1); }
    fs.writeFileSync(path.join(OUT_DL, file), text, 'utf8');
    const lines = text.split('\n');
    lines[0] = toCliHeader(lines[0]);
    fs.writeFileSync(path.join(OUT_CLI, file), lines.join('\n'), 'utf8');
    const dataRows = text.split('\n').filter((l) => l.trim() !== '').length - 1;
    console.log(`  ${file.padEnd(46)} ${String(dataRows).padStart(4)} rows`);
  }
  console.log('Done. Load the files from ./out with Data Loader (the two *_diw files are for the Data Import Wizard).');
}
main();
