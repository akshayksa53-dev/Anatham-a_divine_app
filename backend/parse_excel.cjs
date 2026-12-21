const XLSX = require('xlsx');
const wb = XLSX.readFile('C:/Users/aksha/Downloads/Pandit_List_with_Login_Codes.xlsx');
const sheet = wb.Sheets[wb.SheetNames[0]];
const data = XLSX.utils.sheet_to_json(sheet, {header: 1});
console.log(JSON.stringify(data, null, 2));
