/**
 * generate-test-excel.js
 * Creates a sample attendance Excel file for testing the Excel upload feature.
 * Output: test-attendance.xlsx in the Backend folder.
 */
import XLSX from "xlsx";

// Enrollment numbers from seed.js + insert-users.js
// Mix of Present and Absent to properly test the feature
const rows = [
  ["Enrollment Number", "Status"],      // header row (skipped by parser)
  ["AIML2024001",   "Present"],         // Kuldeep Soni
  ["0818CL231036",  "Present"],         // Krishna Kavishwar
  ["0818CL231020",  "Absent"],          // Deepanshu Gupta
  ["0818CL231001",  "Present"],         // Priya Patel
  ["0818CL231002",  "Absent"],          // Rahul Verma
  ["0818CL231003",  "Present"],         // Anjali Singh
  ["0818CL231004",  "Present"],         // Amit Kumar
  ["0818CL231005",  "Absent"],          // Pooja Joshi
  ["0818CL231006",  "Present"],         // Vikash Yadav
  ["0818CL231007",  "Present"],         // Neha Mishra
  ["0818CL231008",  "Absent"],          // Rohit Malhotra
  ["0818CL231009",  "Present"],         // Sakshi Tiwari
];

const ws = XLSX.utils.aoa_to_sheet(rows);

// Column widths for readability
ws["!cols"] = [{ wch: 22 }, { wch: 12 }];

const wb = XLSX.utils.book_new();
XLSX.utils.book_append_sheet(wb, ws, "Attendance");

XLSX.writeFile(wb, "test-attendance.xlsx");

console.log("Created: test-attendance.xlsx");
console.log(`  ${rows.length - 1} students  |  ${rows.filter(r => r[1] === "Present").length - 0} present  |  ${rows.filter(r => r[1] === "Absent").length} absent`);
console.log("\nStudent breakdown:");
rows.slice(1).forEach(([enroll, status]) => {
  console.log(`  ${enroll.padEnd(16)} → ${status}`);
});
