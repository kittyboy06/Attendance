-- Phase 1: Row Level Security (RLS) & Role Helpers
-- Keeps anonymous student lookup isolated to the Next.js service_role endpoint.
-- Enforces strict class_id scoping and prevents client-side role escalation or audit tampering.

-- 1. Helper Functions
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE user_id = auth.uid()
      AND global_role = 'admin'
  );
$$;

CREATE OR REPLACE FUNCTION public.is_class_cr(target_class_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.class_memberships
    WHERE class_id = target_class_id
      AND user_id = auth.uid()
      AND role = 'cr'
  );
$$;

-- Helper to resolve class_id from a session_id for attendance_records RLS
CREATE OR REPLACE FUNCTION public.session_class_id(target_session_id uuid)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT class_id
  FROM public.attendance_sessions
  WHERE id = target_session_id;
$$;

-- 2. Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.classes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.class_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.students ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_audit_log ENABLE ROW LEVEL SECURITY;

-- 3. Profiles policies
CREATE POLICY "profiles_select_own_or_admin_or_classmate_cr"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (
    user_id = auth.uid()
    OR public.is_admin()
    OR EXISTS (
      SELECT 1
      FROM public.class_memberships cm_me
      JOIN public.class_memberships cm_other ON cm_me.class_id = cm_other.class_id
      WHERE cm_me.user_id = auth.uid()
        AND cm_other.user_id = profiles.user_id
    )
  );

CREATE POLICY "profiles_insert_own_non_admin"
  ON public.profiles FOR INSERT
  TO authenticated
  WITH CHECK (
    user_id = auth.uid()
    AND global_role = 'cr'
  );

CREATE POLICY "profiles_update_own_keep_role"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (user_id = auth.uid() OR public.is_admin())
  WITH CHECK (
    (user_id = auth.uid() AND global_role = (SELECT p.global_role FROM public.profiles p WHERE p.user_id = auth.uid()))
    OR public.is_admin()
  );

-- 4. Classes policies
CREATE POLICY "classes_select_authenticated"
  ON public.classes FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "classes_insert_admin_only"
  ON public.classes FOR INSERT
  TO authenticated
  WITH CHECK (public.is_admin());

CREATE POLICY "classes_update_admin_or_cr"
  ON public.classes FOR UPDATE
  TO authenticated
  USING (public.is_admin() OR public.is_class_cr(id))
  WITH CHECK (public.is_admin() OR public.is_class_cr(id));

-- 5. Class memberships policies
-- Note: Direct client INSERT is intentionally omitted; CRs claim seats only via claim_cr_seat RPC.
CREATE POLICY "class_memberships_select_own_or_admin"
  ON public.class_memberships FOR SELECT
  TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

CREATE POLICY "class_memberships_delete_admin_only"
  ON public.class_memberships FOR DELETE
  TO authenticated
  USING (public.is_admin());

-- 6. Students policies
CREATE POLICY "students_select_admin_or_cr"
  ON public.students FOR SELECT
  TO authenticated
  USING (public.is_admin() OR public.is_class_cr(class_id));

CREATE POLICY "students_insert_admin_or_cr"
  ON public.students FOR INSERT
  TO authenticated
  WITH CHECK (public.is_admin() OR public.is_class_cr(class_id));

CREATE POLICY "students_update_admin_or_cr"
  ON public.students FOR UPDATE
  TO authenticated
  USING (public.is_admin() OR public.is_class_cr(class_id))
  WITH CHECK (public.is_admin() OR public.is_class_cr(class_id));

-- 7. Attendance sessions policies
CREATE POLICY "attendance_sessions_select_admin_or_cr"
  ON public.attendance_sessions FOR SELECT
  TO authenticated
  USING (public.is_admin() OR public.is_class_cr(class_id));

CREATE POLICY "attendance_sessions_insert_admin_or_cr"
  ON public.attendance_sessions FOR INSERT
  TO authenticated
  WITH CHECK (
    (public.is_admin() OR public.is_class_cr(class_id))
    AND created_by = auth.uid()
    AND updated_by = auth.uid()
  );

CREATE POLICY "attendance_sessions_update_admin_or_cr"
  ON public.attendance_sessions FOR UPDATE
  TO authenticated
  USING (public.is_admin() OR public.is_class_cr(class_id))
  WITH CHECK (
    (public.is_admin() OR public.is_class_cr(class_id))
    AND updated_by = auth.uid()
  );

-- 8. Attendance records policies
CREATE POLICY "attendance_records_select_admin_or_cr"
  ON public.attendance_records FOR SELECT
  TO authenticated
  USING (
    public.is_admin()
    OR public.is_class_cr(public.session_class_id(session_id))
  );

CREATE POLICY "attendance_records_insert_admin_or_cr"
  ON public.attendance_records FOR INSERT
  TO authenticated
  WITH CHECK (
    (public.is_admin() OR public.is_class_cr(public.session_class_id(session_id)))
    AND marked_by = auth.uid()
  );

CREATE POLICY "attendance_records_update_admin_or_cr"
  ON public.attendance_records FOR UPDATE
  TO authenticated
  USING (
    public.is_admin()
    OR public.is_class_cr(public.session_class_id(session_id))
  )
  WITH CHECK (
    (public.is_admin() OR public.is_class_cr(public.session_class_id(session_id)))
    AND marked_by = auth.uid()
  );

-- 9. Attendance audit log policies (read-only for authorized CRs and Admins)
CREATE POLICY "attendance_audit_log_select_admin_or_cr"
  ON public.attendance_audit_log FOR SELECT
  TO authenticated
  USING (public.is_admin() OR public.is_class_cr(class_id));
