-- Seed script for local/dev testing (safe to re-run with ON CONFLICT DO NOTHING)
-- Step 1: Create your first Teacher/Admin user in Supabase Auth (Dashboard -> Authentication -> Users),
--         then promote them to admin using their user UUID:
--
--   INSERT INTO public.profiles (user_id, full_name, email, global_role)
--   VALUES ('<ADMIN_USER_UUID>', 'Prof. Rajeshwari Nair', 'teacher@college.edu', 'admin')
--   ON CONFLICT (user_id) DO UPDATE SET global_role = 'admin', full_name = EXCLUDED.full_name;

-- Step 2: Sample class (2nd Year CSE)
INSERT INTO public.classes (id, name, year, department, academic_start_date, timezone)
VALUES (
  '11111111-1111-4111-8111-111111111111',
  '2nd Year CSE',
  '2',
  'CSE',
  '2026-08-01',
  'Asia/Kolkata'
)
ON CONFLICT (normalized_year_dept) DO NOTHING;

-- Step 3: Sample test roster
INSERT INTO public.students (class_id, roll_number, full_name, enrolled_from)
VALUES
  ('11111111-1111-4111-8111-111111111111', '24CS001', 'Aarav Menon', '2026-08-01'),
  ('11111111-1111-4111-8111-111111111111', '24CS002', 'Ananya Krishnan', '2026-08-01'),
  ('11111111-1111-4111-8111-111111111111', '24CS003', 'Bhavya Nair', '2026-08-01'),
  ('11111111-1111-4111-8111-111111111111', '24CS004', 'Chirag Patel', '2026-08-01'),
  ('11111111-1111-4111-8111-111111111111', '24CS005', 'Divya Sharma', '2026-08-01')
ON CONFLICT (class_id, normalized_roll_number) DO NOTHING;
