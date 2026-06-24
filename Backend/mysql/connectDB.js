import mysql from 'mysql2/promise'; 
// 1 : Create a connection to the database
const db = await mysql.createConnection({
    host: 'localhost',
    user: 'saisa',
    password: 'saisa@123',
    database: 'users'
})

// console.log("MySQL Connected Successfully...");

// 2 : Create a database if it doesn't exist

// await db.execute("CREATE DATABASE IF NOT EXISTS users");
// console.log(await db.execute("SHOW DATABASES"));

// 3 : Create a table schema for students table: stores student details

await db.execute(`
  CREATE TABLE IF NOT EXISTS students (
    name VARCHAR(255) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    enrollment_number VARCHAR(100) UNIQUE PRIMARY KEY,
    role ENUM('student', 'eventfaculty', 'class-coordinator') DEFAULT 'student',
    password VARCHAR(255)
  )
`);

// console.log("Table 'students' ensured to exist.");

// await db.execute(
//   "INSERT INTO students (name, email, enrollment_number) VALUES (?, ?, ?), (?, ?, ?), (?, ?, ?)",
//   [
//     "Kuldeep Soni", "kuldeepsoniaiml2023@indoreinstitute.com", "0818CL231037",
//     "Krishna Kavishwar", "krishnakavishwaraiml2023@indoreinstitute.com", "0818CL231036",
//     "Deepanshu Gupta", "deepanshuguptaaiml2023@indoreinstitute.com", "0818CL231020"
//   ]
// );
// console.log("Sample data inserted into 'students' table.");

// await db.execute("ALTER TABLE students ADD COLUMN role VARCHAR(50) DEFAULT 'student'");
// await db.execute("UPDATE students SET role = 'student'");

// console.log("Column 'role' added to 'students' table and default values set.");

// await db.execute(`
//   ALTER TABLE students 
//   ADD COLUMN role ENUM('student', 'eventfaculty', 'class-coordinator') DEFAULT 'student'
// `);

try {
  // await db.execute(`
  //   ALTER TABLE students 
  //   ADD COLUMN password VARCHAR(255) NULL
  // `);

  console.log("Column 'password' ensured to exist.");
} catch (err) {
  if (!err.message.includes("Duplicate")) {
    console.log("Password field already exists.");
  }
}

// await db.execute(
//   `UPDATE students
//    SET password = 
//      CASE enrollment_number
//        WHEN '0818CL231037' THEN 'Kuldeep@123'
//        WHEN '0818CL231036' THEN 'Krishna@123'
//        WHEN '0818CL231020' THEN 'Deepanshu@123'
//        ELSE password
//      END`
// );

// console.log("Passwords updated successfully!");
// await db.execute("DELETE FROM students");
// console.log("All old users deleted.");


// 1. Add id column
// await db.execute(`
//   ALTER TABLE students
//   ADD COLUMN id INT AUTO_INCREMENT PRIMARY KEY FIRST
// `);

// 2. Drop primary key (old)
// await db.execute(`
//   ALTER TABLE students
//   DROP PRIMARY KEY
// `);

// 3. Make enrollment number nullable + unique
// await db.execute(`
//   ALTER TABLE students
//   MODIFY enrollment_number VARCHAR(100) NULL UNIQUE
// `);




console.log(await db.execute("SELECT * FROM students"))


export default db;

