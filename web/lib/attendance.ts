export type AttendanceStatus = "present" | "absent" | "od";
export type SessionSlot = "morning" | "afternoon";

export interface SessionRecordInput {
  sessionDate: string; // YYYY-MM-DD
  sessionSlot: SessionSlot;
  held: boolean;
  status: AttendanceStatus;
}

export interface StudentAttendanceSummary {
  rollNumber: string;
  fullName: string;
  className: string;
  academicStartDate: string;
  attendedCount: number;
  odCount: number;
  totalHeldSessions: number;
  percentage: number | null;
  history: {
    date: string;
    slot: SessionSlot;
    status: AttendanceStatus;
  }[];
}

export function normalizeRollNumber(rollNumber: string): string {
  return rollNumber.trim().toLowerCase();
}

/**
 * Returns today's YYYY-MM-DD calendar date in the given IANA timezone.
 */
export function todayInTimezone(timezone: string, now: Date = new Date()): string {
  const formatter = new Intl.DateTimeFormat("en-CA", {
    timeZone: timezone || "Asia/Kolkata",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  });
  return formatter.format(now);
}

/**
 * Calculates student attendance summary using the locked session-based rule:
 * - Include held sessions in [academicStartDate, todayDate]
 * - Include only sessions within [enrolledFrom, enrolledUntil]
 * - present & od count as attended
 * - Returns null percentage when denominator is 0
 */
export function computeAttendanceSummary(params: {
  rollNumber: string;
  fullName: string;
  className: string;
  academicStartDate: string;
  enrolledFrom: string;
  enrolledUntil: string | null;
  todayDate: string;
  records: SessionRecordInput[];
}): StudentAttendanceSummary {
  const effectiveStart =
    params.enrolledFrom > params.academicStartDate
      ? params.enrolledFrom
      : params.academicStartDate;

  const effectiveEnd =
    params.enrolledUntil && params.enrolledUntil < params.todayDate
      ? params.enrolledUntil
      : params.todayDate;

  const eligible = params.records
    .filter(
      (r) =>
        r.held &&
        r.sessionDate >= effectiveStart &&
        r.sessionDate <= effectiveEnd
    )
    .sort((a, b) => {
      if (a.sessionDate !== b.sessionDate) {
        return a.sessionDate > b.sessionDate ? -1 : 1;
      }
      // afternoon before morning for same date (most recent first)
      return a.sessionSlot === "afternoon" && b.sessionSlot === "morning" ? -1 : 1;
    });

  let attendedCount = 0;
  let odCount = 0;

  for (const r of eligible) {
    if (r.status === "present") {
      attendedCount += 1;
    } else if (r.status === "od") {
      attendedCount += 1;
      odCount += 1;
    }
  }

  const totalHeldSessions = eligible.length;
  const percentage =
    totalHeldSessions === 0
      ? null
      : Math.round((attendedCount / totalHeldSessions) * 1000) / 10;

  return {
    rollNumber: params.rollNumber,
    fullName: params.fullName,
    className: params.className,
    academicStartDate: params.academicStartDate,
    attendedCount,
    odCount,
    totalHeldSessions,
    percentage,
    history: eligible.map((r) => ({
      date: r.sessionDate,
      slot: r.sessionSlot,
      status: r.status,
    })),
  };
}
