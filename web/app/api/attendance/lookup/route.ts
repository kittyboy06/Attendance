import { NextRequest, NextResponse } from "next/server";
import { z } from "zod";
import { createSupabaseAdminClient } from "@/lib/supabase/admin";
import {
  AttendanceStatus,
  SessionSlot,
  computeAttendanceSummary,
  normalizeRollNumber,
  todayInTimezone,
} from "@/lib/attendance";
import { checkLookupRateLimit } from "@/lib/rate-limit";
import { verifyTurnstileToken } from "@/lib/turnstile";

const LookupSchema = z.object({
  rollNumber: z.string().trim().min(1, "Roll number is required").max(40),
  classId: z.string().uuid().optional(),
  turnstileToken: z.string().optional().default(""),
});

function getClientIp(req: NextRequest): string {
  const forwarded = req.headers.get("x-forwarded-for");
  if (forwarded) return forwarded.split(",")[0].trim();
  return req.headers.get("x-real-ip") ?? "127.0.0.1";
}

const GENERIC_NOT_FOUND = { error: "Record not found" };

export async function POST(req: NextRequest) {
  const ip = getClientIp(req);

  const rl = await checkLookupRateLimit(ip);
  if (!rl.allowed) {
    return NextResponse.json(
      { error: "Too many requests. Please wait a minute and try again." },
      { status: 429, headers: { "Cache-Control": "no-store" } }
    );
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return NextResponse.json(
      { error: "Invalid request body" },
      { status: 400, headers: { "Cache-Control": "no-store" } }
    );
  }

  const parsed = LookupSchema.safeParse(body);
  if (!parsed.success) {
    return NextResponse.json(
      { error: "Please enter a valid roll number" },
      { status: 400, headers: { "Cache-Control": "no-store" } }
    );
  }

  const turnstileOk = await verifyTurnstileToken(
    parsed.data.turnstileToken,
    ip
  );
  if (!turnstileOk) {
    return NextResponse.json(
      { error: "Verification failed. Please complete the check and try again." },
      { status: 403, headers: { "Cache-Control": "no-store" } }
    );
  }

  const supabase = createSupabaseAdminClient();
  let targetClassId = parsed.data.classId ?? process.env.DEFAULT_CLASS_ID;

  if (!targetClassId) {
    const { data: allClasses } = await supabase
      .from("classes")
      .select("id")
      .limit(2);

    if (allClasses && allClasses.length === 1) {
      targetClassId = allClasses[0].id;
    } else {
      return NextResponse.json(
        { error: "Please select your class" },
        { status: 400, headers: { "Cache-Control": "no-store" } }
      );
    }
  }

  const { data: cls, error: clsError } = await supabase
    .from("classes")
    .select("id, name, academic_start_date, timezone")
    .eq("id", targetClassId)
    .maybeSingle();

  if (clsError || !cls) {
    return NextResponse.json(GENERIC_NOT_FOUND, {
      status: 404,
      headers: { "Cache-Control": "no-store" },
    });
  }

  const normalizedRoll = normalizeRollNumber(parsed.data.rollNumber);

  const { data: student, error: studentError } = await supabase
    .from("students")
    .select("id, roll_number, full_name, enrolled_from, enrolled_until, is_active")
    .eq("class_id", cls.id)
    .eq("normalized_roll_number", normalizedRoll)
    .maybeSingle();

  if (studentError || !student || !student.is_active) {
    return NextResponse.json(GENERIC_NOT_FOUND, {
      status: 404,
      headers: { "Cache-Control": "no-store" },
    });
  }

  const { data: rawRecords, error: recordsError } = await supabase
    .from("attendance_records")
    .select(
      `
      status,
      attendance_sessions!inner (
        session_date,
        session_slot,
        held,
        class_id
      )
    `
    )
    .eq("student_id", student.id)
    .eq("attendance_sessions.class_id", cls.id);

  if (recordsError) {
    return NextResponse.json(
      { error: "Unable to fetch attendance records" },
      { status: 500, headers: { "Cache-Control": "no-store" } }
    );
  }

  type JoinedRow = {
    status: AttendanceStatus;
    attendance_sessions: {
      session_date: string;
      session_slot: SessionSlot;
      held: boolean;
    };
  };

  const mappedRecords = ((rawRecords ?? []) as unknown as JoinedRow[]).map(
    (row) => ({
      sessionDate: row.attendance_sessions.session_date,
      sessionSlot: row.attendance_sessions.session_slot,
      held: row.attendance_sessions.held,
      status: row.status,
    })
  );

  const summary = computeAttendanceSummary({
    rollNumber: student.roll_number,
    fullName: student.full_name,
    className: cls.name,
    academicStartDate: cls.academic_start_date,
    enrolledFrom: student.enrolled_from,
    enrolledUntil: student.enrolled_until,
    todayDate: todayInTimezone(cls.timezone),
    records: mappedRecords,
  });

  return NextResponse.json(summary, {
    status: 200,
    headers: { "Cache-Control": "no-store" },
  });
}
