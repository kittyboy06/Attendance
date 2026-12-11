-- Phase 1: Audit Trigger & Atomic RPCs
-- 1) Immutable audit logging on attendance_records
-- 2) claim_cr_seat with 2-CR-per-class lock
-- 3) create_or_open_session with active enrolled student initialization
-- 4) save_attendance_batch with transactional audit reason

-- 1. Audit trigger function
CREATE OR REPLACE FUNCTION public.log_attendance_audit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_class_id uuid;
  v_reason text;
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.status = NEW.status THEN
    RETURN NEW;
  END IF;

  SELECT class_id INTO v_class_id
  FROM public.attendance_sessions
  WHERE id = NEW.session_id;

  v_reason := NULLIF(trim(COALESCE(current_setting('app.audit_reason', true), '')), '');

  INSERT INTO public.attendance_audit_log (
    class_id,
    session_id,
    student_id,
    old_status,
    new_status,
    changed_by,
    reason
  ) VALUES (
    v_class_id,
    NEW.session_id,
    NEW.student_id,
    CASE WHEN TG_OP = 'UPDATE' THEN OLD.status ELSE NULL END,
    NEW.status,
    COALESCE(auth.uid(), NEW.marked_by),
    v_reason
  );

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_attendance_records_audit
  AFTER INSERT OR UPDATE ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.log_attendance_audit();

-- 2. Claim CR seat (up to 2 CRs per class, then locks)
CREATE OR REPLACE FUNCTION public.claim_cr_seat(
  p_year text,
  p_department text,
  p_full_name text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_user_email text;
  v_norm_key text;
  v_class public.classes%ROWTYPE;
  v_existing_count int;
  v_already_member boolean;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF char_length(trim(COALESCE(p_full_name, ''))) = 0 THEN
    RAISE EXCEPTION 'Full name is required';
  END IF;

  v_norm_key := lower(trim(COALESCE(p_year, ''))) || '::' || lower(trim(COALESCE(p_department, '')));

  SELECT * INTO v_class
  FROM public.classes
  WHERE normalized_year_dept = v_norm_key
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Class not found for Year % and Department %. Ask your Teacher/Admin to create it first.', p_year, p_department;
  END IF;

  SELECT email INTO v_user_email
  FROM auth.users
  WHERE id = v_user_id;

  INSERT INTO public.profiles (user_id, full_name, email, global_role)
  VALUES (v_user_id, trim(p_full_name), COALESCE(v_user_email, ''), 'cr')
  ON CONFLICT (user_id) DO UPDATE
    SET full_name = EXCLUDED.full_name,
        email = COALESCE(NULLIF(EXCLUDED.email, ''), public.profiles.email);

  SELECT EXISTS (
    SELECT 1
    FROM public.class_memberships
    WHERE class_id = v_class.id
      AND user_id = v_user_id
      AND role = 'cr'
  ) INTO v_already_member;

  IF NOT v_already_member THEN
    SELECT count(*) INTO v_existing_count
    FROM public.class_memberships
    WHERE class_id = v_class.id
      AND role = 'cr';

    IF v_existing_count >= 2 THEN
      RAISE EXCEPTION 'Class is locked: maximum of 2 CRs already registered for %.', v_class.name;
    END IF;

    INSERT INTO public.class_memberships (class_id, user_id, role)
    VALUES (v_class.id, v_user_id, 'cr');
  END IF;

  SELECT count(*) INTO v_existing_count
  FROM public.class_memberships
  WHERE class_id = v_class.id
    AND role = 'cr';

  RETURN jsonb_build_object(
    'class_id', v_class.id,
    'class_name', v_class.name,
    'cr_count', v_existing_count
  );
END;
$$;

-- 3. Create or open a twice-daily session (morning | afternoon)
CREATE OR REPLACE FUNCTION public.create_or_open_session(
  p_class_id uuid,
  p_session_date date,
  p_session_slot text,
  p_held boolean DEFAULT true
)
RETURNS public.attendance_sessions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_session public.attendance_sessions%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF NOT (public.is_class_cr(p_class_id) OR public.is_admin()) THEN
    RAISE EXCEPTION 'Not authorized for this class';
  END IF;

  IF p_session_slot NOT IN ('morning', 'afternoon') THEN
    RAISE EXCEPTION 'Invalid session_slot: %. Must be morning or afternoon.', p_session_slot;
  END IF;

  INSERT INTO public.attendance_sessions (
    class_id,
    session_date,
    session_slot,
    held,
    created_by,
    updated_by
  ) VALUES (
    p_class_id,
    p_session_date,
    p_session_slot,
    COALESCE(p_held, true),
    v_user_id,
    v_user_id
  )
  ON CONFLICT (class_id, session_date, session_slot) DO UPDATE
    SET held = COALESCE(p_held, public.attendance_sessions.held),
        updated_by = v_user_id
  RETURNING * INTO v_session;

  IF v_session.held THEN
    INSERT INTO public.attendance_records (
      session_id,
      student_id,
      status,
      marked_by
    )
    SELECT
      v_session.id,
      s.id,
      'absent',
      v_user_id
    FROM public.students s
    WHERE s.class_id = p_class_id
      AND s.is_active = true
      AND s.enrolled_from <= p_session_date
      AND (s.enrolled_until IS NULL OR s.enrolled_until >= p_session_date)
    ON CONFLICT (session_id, student_id) DO NOTHING;
  END IF;

  RETURN v_session;
END;
$$;

-- 4. Batch-save attendance status updates with optional audit reason
CREATE OR REPLACE FUNCTION public.save_attendance_batch(
  p_session_id uuid,
  p_updates jsonb,
  p_reason text DEFAULT NULL
)
RETURNS int
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_class_id uuid;
  v_updated_count int := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT class_id INTO v_class_id
  FROM public.attendance_sessions
  WHERE id = p_session_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Session not found';
  END IF;

  IF NOT (public.is_class_cr(v_class_id) OR public.is_admin()) THEN
    RAISE EXCEPTION 'Not authorized for this class';
  END IF;

  IF p_reason IS NOT NULL AND char_length(trim(p_reason)) > 0 THEN
    PERFORM set_config('app.audit_reason', trim(p_reason), true);
  ELSE
    PERFORM set_config('app.audit_reason', '', true);
  END IF;

  WITH incoming AS (
    SELECT
      u.student_id,
      u.status
    FROM jsonb_to_recordset(COALESCE(p_updates, '[]'::jsonb)) AS u(student_id uuid, status text)
    WHERE u.status IN ('present', 'absent', 'od')
  ),
  upserted AS (
    INSERT INTO public.attendance_records (
      session_id,
      student_id,
      status,
      marked_by
    )
    SELECT
      p_session_id,
      i.student_id,
      i.status,
      v_user_id
    FROM incoming i
    JOIN public.students s ON s.id = i.student_id AND s.class_id = v_class_id
    ON CONFLICT (session_id, student_id) DO UPDATE
      SET status = EXCLUDED.status,
          marked_by = v_user_id
      WHERE public.attendance_records.status IS DISTINCT FROM EXCLUDED.status
    RETURNING 1
  )
  SELECT count(*) INTO v_updated_count FROM upserted;

  UPDATE public.attendance_sessions
  SET updated_by = v_user_id
  WHERE id = p_session_id;

  RETURN v_updated_count;
END;
$$;
