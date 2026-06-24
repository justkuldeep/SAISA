-- Legacy schema generated from SQLite
-- Source: Student-data/db_v2.sqlite3
-- Tables included (prefixes): administration, ai, authentication, faculty, student

create extension if not exists pgcrypto;

create table if not exists public."legacy_administration_facultyprofile" (
  "id" bigint not null,
  "employee_id" text not null,
  "department" text not null,
  "designation" text not null,
  "contact_number" text,
  "user_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_ai_assistant_chatmessage" (
  "id" bigint not null,
  "role" text not null,
  "content" text not null,
  "timestamp" timestamptz not null,
  "session_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_ai_assistant_chatsession" (
  "id" bigint not null,
  "created_at" timestamptz not null,
  "updated_at" timestamptz not null,
  "is_active" boolean not null,
  "user_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_authentication_user" (
  "id" bigint not null,
  "name" text not null,
  "email" text not null,
  "role" text not null,
  "password" text not null,
  primary key ("id")
);

create table if not exists public."legacy_faculty_assignment" (
  "id" bigint not null,
  "title" text not null,
  "description" text,
  "branch" text not null,
  "created_at" timestamptz not null,
  "course_id" bigint not null,
  "faculty_id" bigint not null,
  "year" text,
  "attachment" text,
  "due_datetime" timestamptz,
  "submission_mode" text not null,
  primary key ("id")
);

create table if not exists public."legacy_faculty_assignmentreminderlog" (
  "id" bigint not null,
  "reminder_type" text not null,
  "sent_at" timestamptz not null,
  "assignment_id" bigint not null,
  "student_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_faculty_assignmentsubmission" (
  "id" bigint not null,
  "submitted_at" timestamptz not null,
  "grade" text,
  "feedback" text,
  "assignment_id" bigint not null,
  "student_id" bigint not null,
  "attachment" text,
  "content" text,
  primary key ("id")
);

create table if not exists public."legacy_faculty_department" (
  "id" bigint not null,
  "name" text not null,
  "code" text not null,
  "description" text,
  primary key ("id")
);

create table if not exists public."legacy_faculty_facultyassignmentreportlog" (
  "id" bigint not null,
  "report_stage" text not null,
  "sent_at" timestamptz not null,
  "assignment_id" bigint not null,
  "faculty_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_faculty_facultycourseassignment" (
  "id" bigint not null,
  "semester" text not null,
  "course_id" bigint not null,
  "faculty_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_faculty_facultyprofile" (
  "id" bigint not null,
  "designation" text not null,
  "contact_number" text,
  "address" text,
  "date_joined" date not null,
  "department_id" bigint,
  "user_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_faculty_sectioncoordinator" (
  "id" bigint not null,
  "branch" text not null,
  "section" text not null,
  "faculty_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_faculty_subjectnote" (
  "id" bigint not null,
  "title" text not null,
  "description" text,
  "branch" text not null,
  "year" text,
  "file" text not null,
  "uploaded_at" timestamptz not null,
  "course_id" bigint not null,
  "faculty_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_academicrecord" (
  "id" bigint not null,
  "semester" text not null,
  "grade" text not null,
  "marks" numeric,
  "course_id" bigint not null,
  "student_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_attendance" (
  "id" bigint not null,
  "date" date not null,
  "status" text not null,
  "course_id" bigint not null,
  "student_id" bigint not null,
  "lecture_number" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_attendanceintervention" (
  "id" bigint not null,
  "overall_attendance" numeric not null,
  "notification_sent" boolean not null,
  "date_sent" timestamptz,
  "student_id" bigint not null,
  "log_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_attendancemonitoringlog" (
  "id" bigint not null,
  "date_performed" timestamptz not null,
  "students_analyzed" bigint not null,
  "students_at_risk" bigint not null,
  "emails_sent" bigint not null,
  "reports_generated" bigint not null,
  "summary_insight" text,
  primary key ("id")
);

create table if not exists public."legacy_student_course" (
  "id" bigint not null,
  "name" text not null,
  "code" text not null,
  "description" text,
  "credits" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_enrollment" (
  "id" bigint not null,
  "semester" text not null,
  "date_enrolled" date not null,
  "course_id" bigint not null,
  "student_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_feeintervention" (
  "id" bigint not null,
  "amount_overdue" numeric not null,
  "notification_sent" boolean not null,
  "date_sent" timestamptz,
  "student_id" bigint not null,
  "log_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_feemonitoringlog" (
  "id" bigint not null,
  "date_performed" timestamptz not null,
  "students_analyzed" bigint not null,
  "overdue_students" bigint not null,
  "emails_sent" bigint not null,
  "reports_generated" bigint not null,
  "summary_insight" text,
  primary key ("id")
);

create table if not exists public."legacy_student_feerecord" (
  "id" bigint not null,
  "semester" text not null,
  "amount_due" numeric not null,
  "amount_paid" numeric not null,
  "due_date" date not null,
  "status" text not null,
  "student_id" bigint not null,
  primary key ("id")
);

create table if not exists public."legacy_student_studentprofile" (
  "id" bigint not null,
  "enrollment_number" text not null,
  "batch_year" bigint not null,
  "contact_number" text,
  "address" text,
  "date_of_birth" date,
  "user_id" bigint not null,
  "branch" text not null,
  "course_name" text not null,
  "section" text,
  "attendance_risk" boolean not null,
  "parent_email" text,
  primary key ("id")
);
