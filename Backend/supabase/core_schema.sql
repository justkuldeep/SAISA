-- SAISA core schema for Supabase (Postgres)
-- Apply this in Supabase SQL editor BEFORE running migration scripts.

create extension if not exists pgcrypto;

-- App users (independent of Supabase Auth; backend-issued JWT can continue)
create table if not exists public.app_users (
  id uuid primary key default gen_random_uuid(),
  legacy_mongo_id text unique,
  legacy_sqlite_user_id bigint unique,
  name text not null,
  email text not null unique,
  password_hash text,
  role text not null check (role in ('student','eventfaculty','coordinator')),
  enrollment_number text unique,
  department text,
  semester int check (semester between 1 and 8),
  is_active boolean not null default true,
  profile_image text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_app_users_role on public.app_users(role);
create index if not exists idx_app_users_enrollment on public.app_users(enrollment_number);

-- Events
create table if not exists public.app_events (
  id uuid primary key default gen_random_uuid(),
  legacy_mongo_id text unique,
  title text not null,
  description text not null default '',
  created_by uuid not null references public.app_users(id) on delete restrict,
  date timestamptz not null,
  venue text not null default 'TBD',
  status text not null default 'upcoming' check (status in ('upcoming','ongoing','completed','cancelled')),
  attendance_marked boolean not null default false,
  max_participants int,
  duration_days int not null default 1 check (duration_days between 1 and 30),
  assigned_faculty uuid references public.app_users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_app_events_date on public.app_events(date desc);
create index if not exists idx_app_events_status on public.app_events(status);

-- Event participants (many-to-many)
create table if not exists public.app_event_participants (
  event_id uuid not null references public.app_events(id) on delete cascade,
  user_id uuid not null references public.app_users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

-- Class/Event attendance (from Mongo Attendance model)
create table if not exists public.app_attendance (
  id uuid primary key default gen_random_uuid(),
  legacy_mongo_id text unique,
  student_id uuid not null references public.app_users(id) on delete cascade,
  marked_by uuid not null references public.app_users(id) on delete restrict,
  type text not null check (type in ('class','event')),
  event_id uuid references public.app_events(id) on delete set null,
  subject text,
  class_type text not null default 'theory' check (class_type in ('theory','practical')),
  date timestamptz not null,
  status text not null default 'present' check (status in ('present','absent','late')),
  semester int check (semester between 1 and 8),
  remarks text not null default '',
  verified boolean not null default false,
  verified_by uuid references public.app_users(id) on delete set null,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_app_attendance_student_date on public.app_attendance(student_id, date desc);
create index if not exists idx_app_attendance_type on public.app_attendance(type);
create index if not exists idx_app_attendance_event on public.app_attendance(event_id);

-- Verification requests (from Mongo VerificationRequest)
create table if not exists public.app_verification_requests (
  id uuid primary key default gen_random_uuid(),
  legacy_mongo_id text unique,
  student_id uuid not null references public.app_users(id) on delete cascade,
  event_id uuid not null references public.app_events(id) on delete cascade,
  day int not null default 1 check (day >= 1),
  reason text not null default '',
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by uuid references public.app_users(id) on delete set null,
  reviewed_at timestamptz,
  faculty_note text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (student_id, event_id, day, status)
);

create index if not exists idx_app_verification_event_status on public.app_verification_requests(event_id, status);

-- Activity/Event attendance per-day (from Mongo EventAttendance)
create table if not exists public.app_event_attendance (
  id uuid primary key default gen_random_uuid(),
  legacy_mongo_id text unique,
  student_id uuid not null references public.app_users(id) on delete cascade,
  event_id uuid not null references public.app_events(id) on delete cascade,
  day int not null default 1 check (day >= 1),
  status text not null default 'absent' check (status in ('present','absent')),
  marked_by uuid not null references public.app_users(id) on delete restrict,
  source text not null default 'manual' check (source in ('manual','excel','verification_approved')),
  verification_request_id uuid references public.app_verification_requests(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (student_id, event_id, day)
);

create index if not exists idx_app_event_attendance_event_day on public.app_event_attendance(event_id, day);

-- Notifications (from Mongo Notification)
create table if not exists public.app_notifications (
  id uuid primary key default gen_random_uuid(),
  legacy_mongo_id text unique,
  recipient_id uuid not null references public.app_users(id) on delete cascade,
  title text not null,
  message text not null,
  type text not null default 'system' check (type in ('attendance','event','system','alert')),
  is_read boolean not null default false,
  related_legacy_id text,
  related_model text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_app_notifications_recipient_read on public.app_notifications(recipient_id, is_read);

-- Activity logs (from Mongo ActivityLog)
create table if not exists public.app_activity_logs (
  id uuid primary key default gen_random_uuid(),
  legacy_mongo_id text unique,
  performed_by uuid not null references public.app_users(id) on delete restrict,
  action text not null,
  target_type text not null,
  target_legacy_id text,
  metadata jsonb not null default '{}'::jsonb,
  ip_address text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_app_activity_logs_performed on public.app_activity_logs(performed_by, created_at desc);
