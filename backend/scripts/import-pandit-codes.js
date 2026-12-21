import 'dotenv/config';
import { createHmac } from 'node:crypto';
import pg from 'pg';
import XLSX from 'xlsx';

const { Pool } = pg;
const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const positional = args.filter((arg) => arg !== '--dry-run');
const workbookPath = positional[0];
const sheetName = positional[1] || 'Pandit Login';
const requiredEnv = ['DATABASE_URL', 'PANDIT_ACCESS_CODE_PEPPER'];
const missingEnv = requiredEnv.filter((key) => !process.env[key]);
if (!dryRun && missingEnv.length) {
  throw new Error(`Missing required environment variables: ${missingEnv.join(', ')}`);
}
if (!workbookPath) {
  throw new Error('Usage: npm run import-pandit-codes -- <path-to-xlsx> [sheet-name] [--dry-run]');
}

function normalize(value) {
  return String(value ?? '').normalize('NFKC').trim().replace(/\s+/gu, ' ');
}

function findColumn(headers, candidates) {
  return headers.findIndex((value) => {
    const header = normalize(value).toLocaleLowerCase();
    return candidates.some((candidate) => header.includes(candidate));
  });
}

const workbook = XLSX.readFile(workbookPath, { cellDates: false });
const sheet = workbook.Sheets[sheetName];
if (!sheet) {
  throw new Error(`The workbook does not contain a "${sheetName}" sheet.`);
}
const rows = XLSX.utils.sheet_to_json(sheet, { header: 1, defval: '', raw: false });
const headerIndex = rows.findIndex((row) => {
  const headers = row.map(normalize);
  return findColumn(headers, ['ಪಂಡಿತರ ಹೆಸರು', 'pandit name', 'pandit_name']) >= 0 &&
    findColumn(headers, ['ಲಾಗಿನ್ ಕೋಡ್', 'login code', 'login_code']) >= 0;
});
if (headerIndex < 0) {
  throw new Error('The workbook sheet must contain Pandit name and login code columns.');
}

const headers = rows[headerIndex].map(normalize);
const nameIndex = findColumn(headers, ['ಪಂಡಿತರ ಹೆಸರು', 'pandit name', 'pandit_name']);
const codeIndex = findColumn(headers, ['ಲಾಗಿನ್ ಕೋಡ್', 'login code', 'login_code']);
const dataRows = rows.slice(headerIndex + 1).filter((row) => row.some((value) => normalize(value)));
if (dataRows.length === 0) {
  throw new Error('The workbook sheet contains no Pandit records.');
}
const records = dataRows.map((row, index) => {
  const name = normalize(row[nameIndex]);
  const code = normalize(row[codeIndex]);
  if (!name || !/^\d{6}$/.test(code)) {
    throw new Error(`Workbook row ${headerIndex + index + 2} must have a name and a six-digit code.`);
  }
  return { name, code };
});

const normalizedNames = records.map(({ name }) => name.toLocaleLowerCase());
const codeDigests = records.map(({ code }) =>
  createHmac('sha256', process.env.PANDIT_ACCESS_CODE_PEPPER || 'dry-run-only')
    .update(code)
    .digest('hex'));
if (new Set(normalizedNames).size !== records.length) {
  throw new Error('The workbook contains duplicate Pandit names; no codes were imported.');
}
if (new Set(codeDigests).size !== records.length) {
  throw new Error('The workbook contains duplicate access codes; no codes were imported.');
}
if (dryRun) {
  console.log(`Validated ${records.length} Pandit access-code records. No database changes were made.`);
  process.exit(0);
}

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DATABASE_SSL === 'false' ? false : { rejectUnauthorized: true },
});
const connection = await pool.connect();
try {
  await connection.query('BEGIN');
  await connection.query('DELETE FROM public.pandit_login_codes');
  for (let index = 0; index < records.length; index += 1) {
    const { name } = records[index];
    const matched = await connection.query(
      `SELECT p.id
       FROM public.pandits p
       JOIN public.users u ON u.id = p.user_id
       WHERE LOWER(BTRIM(u.name)) = LOWER(BTRIM($1))
         AND u.role = 'pandit'`,
      [name],
    );
    if (matched.rowCount !== 1) {
      throw new Error(
        `Workbook row ${headerIndex + index + 2} must match exactly one database Pandit profile by name; no codes were imported.`,
      );
    }

    await connection.query(
      `INSERT INTO public.pandit_login_codes (pandit_id, code_digest, enabled, updated_at)
       VALUES ($1, $2, TRUE, NOW())`,
      [matched.rows[0].id, codeDigests[index]],
    );
  }
  await connection.query('COMMIT');
  console.log(`Imported access codes for ${records.length} Pandit profiles. Plaintext codes were not stored.`);
} catch (error) {
  await connection.query('ROLLBACK');
  throw error;
} finally {
  connection.release();
  await pool.end();
}
