"use client";

import { FormEvent, useEffect, useState } from "react";
import Link from "next/link";
import { TurnstileWidget } from "@/components/TurnstileWidget";
import type { StudentAttendanceSummary } from "@/lib/attendance";

interface ClassOption {
  id: string;
  name: string;
  year: string;
  department: string;
}

const STATUS_STYLES = {
  present: {
    label: "Present",
    className: "bg-[#ECFDF5] text-[#047857]",
  },
  absent: {
    label: "Absent",
    className: "bg-[#FEF2F2] text-[#B91C1C]",
  },
  od: {
    label: "Official Duty (OD)",
    className: "bg-[#FFFBEB] text-[#B45309]",
  },
} as const;

export default function StudentLookupPage() {
  const [classes, setClasses] = useState<ClassOption[]>([]);
  const [selectedClassId, setSelectedClassId] = useState<string>("");
  const [rollNumber, setRollNumber] = useState("");
  const [turnstileToken, setTurnstileToken] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<StudentAttendanceSummary | null>(null);

  useEffect(() => {
    let active = true;
    fetch("/api/classes")
      .then((res) => res.json())
      .then((data: { classes?: ClassOption[] }) => {
        if (!active || !data.classes) return;
        setClasses(data.classes);
        if (data.classes.length === 1) {
          setSelectedClassId(data.classes[0].id);
        }
      })
      .catch(() => {
        // Ignore initial class fetch error; lookup endpoint handles fallback
      });
    return () => {
      active = false;
    };
  }, []);

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setResult(null);

    const trimmed = rollNumber.trim();
    if (!trimmed) {
      setError("Please enter your roll number");
      return;
    }

    if (classes.length > 1 && !selectedClassId) {
      setError("Please select your class");
      return;
    }

    setLoading(true);
    try {
      const res = await fetch("/api/attendance/lookup", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          rollNumber: trimmed,
          classId: selectedClassId || undefined,
          turnstileToken,
        }),
      });
      const data = await res.json();
      if (!res.ok) {
        setError(data.error ?? "Record not found");
        return;
      }
      setResult(data as StudentAttendanceSummary);
    } catch {
      setError("Network error. Please try again.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="min-h-[100dvh] flex flex-col bg-[#F9FAFB] text-[#18181B]">
      <header className="border-b border-[#E4E4E7] bg-[#FFFFFF]">
        <div className="max-w-[960px] mx-auto px-6 h-14 flex items-center justify-between">
          <span className="font-semibold tracking-[-0.02em] text-[15px]">
            Class Attendance Portal
          </span>
          <div className="flex items-center gap-6">
            {classes.length === 1 && (
              <span className="font-mono text-xs text-[#71717A]">
                {classes[0].name}
              </span>
            )}
            <Link
              href="/admin"
              className="text-sm text-[#71717A] hover:text-[#18181B] transition-colors"
            >
              Teacher / Admin
            </Link>
          </div>
        </div>
      </header>

      <main className="flex-1 max-w-[960px] w-full mx-auto px-6 py-10 space-y-6">
        <section className="bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6 md:p-8 shadow-[0_1px_2px_rgba(24,24,27,0.04)]">
          <h1 className="text-2xl font-semibold tracking-[-0.02em]">
            Check Your Attendance
          </h1>
          <p className="text-sm text-[#71717A] mt-1 max-w-[65ch]">
            Enter your roll number to view your attendance percentage and
            Morning / After Lunch session history.
          </p>

          <form onSubmit={handleSubmit} className="mt-6 space-y-4">
            <div className="grid grid-cols-1 md:grid-cols-12 gap-4 items-end">
              {classes.length > 1 && (
                <div className="md:col-span-4">
                  <label
                    htmlFor="class-select"
                    className="block text-xs font-medium text-[#71717A] mb-1.5"
                  >
                    Year &amp; Department
                  </label>
                  <select
                    id="class-select"
                    value={selectedClassId}
                    onChange={(e) => setSelectedClassId(e.target.value)}
                    className="w-full h-11 px-3 rounded-lg border border-[#E4E4E7] bg-[#FFFFFF] text-sm focus:outline-none focus:ring-2 focus:ring-[#2563EB]"
                  >
                    <option value="">Select class</option>
                    {classes.map((c) => (
                      <option key={c.id} value={c.id}>
                        Year {c.year} · {c.department} ({c.name})
                      </option>
                    ))}
                  </select>
                </div>
              )}

              <div
                className={
                  classes.length > 1 ? "md:col-span-5" : "md:col-span-8"
                }
              >
                <label
                  htmlFor="roll-input"
                  className="block text-xs font-medium text-[#71717A] mb-1.5"
                >
                  Roll Number
                </label>
                <input
                  id="roll-input"
                  type="text"
                  value={rollNumber}
                  onChange={(e) => setRollNumber(e.target.value)}
                  placeholder="24CS014"
                  autoComplete="off"
                  className="w-full h-11 px-3 rounded-lg border border-[#E4E4E7] bg-[#FFFFFF] font-mono text-sm focus:outline-none focus:ring-2 focus:ring-[#2563EB]"
                />
              </div>

              <div
                className={
                  classes.length > 1 ? "md:col-span-3" : "md:col-span-4"
                }
              >
                <button
                  type="submit"
                  disabled={loading}
                  className="w-full h-11 px-5 rounded-lg bg-[#2563EB] text-[#FFFFFF] text-sm font-medium hover:bg-[#1D4ED8] active:translate-y-[1px] transition-[background-color,transform] disabled:opacity-60"
                >
                  {loading ? "Checking..." : "View Record"}
                </button>
              </div>
            </div>

            <TurnstileWidget onToken={setTurnstileToken} />

            {error && (
              <p className="text-sm text-[#B91C1C]" role="alert">
                {error}
              </p>
            )}
          </form>
        </section>

        {loading && (
          <div className="grid grid-cols-1 md:grid-cols-12 gap-6 animate-pulse">
            <div className="md:col-span-5 h-56 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6" />
            <div className="md:col-span-7 h-56 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6" />
          </div>
        )}

        {result && !loading && (
          <section className="grid grid-cols-1 md:grid-cols-12 gap-6 items-start">
            <div className="md:col-span-5 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6 shadow-[0_1px_2px_rgba(24,24,27,0.04)]">
              <div className="flex items-start justify-between gap-2">
                <div>
                  <h2 className="text-lg font-semibold tracking-[-0.01em]">
                    {result.fullName}
                  </h2>
                  <p className="font-mono text-xs text-[#71717A] mt-0.5">
                    {result.rollNumber}
                  </p>
                </div>
                <span className="font-mono text-xs text-[#71717A]">
                  {result.className}
                </span>
              </div>

              <div className="mt-6 pt-5 border-t border-[#E4E4E7]">
                <p className="text-xs text-[#71717A]">Overall Attendance</p>
                <div className="mt-1 flex items-baseline gap-3">
                  <span className="font-mono tabular-nums text-3xl font-semibold">
                    {result.percentage === null
                      ? "No sessions yet"
                      : `${result.percentage.toFixed(1)}%`}
                  </span>
                  {result.percentage !== null && (
                    <span className="font-mono tabular-nums text-xs text-[#71717A]">
                      {result.attendedCount} / {result.totalHeldSessions} held
                      sessions
                    </span>
                  )}
                </div>

                {result.percentage !== null && (
                  <div className="mt-3 h-1 w-full rounded-full bg-[#E4E4E7] overflow-hidden">
                    <div
                      className="h-full bg-[#2563EB] rounded-full transition-[width] duration-300"
                      style={{
                        width: `${Math.min(100, Math.max(0, result.percentage))}%`,
                      }}
                    />
                  </div>
                )}

                {result.odCount > 0 && (
                  <p className="text-xs text-[#71717A] mt-3">
                    Includes {result.odCount} Official Duty (OD) session
                    {result.odCount === 1 ? "" : "s"}
                  </p>
                )}
              </div>

              <div className="mt-5 pt-4 border-t border-[#E4E4E7] flex items-center justify-between text-xs text-[#71717A]">
                <span>Tracking Period</span>
                <span className="font-mono">
                  Since {result.academicStartDate}
                </span>
              </div>
            </div>

            <div className="md:col-span-7 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl overflow-hidden shadow-[0_1px_2px_rgba(24,24,27,0.04)]">
              <div className="px-6 py-4 border-b border-[#E4E4E7] flex items-center justify-between">
                <h2 className="text-base font-semibold">Session History</h2>
                <span className="font-mono text-xs text-[#71717A]">
                  {result.history.length} session
                  {result.history.length === 1 ? "" : "s"}
                </span>
              </div>

              {result.history.length === 0 ? (
                <div className="px-6 py-10 text-sm text-[#71717A]">
                  No held sessions recorded yet for your enrollment period.
                </div>
              ) : (
                <ul className="divide-y divide-[#E4E4E7]">
                  {result.history.map((item) => {
                    const style = STATUS_STYLES[item.status];
                    return (
                      <li
                        key={`${item.date}-${item.slot}`}
                        className="px-6 py-3.5 flex items-center justify-between gap-4"
                      >
                        <div className="flex items-center gap-3">
                          <span className="font-mono tabular-nums text-sm text-[#18181B]">
                            {item.date}
                          </span>
                          <span className="text-xs text-[#71717A]">
                            {item.slot === "morning" ? "Morning" : "After Lunch"}
                          </span>
                        </div>
                        <span
                          className={`px-2.5 py-0.5 rounded-full text-xs font-medium ${style.className}`}
                        >
                          {style.label}
                        </span>
                      </li>
                    );
                  })}
                </ul>
              )}
            </div>
          </section>
        )}
      </main>

      <footer className="border-t border-[#E4E4E7] bg-[#FFFFFF]">
        <div className="max-w-[960px] mx-auto px-6 py-4 flex items-center justify-between text-xs text-[#71717A]">
          <span>Class Attendance Portal</span>
          <span>Read-only student record</span>
        </div>
      </footer>
    </div>
  );
}
