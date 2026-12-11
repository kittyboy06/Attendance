# Supabase Migrations & Setup

## Migrations
Apply in order via Supabase CLI (`supabase db push`) or the Supabase Dashboard SQL Editor:

1. `migrations/0001_schema.sql` — Tables (`profiles`, `classes`, `class_memberships`, `students`, `attendance_sessions`, `attendance_records`, `attendance_audit_log`), constraints, and indexes.
2. `migrations/0002_rls.sql` — Row Level Security policies and `is_admin()` / `is_class_cr()` helpers.
3. `migrations/0003_rpcs_and_audit.sql` — Immutable audit trigger (`trg_attendance_records_audit`), `claim_cr_seat` (with 2-CR-per-class lock), `create_or_open_session` (`morning` / `afternoon`), and `save_attendance_batch`.

## Initial Admin Provisioning
1. Create your first Teacher/Admin account in **Supabase Dashboard → Authentication → Users**.
2. Run the `profiles` insert in `seed.sql` with that user's UUID to grant `global_role = 'admin'`.
3. Optionally run the sample class + student rows in `seed.sql` for local testing.
