import xlsx from 'xlsx';
import fs from 'fs';

const wb = xlsx.readFile('C:/Users/aksha/Downloads/Pandit_List_with_Login_Codes.xlsx');
const rows = xlsx.utils.sheet_to_json(wb.Sheets['Pandit Login']);
const catalog = fs.readFileSync('./lib/data/anantham_catalog.dart', 'utf8');

const list = rows.map((r, idx) => {
  const knName = r['ಪಂಡಿತರ ಹೆಸರು'].trim();
  const code = String(r['ಲಾಗಿನ್ ಕೋಡ್']).trim();
  const cat = r['ವರ್ಗ'].trim();
  let searchName = knName === 'ಸುದರ್ಶನ ಶರ್ಮ' ? 'ಸುದರ್ಶನ್ ಶರ್ಮ' : knName;
  const pos = catalog.indexOf(searchName);
  let enName = '', id = '';
  if (pos !== -1) {
    const chunk = catalog.substring(Math.max(0, pos - 300), Math.min(catalog.length, pos + 200));
    const nameMatch = chunk.match(/name:\s*"([^"]+)"/);
    const idMatch = chunk.match(/id:\s*"([^"]+)"/);
    if (nameMatch) enName = nameMatch[1];
    if (idMatch) id = idMatch[1];
  }
  return { idx: idx + 1, cat, knName, enName, id, code };
});

console.log(JSON.stringify(list, null, 2));
