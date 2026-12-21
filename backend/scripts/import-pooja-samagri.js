import 'dotenv/config';
import pg from 'pg';
import XLSX from 'xlsx';

const { Pool } = pg;
const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const normalizedIndex = args.indexOf('--normalized');
const normalizedPath = normalizedIndex >= 0 ? args[normalizedIndex + 1] : null;
const positional = args.filter((arg, index) => {
  if (arg === '--dry-run' || index === normalizedIndex) return false;
  return normalizedIndex < 0 || index !== normalizedIndex + 1;
});
const vaidhikaPath = positional[0];
const poojaPath = positional[1];
const requiredEnv = ['DATABASE_URL'];
const missingEnv = requiredEnv.filter((key) => !process.env[key]);
if (!dryRun && missingEnv.length) {
  throw new Error(`Missing required environment variables: ${missingEnv.join(', ')}`);
}
if (normalizedIndex >= 0 && !normalizedPath) {
  throw new Error('Provide the workbook path after --normalized.');
}
if (!normalizedPath && (!vaidhikaPath || !poojaPath)) {
  throw new Error('Usage: npm run import-pooja-samagri -- <vaidhika-workbook.xlsx> <pooja-samagri-workbook.xlsx> [--dry-run], or use --normalized <pooja-database-schema.xlsx>.');
}

function normalize(value) {
  return String(value ?? '').normalize('NFKC').trim().replace(/\s+/gu, ' ');
}

function normalizeKey(value) {
  return normalize(value).toLocaleLowerCase();
}

function readRows(path, sheetName) {
  const workbook = XLSX.readFile(path, { cellDates: false });
  const sheet = workbook.Sheets[sheetName];
  if (!sheet) throw new Error(`The workbook does not contain a "${sheetName}" sheet.`);
  return XLSX.utils.sheet_to_json(sheet, { header: 1, defval: '', raw: false });
}

function readTable(path, sheetName, requiredColumns) {
  const rows = readRows(path, sheetName);
  const headers = (rows[0] || []).map((value) => normalize(value).toLowerCase());
  const indexes = Object.fromEntries(
    requiredColumns.map((column) => [column, headers.indexOf(column.toLowerCase())]),
  );
  const missing = requiredColumns.filter((column) => indexes[column] < 0);
  if (missing.length) {
    throw new Error(`The ${sheetName} sheet is missing required columns: ${missing.join(', ')}.`);
  }
  return rows.slice(1).filter((row) => row.some((value) => normalize(value))).map((row) =>
    Object.fromEntries(requiredColumns.map((column) => [column, normalize(row[indexes[column]])])),
  );
}

function buildNormalizedRecords(path) {
  const poojas = readTable(path, 'Pooja_Master', [
    'Pooja_ID', 'Pooja_Name', 'Category', 'Description', 'Active',
  ]).filter((row) => row.Pooja_ID && row.Pooja_Name && normalizeKey(row.Pooja_ID) !== 'sample');
  const items = readTable(path, 'Item_Master', [
    'Item_ID', 'Item_Name', 'Unit', 'Category', 'Remarks',
  ]).filter((row) => row.Item_ID && row.Item_Name && normalizeKey(row.Item_ID) !== 'sample');
  const relations = readTable(path, 'Pooja_Items', [
    'Pooja_Item_ID', 'Pooja_ID', 'Item_ID', 'Quantity', 'Notes',
  ]).filter((row) => row.Pooja_ID && row.Item_ID && normalizeKey(row.Pooja_Item_ID) !== 'sample');

  if (!poojas.length || !items.length || !relations.length) {
    throw new Error('The normalized workbook has no pooja, item, and relationship records yet; populate Pooja_Master, Item_Master, and Pooja_Items before importing.');
  }
  if (new Set(poojas.map((row) => row.Pooja_ID)).size !== poojas.length ||
      new Set(items.map((row) => row.Item_ID)).size !== items.length) {
    throw new Error('The normalized workbook contains duplicate Pooja_ID or Item_ID values.');
  }

  const itemsById = new Map(items.map((item) => [item.Item_ID, item]));
  const poojasById = new Map(poojas.map((pooja) => [pooja.Pooja_ID, pooja]));
  const recordsById = new Map(poojas.map((pooja) => [pooja.Pooja_ID, {
    name: pooja.Pooja_Name,
    category: pooja.Category,
    description: pooja.Description,
    items: [],
  }]));
  for (const relation of relations) {
    const pooja = poojasById.get(relation.Pooja_ID);
    const item = itemsById.get(relation.Item_ID);
    if (!pooja || !item) {
      throw new Error('A Pooja_Items row references an unknown Pooja_ID or Item_ID.');
    }
    const record = recordsById.get(pooja.Pooja_ID);
    if (/^(false|0|no)$/i.test(pooja.Active)) continue;
    record.items.push({
      id: relation.Pooja_Item_ID,
      name: item.Item_Name,
      quantity: [relation.Quantity, item.Unit].filter(Boolean).join(' ') || 'As Required',
      category: item.Category || 'Samagri',
      notes: relation.Notes || item.Remarks,
    });
  }

  const records = [...recordsById.values()].filter((record) => record.items.length > 0);
  if (records.length !== poojas.filter((pooja) => !/^(false|0|no)$/i.test(pooja.Active)).length) {
    throw new Error('Every active Pooja_Master row must have at least one linked Pooja_Items row.');
  }
  return records;
}

function buildLegacyRecords(vaidhikaWorkbookPath, supplementaryPath) {
  const masterRows = readRows(vaidhikaWorkbookPath, 'All Poojas');
  const poojaNames = masterRows.map((row) => normalize(row[1])).filter(Boolean);
  if (!poojaNames.length || new Set(poojaNames.map(normalizeKey)).size !== poojaNames.length) {
    throw new Error('The Vaidhika workbook has no pooja list or contains duplicate names.');
  }

  const masterByKey = new Map(poojaNames.map((name) => [normalizeKey(name), name]));
  const itemRows = readRows(vaidhikaWorkbookPath, 'Items');
  const itemsByPooja = new Map(poojaNames.map((name) => [name, []]));
  let currentPooja = null;
  for (const row of itemRows) {
    const first = normalize(row[0]);
    const second = normalize(row[1]);
    const matchedName = masterByKey.get(normalizeKey(first));
    if (matchedName) {
      currentPooja = matchedName;
      continue;
    }
    if (!currentPooja || !first || !second || normalizeKey(first) === 'item') continue;
    itemsByPooja.get(currentPooja).push({ name: first, quantity: second });
  }

  const supplementalRows = readRows(supplementaryPath, 'Clean Pooja Entries');
  const headers = (supplementalRows[0] || []).map(normalize);
  const nameIndex = headers.findIndex((header) => /pooja name/i.test(header));
  const itemIndex = headers.findIndex((header) => /samagri/i.test(header));
  const quantityIndex = headers.findIndex((header) => /quantity|ಪ್ರಮಾಣ/i.test(header));
  const unitIndex = headers.findIndex((header) => /unit|ಘಟಕ/i.test(header));
  let supplementalCount = 0;
  if (nameIndex >= 0 && itemIndex >= 0) {
    let currentName = null;
    for (const row of supplementalRows.slice(1)) {
      const candidateName = normalize(row[nameIndex]);
      if (candidateName) currentName = masterByKey.get(normalizeKey(candidateName)) || null;
      const itemName = normalize(row[itemIndex]);
      if (!currentName || !itemName) continue;
      const quantity = quantityIndex >= 0 ? normalize(row[quantityIndex]) : '';
      const unit = unitIndex >= 0 ? normalize(row[unitIndex]) : '';
      const formattedQuantity = [quantity, unit].filter(Boolean).join(' ');
      itemsByPooja.get(currentName).push({
        name: itemName,
        quantity: formattedQuantity || 'As Required',
      });
      supplementalCount += 1;
    }
  }

  const records = poojaNames.map((name, index) => {
    const seen = new Set();
    const items = (itemsByPooja.get(name) || []).filter((item) => {
      const key = `${normalizeKey(item.name)}|${normalizeKey(item.quantity)}`;
      if (seen.has(key)) return false;
      seen.add(key);
      return true;
    });
    if (!items.length) {
      throw new Error(`The Vaidhika workbook has no samagri items for a listed pooja (row ${index + 3}).`);
    }
    return { name, items };
  });
  return { records, supplementalCount, source: 'Vaidhika workbook' };
}

const { records, supplementalCount = 0, source } = normalizedPath
  ? { records: buildNormalizedRecords(normalizedPath), source: 'normalized schema workbook' }
  : buildLegacyRecords(vaidhikaPath, poojaPath);

if (dryRun) {
  const itemCount = records.reduce((sum, record) => sum + record.items.length, 0);
  console.log(`Validated ${records.length} poojas and ${itemCount} samagri items from the ${source}; ${supplementalCount} rows came from the supplementary workbook. No database changes were made.`);
  if (!normalizedPath && supplementalCount === 0) {
    console.warn('The supplementary workbook has no structured rows in "Clean Pooja Entries"; its OCR notes were not imported.');
  }
  process.exit(0);
}

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DATABASE_SSL === 'false' ? false : { rejectUnauthorized: true },
});
const connection = await pool.connect();
try {
  await connection.query('BEGIN');
  const databasePoojas = await connection.query(
    'SELECT id, pooja_name FROM public.poojas',
  );
  const databaseByName = new Map();
  for (const pooja of databasePoojas.rows) {
    const key = normalizeKey(pooja.pooja_name);
    const matches = databaseByName.get(key) || [];
    matches.push(pooja);
    databaseByName.set(key, matches);
  }

  for (const record of records) {
    const matches = databaseByName.get(normalizeKey(record.name)) || [];
    if (matches.length !== 1) {
      throw new Error(
        'Every workbook pooja must match exactly one public.poojas row by name; no samagri was imported.',
      );
    }
    const samagriItems = record.items.map((item, index) => ({
      id: item.id || `workbook-${index + 1}`,
      name: item.name,
      nameKn: item.name,
      quantity: item.quantity,
      quantityKn: item.quantity,
      category: item.category || 'Samagri',
      price: 0,
      optional: false,
      notes: item.notes || null,
    }));
    await connection.query(
      `UPDATE public.poojas
       SET samagri_items = $1::jsonb,
           category = COALESCE(NULLIF($2, ''), category),
           description = COALESCE(NULLIF($3, ''), description)
       WHERE id = $4`,
      [JSON.stringify(samagriItems), record.category || '', record.description || '', matches[0].id],
    );
  }
  await connection.query('COMMIT');
  console.log(`Imported samagri for ${records.length} poojas from the ${source}.`);
  if (!normalizedPath && supplementalCount === 0) {
    console.warn('The supplementary workbook has no structured rows in "Clean Pooja Entries"; its OCR notes were not imported.');
  }
} catch (error) {
  await connection.query('ROLLBACK');
  throw error;
} finally {
  connection.release();
  await pool.end();
}
