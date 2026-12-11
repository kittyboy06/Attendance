import { describe, expect, it } from "vitest";
import { computeAttendanceSummary, normalizeRollNumber } from "./attendance";

describe("normalizeRollNumber", () => {
  it("trims and lowercases while preserving leading zeroes", () => {
    expect(normalizeRollNumber("  0042CS ")).toBe("0042cs");
  });
});

describe("computeAttendanceSummary", () => {
  it("computes session-based percentage for morning and afternoon slots", () => {
    const res = computeAttendanceSummary({
      rollNumber: "24CS014",
      fullName: "Ananya Krishnan",
      className: "2nd Year CSE",
      academicStartDate: "2026-08-01",
      enrolledFrom: "2026-08-01",
      enrolledUntil: null,
      todayDate: "2026-08-10",
      records: [
        { sessionDate: "2026-08-01", sessionSlot: "morning", held: true, status: "present" },
        { sessionDate: "2026-08-01", sessionSlot: "afternoon", held: true, status: "absent" },
        { sessionDate: "2026-08-02", sessionSlot: "morning", held: true, status: "od" },
        { sessionDate: "2026-08-02", sessionSlot: "afternoon", held: false, status: "absent" },
      ],
    });

    expect(res.totalHeldSessions).toBe(3);
    expect(res.attendedCount).toBe(2);
    expect(res.odCount).toBe(1);
    expect(res.percentage).toBe(66.7);
  });

  it("excludes sessions outside academic_start_date, todayDate, and enrollment bounds", () => {
    const res = computeAttendanceSummary({
      rollNumber: "24CS099",
      fullName: "Rohan Iyer",
      className: "2nd Year CSE",
      academicStartDate: "2026-08-01",
      enrolledFrom: "2026-08-05",
      enrolledUntil: "2026-08-08",
      todayDate: "2026-08-10",
      records: [
        { sessionDate: "2026-08-03", sessionSlot: "morning", held: true, status: "absent" },
        { sessionDate: "2026-08-05", sessionSlot: "morning", held: true, status: "present" },
        { sessionDate: "2026-08-09", sessionSlot: "morning", held: true, status: "absent" },
      ],
    });

    expect(res.totalHeldSessions).toBe(1);
    expect(res.attendedCount).toBe(1);
    expect(res.percentage).toBe(100);
  });

  it("returns null percentage when zero held sessions exist", () => {
    const res = computeAttendanceSummary({
      rollNumber: "24CS001",
      fullName: "Aarav Menon",
      className: "2nd Year CSE",
      academicStartDate: "2026-08-01",
      enrolledFrom: "2026-08-01",
      enrolledUntil: null,
      todayDate: "2026-08-10",
      records: [
        { sessionDate: "2026-08-01", sessionSlot: "morning", held: false, status: "absent" },
      ],
    });

    expect(res.totalHeldSessions).toBe(0);
    expect(res.percentage).toBeNull();
  });
});
