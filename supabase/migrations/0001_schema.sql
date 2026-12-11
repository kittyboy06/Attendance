-- Phase 1: Core Schema for Multi-Class Attendance Management System
-- Supports: Teacher/Admin class creation & roster seeding, up to 2 CRs per class,
-- twice-daily sessions (morning/afternoon), and immutable audit logging.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Shared updated_at trigger function
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

-- 1. User profiles (stores CR & Teacher/Admin display names)
CREATE TABLE public.profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text NOT NULL CHECK (char_length(trim(full_name)) > 0),
  email text NOT NULL,
  global_role text NOT NULL DEFAULT 'cr' CHECK (global_role IN ('cr', 'admin')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 2. Classes (created by Teachers/Admins; hidden multi-class foundation)
CREATE TABLE public.classes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (char_length(trim(name)) > 0),
  year text NOT NULL CHECK (char_length(trim(year)) > 0),
  department text NOT NULL CHECK (char_length(trim(department)) > 0),
  normalized_year_dept text GENERATED ALWAYS AS (
    lower(trim(year)) || '::' || lower(trim(department))
  ) STORED,
  academic_start_date date NOT NULL,
  timezone text NOT NULL DEFAULT 'Asia/Kolkata',
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_classes_year_dept UNIQUE (normalized_year_dept)
);

CREATE TRIGGER trg_classes_updated_at
  BEFORE UPDATE ON public.classes
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 3. Class memberships (max 2 CRs per class enforced via claim_cr_seat RPC)
CREATE TABLE public.class_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('cr')),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_class_memberships_class_user UNIQUE (class_id, user_id)
);

CREATE INDEX idx_class_memberships_user_id ON public.class_memberships(user_id);
CREATE INDEX idx_class_memberships_class_id ON public.class_memberships(class_id);

-- 4. Students
CREATE TABLE public.students (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
  roll_number text NOT NULL CHECK (char_length(trim(roll_number)) > 0),
  normalized_roll_number text GENERATED ALWAYS AS (lower(trim(roll_number))) STORED,
  full_name text NOT NULL CHECK (char_length(trim(full_name)) > 0),
  enrolled_from date NOT NULL,
  enrolled_until date NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_students_class_roll UNIQUE (class_id, normalized_roll_number),
  CONSTRAINT chk_students_enrollment_dates CHECK (
    enrolled_until IS NULL OR enrolled_until >= enrolled_from
  )
);

CREATE INDEX idx_students_class_active ON public.students(class_id, is_active);

CREATE TRIGGER trg_students_updated_at
  BEFORE UPDATE ON public.students
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 5. Attendance sessions (twice daily: morning and afternoon)
CREATE TABLE public.attendance_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
  session_date date NOT NULL,
  session_slot text NOT NULL CHECK (session_slot IN ('morning', 'afternoon')),
  held boolean NOT NULL DEFAULT true,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  updated_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_attendance_sessions_class_date_slot UNIQUE (class_id, session_date, session_slot)
);

CREATE INDEX idx_attendance_sessions_class_date ON public.attendance_sessions(class_id, session_date DESC);

CREATE TRIGGER trg_attendance_sessions_updated_at
  BEFORE UPDATE ON public.attendance_sessions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 6. Attendance records
CREATE TABLE public.attendance_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL REFERENCES public.attendance_sessions(id) ON DELETE CASCADE,
  student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE CASCADE,
  status text NOT NULL CHECK (status IN ('present', 'absent', 'od')),
  marked_by uuid NOT NULL REFERENCES auth.users(id),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_attendance_records_session_student UNIQUE (session_id, student_id)
);

CREATE INDEX idx_attendance_records_student ON public.attendance_records(student_id);
CREATE INDEX idx_attendance_records_session ON public.attendance_records(session_id);

CREATE TRIGGER trg_attendance_records_updated_at
  BEFORE UPDATE ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 7. Attendance audit log (append-only via trigger; no client writes)
CREATE TABLE public.attendance_audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
  session_id uuid NOT NULL REFERENCES public.attendance_sessions(id) ON DELETE CASCADE,
  student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE CASCADE,
  old_status text NULL CHECK (old_status IS NULL OR old_status IN ('present', 'absent', 'od')),
  new_status text NOT NULL CHECK (new_status IN ('present', 'absent', 'od')),
  changed_by uuid NOT NULL REFERENCES auth.users(id),
  changed_at timestamptz NOT NULL DEFAULT now(),
  reason text NULL
);

CREATE INDEX idx_attendance_audit_class_time ON public.attendance_audit_log(class_id, changed_at DESC);
CREATE INDEX idx_attendance_audit_session ON public.attendance_audit_log(session_id);
