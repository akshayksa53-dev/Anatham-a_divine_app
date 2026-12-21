import xlsx from 'xlsx';
import fs from 'fs';

const wb3 = xlsx.readFile('C:/Users/aksha/Downloads/Vaidhika_Sambhara_Workbook.xlsx');
const allPoojasSheet = xlsx.utils.sheet_to_json(wb3.Sheets['All Poojas']);
console.log('--- ALL POOJAS IN VAIDHIKA SAMBHARA WORKBOOK ---');
console.log(allPoojasSheet);

const itemsSheet = xlsx.utils.sheet_to_json(wb3.Sheets['Items']);
console.log('\n--- SAMPLE ITEMS ---');
console.log(itemsSheet.slice(0, 30));

const catalog = fs.readFileSync('./lib/data/anantham_catalog.dart', 'utf8');
const catalogPoojasMatch = catalog.match(/id:\s*"pooja-[^"]+"/g);
console.log('\n--- CATALOG POOJAS COUNT ---', catalogPoojasMatch ? catalogPoojasMatch.length : 0);
