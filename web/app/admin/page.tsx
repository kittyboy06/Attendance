"use client";

import { FormEvent, useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { Download, LogOut, Plus, ShieldCheck, Trash2, Upload } from "lucide-react";
import type { SupabaseClient } from "@supabase/supabase-js";
import { createSupabaseBrowserClient } from "@/lib/supabase/client";
import type { AttendanceStatus, SessionSlot } from "@/lib/attendance";
import { exportAttendanceMatrixPdf } from "@/lib/pdf-export";

interface ProfileRow {
  user_id: string;
  full_name: string;
  email: string;
  global_role: "cr" | "admin";
}

interface ClassRow {
  id: string;
  name: string;
  year: string;
  department: string;
  academic_start_date: string;
  timezone: string;
}

interface CrMemberRow {
  id: string;
  user_id: string;
  created_at: string;
  profiles: { full_name: string; email: string } | null;
}

interface StudentRow {
  id: string;
  roll_number: string;
  full_name: string;
  enrolled_from: string;
  enrolled_until: string | null;
  is_active: boolean;
}

interface AuditRow {
  id: string;
  old_status: string | null;
  new_status: string;
  changed_at: string;
  reason: string | null;
  profiles: { full_name: string } | null;
  students: { roll_number: string; full_name: string } | null;
  attendance_sessions: { session_date: string; session_slot: SessionSlot } | null;
}

type AdminTab = "overview" | "roster" | "attendance" | "audit";

export default function AdminPortalPage() {
  const [supabase, setSupabase] = useState<SupabaseClient | null>(null);
  const [configError, setConfigError] = useState<string | null>(null);

  const [authLoading, setAuthLoading] = useState(true);
  const [profile, setProfile] = useState<ProfileRow | null>(null);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [authError, setAuthError] = useState<string | null>(null);

  const [classes, setClasses] = useState<ClassRow[]>([]);
  const [selectedClassId, setSelectedClassId] = useState<string>("");
  const [activeTab, setActiveTab] = useState<AdminTab>("overview");
  const [statusMessage, setStatusMessage] = useState<string | null>(null);

  // Create class state
  const [newYear, setNewYear] = useState("");
  const [newDept, setNewDept] = useState("");
  const [newClassName, setNewClassName] = useState("");
  const [newStartDate, setNewStartDate] = useState("2026-08-01");

  // Overview & CRs
  const [crMembers, setCrMembers] = useState<CrMemberRow[]>([]);

  // Roster & CSV seeding
  const [students, setStudents] = useState<StudentRow[]>([]);
  const [manualRoll, setManualRoll] = useState("");
  const [manualName, setManualName] = useState("");
  const [csvText, setCsvText] = useState("");

  // Attendance editing + PDF export
  const [attDate, setAttDate] = useState("");
  const [attSlot, setAttSlot] = useState<SessionSlot>("morning");
  const [attHeld, setAttHeld] = useState(true);
  const [attSessionId, setAttSessionId] = useState<string | null>(null);
  const [attStatuses, setAttStatuses] = useState<Record<string, AttendanceStatus>>({});
  const [attReason, setAttReason] = useState("");
  const [pdfFrom, setPdfFrom] = useState("2026-08-01");
  const [pdfTo, setPdfTo] = useState("");

  useEffect(() => {
    const today = new Date().toISOString().slice(0, 10);
    setAttDate(today);
    setPdfTo(today);
  }, []);

  // Audit log
  const [auditLogs, setAuditLogs] = useState<AuditRow[]>([]);

  useEffect(() => {
    try {
      setSupabase(createSupabaseBrowserClient());
    } catch (err) {
      setConfigError(
        err instanceof Error ? err.message : "Supabase configuration missing"
      );
      setAuthLoading(false);
    }
  }, []);

  const loadSessionProfile = useCallback(async () => {
    if (!supabase) return;
    setAuthLoading(true);
    const {
      data: { user },
    } = await supabase.auth.getUser();

    if (!user) {
      setProfile(null);
      setAuthLoading(false);
      return;
    }

    const { data: prof } = await supabase
      .from("profiles")
      .select("user_id, full_name, email, global_role")
      .eq("user_id", user.id)
      .maybeSingle();

    if (!prof || prof.global_role !== "admin") {
      setProfile(null);
      setAuthError("This account does not have Teacher / Admin access.");
      setAuthLoading(false);
      return;
    }

    setProfile(prof as ProfileRow);
    setAuthError(null);
    setAuthLoading(false);
  }, [supabase]);

  const loadClasses = useCallback(async () => {
    if (!supabase) return;
    const { data } = await supabase
      .from("classes")
      .select("id, name, year, department, academic_start_date, timezone")
      .order("year")
      .order("department");

    const list = (data ?? []) as ClassRow[];
    setClasses(list);
    if (list.length > 0 && !selectedClassId) {
      setSelectedClassId(list[0].id);
      setPdfFrom(list[0].academic_start_date);
    }
  }, [supabase, selectedClassId]);

  const loadClassDetails = useCallback(async () => {
    if (!supabase || !selectedClassId) return;

    const [{ data: crData }, { data: studData }, { data: auditData }] =
      await Promise.all([
        supabase
          .from("class_memberships")
          .select("id, user_id, created_at, profiles(full_name, email)")
          .eq("class_id", selectedClassId)
          .eq("role", "cr"),
        supabase
          .from("students")
          .select("id, roll_number, full_name, enrolled_from, enrolled_until, is_active")
          .eq("class_id", selectedClassId)
          .order("roll_number"),
        supabase
          .from("attendance_audit_log")
          .select(
            "id, old_status, new_status, changed_at, reason, profiles:changed_by(full_name), students(roll_number, full_name), attendance_sessions(session_date, session_slot)"
          )
          .eq("class_id", selectedClassId)
          .order("changed_at", { ascending: false })
          .limit(50),
      ]);

    setCrMembers((crData ?? []) as unknown as CrMemberRow[]);
    setStudents((studData ?? []) as StudentRow[]);
    setAuditLogs((auditData ?? []) as unknown as AuditRow[]);
  }, [supabase, selectedClassId]);

  useEffect(() => {
    if (supabase) {
      loadSessionProfile();
    }
  }, [supabase, loadSessionProfile]);

  useEffect(() => {
    if (profile) {
      loadClasses();
    }
  }, [profile, loadClasses]);

  useEffect(() => {
    if (profile && selectedClassId) {
      loadClassDetails();
    }
  }, [profile, selectedClassId, loadClassDetails]);

  async function handleSignIn(e: FormEvent) {
    e.preventDefault();
    if (!supabase) return;
    setAuthError(null);
    const { error } = await supabase.auth.signInWithPassword({
      email: email.trim(),
      password,
    });
    if (error) {
      setAuthError(error.message);
      return;
    }
    await loadSessionProfile();
  }

  async function handleSignOut() {
    if (!supabase) return;
    await supabase.auth.signOut();
    setProfile(null);
  }

  async function handleCreateClass(e: FormEvent) {
    e.preventDefault();
    if (!supabase) return;
    setStatusMessage(null);
    if (!newYear.trim() || !newDept.trim() || !newClassName.trim()) return;

    const { data, error } = await supabase
      .from("classes")
      .insert({
        year: newYear.trim(),
        department: newDept.trim(),
        name: newClassName.trim(),
        academic_start_date: newStartDate,
        timezone: "Asia/Kolkata",
        created_by: profile?.user_id,
      })
      .select("id")
      .single();

    if (error) {
      setStatusMessage(`Error: ${error.message}`);
      return;
    }

    setNewYear("");
    setNewDept("");
    setNewClassName("");
    setStatusMessage("Class created.");
    await loadClasses();
    if (data?.id) setSelectedClassId(data.id);
  }

  async function handleRevokeCr(membershipId: string) {
    if (!supabase) return;
    setStatusMessage(null);
    const { error } = await supabase
      .from("class_memberships")
      .delete()
      .eq("id", membershipId);

    if (error) {
      setStatusMessage(`Error revoking CR: ${error.message}`);
      return;
    }
    setStatusMessage("CR access revoked. Seat is now open.");
    await loadClassDetails();
  }

  async function handleAddStudent(e: FormEvent) {
    e.preventDefault();
    if (!supabase || !selectedClassId || !manualRoll.trim() || !manualName.trim()) return;

    const activeCls = classes.find((c) => c.id === selectedClassId);
    const { error } = await supabase.from("students").insert({
      class_id: selectedClassId,
      roll_number: manualRoll.trim(),
      full_name: manualName.trim(),
      enrolled_from: activeCls?.academic_start_date ?? newStartDate,
    });

    if (error) {
      setStatusMessage(`Error: ${error.message}`);
      return;
    }
    setManualRoll("");
    setManualName("");
    setStatusMessage("Student added.");
    await loadClassDetails();
  }

  async function handleCsvSeed() {
    if (!supabase || !selectedClassId || !csvText.trim()) return;
    const activeCls = classes.find((c) => c.id === selectedClassId);
    const enrolledFrom = activeCls?.academic_start_date ?? newStartDate;

    const lines = csvText
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter(Boolean);

    const rows: {
      class_id: string;
      roll_number: string;
      full_name: string;
      enrolled_from: string;
    }[] = [];

    for (const line of lines) {
      const parts = line.split(",").map((p) => p.trim());
      if (parts.length < 2) continue;
      if (
        parts[0].toLowerCase() === "roll_number" ||
        parts[0].toLowerCase() === "roll no"
      ) {
        continue;
      }
      if (parts[0] && parts[1]) {
        rows.push({
          class_id: selectedClassId,
          roll_number: parts[0],
          full_name: parts[1],
          enrolled_from: enrolledFrom,
        });
      }
    }

    if (rows.length === 0) {
      setStatusMessage("No valid CSV rows found (expected: roll_number,full_name).");
      return;
    }

    const { error } = await supabase
      .from("students")
      .upsert(rows, { onConflict: "class_id,normalized_roll_number", ignoreDuplicates: true });

    if (error) {
      setStatusMessage(`CSV seed error: ${error.message}`);
      return;
    }
    setCsvText("");
    setStatusMessage(`Seeded ${rows.length} student row(s).`);
    await loadClassDetails();
  }

  async function handleOpenAttendanceSession() {
    if (!supabase || !selectedClassId) return;
    setStatusMessage(null);

    const { data: sessionData, error } = await supabase.rpc(
      "create_or_open_session",
      {
        p_class_id: selectedClassId,
        p_session_date: attDate,
        p_session_slot: attSlot,
        p_held: attHeld,
      }
    );

    if (error || !sessionData) {
      setStatusMessage(`Session error: ${error?.message ?? "Unknown error"}`);
      return;
    }

    const sessionId = (sessionData as { id: string }).id;
    setAttSessionId(sessionId);

    const { data: recs } = await supabase
      .from("attendance_records")
      .select("student_id, status")
      .eq("session_id", sessionId);

    const map: Record<string, AttendanceStatus> = {};
    for (const r of (recs ?? []) as { student_id: string; status: AttendanceStatus }[]) {
      map[r.student_id] = r.status;
    }
    setAttStatuses(map);
    setStatusMessage(`Opened ${attDate} (${attSlot === "morning" ? "Morning" : "After Lunch"}).`);
  }

  async function handleSaveAttendanceEdits() {
    if (!supabase || !attSessionId) return;
    const updates = Object.entries(attStatuses).map(([student_id, status]) => ({
      student_id,
      status,
    }));

    const { data: count, error } = await supabase.rpc("save_attendance_batch", {
      p_session_id: attSessionId,
      p_updates: updates,
      p_reason: attReason.trim() || "Teacher edit via Admin Portal",
    });

    if (error) {
      setStatusMessage(`Save failed: ${error.message}`);
      return;
    }

    setAttReason("");
    setStatusMessage(`Saved ${count ?? 0} attendance change(s) to audit log.`);
    await loadClassDetails();
  }

  async function handleExportTabularPdf() {
    if (!supabase || !selectedClassId) return;
    const activeCls = classes.find((c) => c.id === selectedClassId);
    if (!activeCls) return;

    const { data: sessData, error: sessErr } = await supabase
      .from("attendance_sessions")
      .select("id, session_date, session_slot, held")
      .eq("class_id", selectedClassId)
      .gte("session_date", pdfFrom)
      .lte("session_date", pdfTo)
      .order("session_date", { ascending: true });

    if (sessErr) {
      setStatusMessage(`Export error: ${sessErr.message}`);
      return;
    }

    const sessions = (sessData ?? []) as {
      id: string;
      session_date: string;
      session_slot: SessionSlot;
      held: boolean;
    }[];

    const sessionIds = sessions.map((s) => s.id);
    let records: { session_id: string; student_id: string; status: AttendanceStatus }[] = [];

    if (sessionIds.length > 0) {
      const { data: recData } = await supabase
        .from("attendance_records")
        .select("session_id, student_id, status")
        .in("session_id", sessionIds);
      records = (recData ?? []) as typeof records;
    }

    exportAttendanceMatrixPdf({
      className: activeCls.name,
      fromDate: pdfFrom,
      toDate: pdfTo,
      students: students.filter((s) => s.is_active),
      sessions,
      records,
    });
  }

  if (configError) {
    return (
      <div className="min-h-[100dvh] flex items-center justify-center bg-[#F9FAFB] px-6 text-sm text-[#B91C1C]">
        {configError}
      </div>
    );
  }

  if (authLoading) {
    return (
      <div className="min-h-[100dvh] flex items-center justify-center bg-[#F9FAFB] text-sm text-[#71717A]">
        Loading...
      </div>
    );
  }

  if (!profile) {
    return (
      <div className="min-h-[100dvh] flex flex-col bg-[#F9FAFB]">
        <header className="border-b border-[#E4E4E7] bg-[#FFFFFF]">
          <div className="max-w-[960px] mx-auto px-6 h-14 flex items-center justify-between">
            <span className="font-semibold text-[15px]">
              Teacher / Admin Portal
            </span>
            <Link href="/" className="text-sm text-[#71717A] hover:text-[#18181B]">
              Student Lookup
            </Link>
          </div>
        </header>

        <main className="flex-1 flex items-center justify-center px-6">
          <form
            onSubmit={handleSignIn}
            className="w-full max-w-sm bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6 space-y-4 shadow-[0_1px_2px_rgba(24,24,27,0.04)]"
          >
            <div className="flex items-center gap-2 text-[#2563EB]">
              <ShieldCheck className="w-5 h-5" />
              <h1 className="text-lg font-semibold text-[#18181B]">
                Teacher Sign In
              </h1>
            </div>

            <div>
              <label className="block text-xs font-medium text-[#71717A] mb-1">
                Email
              </label>
              <input
                type="email"
                required
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className="w-full h-10 px-3 rounded-lg border border-[#E4E4E7] text-sm focus:outline-none focus:ring-2 focus:ring-[#2563EB]"
              />
            </div>

            <div>
              <label className="block text-xs font-medium text-[#71717A] mb-1">
                Password
              </label>
              <input
                type="password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                className="w-full h-10 px-3 rounded-lg border border-[#E4E4E7] text-sm focus:outline-none focus:ring-2 focus:ring-[#2563EB]"
              />
            </div>

            {authError && (
              <p className="text-xs text-[#B91C1C]">{authError}</p>
            )}

            <button
              type="submit"
              className="w-full h-10 rounded-lg bg-[#2563EB] text-[#FFFFFF] text-sm font-medium hover:bg-[#1D4ED8]"
            >
              Sign In
            </button>
          </form>
        </main>
      </div>
    );
  }

  const activeClass = classes.find((c) => c.id === selectedClassId);

  return (
    <div className="min-h-[100dvh] flex flex-col bg-[#F9FAFB] text-[#18181B]">
      <header className="border-b border-[#E4E4E7] bg-[#FFFFFF]">
        <div className="max-w-[1120px] mx-auto px-6 h-14 flex items-center justify-between gap-4">
          <div className="flex items-center gap-4">
            <span className="font-semibold text-[15px]">
              Teacher / Admin Overview
            </span>
            <span className="font-mono text-xs text-[#71717A]">
              {profile.full_name}
            </span>
          </div>
          <div className="flex items-center gap-4">
            <Link
              href="/"
              className="text-sm text-[#71717A] hover:text-[#18181B]"
            >
              Student Portal
            </Link>
            <button
              onClick={handleSignOut}
              className="inline-flex items-center gap-1.5 text-sm text-[#71717A] hover:text-[#18181B]"
            >
              <LogOut className="w-4 h-4" />
              Sign Out
            </button>
          </div>
        </div>
      </header>

      <main className="flex-1 max-w-[1120px] w-full mx-auto px-6 py-8 space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-4">
          <div className="flex items-center gap-3">
            <label className="text-xs font-medium text-[#71717A]">
              Active Class
            </label>
            <select
              value={selectedClassId}
              onChange={(e) => setSelectedClassId(e.target.value)}
              className="h-9 px-3 rounded-lg border border-[#E4E4E7] text-sm bg-[#FFFFFF]"
            >
              {classes.length === 0 && <option value="">No classes yet</option>}
              {classes.map((c) => (
                <option key={c.id} value={c.id}>
                  Year {c.year} · {c.department} — {c.name}
                </option>
              ))}
            </select>
          </div>

          <nav className="flex items-center gap-1 bg-[#F4F4F5] p-1 rounded-lg">
            {(
              [
                ["overview", "Overview & CRs"],
                ["roster", "Roster Seed"],
                ["attendance", "Edit & PDF Export"],
                ["audit", "Audit Log"],
              ] as const
            ).map(([key, label]) => (
              <button
                key={key}
                onClick={() => setActiveTab(key)}
                className={`px-3 py-1.5 rounded-md text-xs font-medium transition-colors ${
                  activeTab === key
                    ? "bg-[#FFFFFF] text-[#18181B] shadow-sm"
                    : "text-[#71717A] hover:text-[#18181B]"
                }`}
              >
                {label}
              </button>
            ))}
          </nav>
        </div>

        {statusMessage && (
          <div className="px-4 py-2.5 rounded-lg bg-[#FFFFFF] border border-[#E4E4E7] text-sm text-[#18181B]">
            {statusMessage}
          </div>
        )}

        {activeTab === "overview" && (
          <div className="grid grid-cols-1 md:grid-cols-12 gap-6">
            <section className="md:col-span-7 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6 space-y-4">
              <div className="flex items-center justify-between">
                <div>
                  <h2 className="text-base font-semibold">
                    Registered CRs ({activeClass?.name ?? "Select a class"})
                  </h2>
                  <p className="text-xs text-[#71717A] mt-0.5">
                    Max 2 CRs per class. Class locks automatically at 2/2.
                  </p>
                </div>
                <span className="font-mono text-xs px-2.5 py-1 rounded-full bg-[#F4F4F5] text-[#18181B]">
                  {crMembers.length} / 2 CRs{" "}
                  {crMembers.length >= 2 ? "· Locked" : "· Open"}
                </span>
              </div>

              {crMembers.length === 0 ? (
                <p className="text-sm text-[#71717A] py-4">
                  No CRs have claimed this class yet.
                </p>
              ) : (
                <ul className="divide-y divide-[#E4E4E7]">
                  {crMembers.map((m) => (
                    <li
                      key={m.id}
                      className="py-3 flex items-center justify-between gap-4"
                    >
                      <div>
                        <p className="text-sm font-medium">
                          {m.profiles?.full_name ?? "CR User"}
                        </p>
                        <p className="font-mono text-xs text-[#71717A]">
                          {m.profiles?.email}
                        </p>
                      </div>
                      <button
                        onClick={() => handleRevokeCr(m.id)}
                        className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-[#E4E4E7] text-xs text-[#B91C1C] hover:bg-[#FEF2F2]"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                        Revoke
                      </button>
                    </li>
                  ))}
                </ul>
              )}
            </section>

            <section className="md:col-span-5 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6">
              <h2 className="text-base font-semibold">Create New Class</h2>
              <form onSubmit={handleCreateClass} className="mt-4 space-y-3">
                <div className="grid grid-cols-2 gap-3">
                  <div>
                    <label className="block text-xs text-[#71717A] mb-1">
                      Year
                    </label>
                    <input
                      type="text"
                      required
                      placeholder="2"
                      value={newYear}
                      onChange={(e) => setNewYear(e.target.value)}
                      className="w-full h-9 px-3 rounded-lg border border-[#E4E4E7] text-sm"
                    />
                  </div>
                  <div>
                    <label className="block text-xs text-[#71717A] mb-1">
                      Department
                    </label>
                    <input
                      type="text"
                      required
                      placeholder="CSE"
                      value={newDept}
                      onChange={(e) => setNewDept(e.target.value)}
                      className="w-full h-9 px-3 rounded-lg border border-[#E4E4E7] text-sm"
                    />
                  </div>
                </div>
                <div>
                  <label className="block text-xs text-[#71717A] mb-1">
                    Display Name
                  </label>
                  <input
                    type="text"
                    required
                    placeholder="2nd Year CSE"
                    value={newClassName}
                    onChange={(e) => setNewClassName(e.target.value)}
                    className="w-full h-9 px-3 rounded-lg border border-[#E4E4E7] text-sm"
                  />
                </div>
                <div>
                  <label className="block text-xs text-[#71717A] mb-1">
                    Academic Start Date
                  </label>
                  <input
                    type="date"
                    required
                    value={newStartDate}
                    onChange={(e) => setNewStartDate(e.target.value)}
                    className="w-full h-9 px-3 rounded-lg border border-[#E4E4E7] font-mono text-sm"
                  />
                </div>
                <button
                  type="submit"
                  className="w-full h-9 rounded-lg bg-[#2563EB] text-[#FFFFFF] text-sm font-medium inline-flex items-center justify-center gap-1.5"
                >
                  <Plus className="w-4 h-4" />
                  Create Class
                </button>
              </form>
            </section>
          </div>
        )}

        {activeTab === "roster" && (
          <div className="grid grid-cols-1 md:grid-cols-12 gap-6">
            <section className="md:col-span-5 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6 space-y-5">
              <form onSubmit={handleAddStudent} className="space-y-3">
                <h2 className="text-base font-semibold">Add Student</h2>
                <input
                  type="text"
                  placeholder="Roll Number (e.g. 24CS001)"
                  value={manualRoll}
                  onChange={(e) => setManualRoll(e.target.value)}
                  className="w-full h-9 px-3 rounded-lg border border-[#E4E4E7] font-mono text-sm"
                />
                <input
                  type="text"
                  placeholder="Full Name"
                  value={manualName}
                  onChange={(e) => setManualName(e.target.value)}
                  className="w-full h-9 px-3 rounded-lg border border-[#E4E4E7] text-sm"
                />
                <button
                  type="submit"
                  className="w-full h-9 rounded-lg bg-[#2563EB] text-[#FFFFFF] text-sm font-medium"
                >
                  Add Student
                </button>
              </form>

              <div className="pt-4 border-t border-[#E4E4E7] space-y-3">
                <h3 className="text-sm font-semibold">
                  Bulk Seed (CSV: roll_number,full_name)
                </h3>
                <textarea
                  rows={5}
                  placeholder={"24CS001,Aarav Menon\n24CS002,Ananya Krishnan"}
                  value={csvText}
                  onChange={(e) => setCsvText(e.target.value)}
                  className="w-full p-3 rounded-lg border border-[#E4E4E7] font-mono text-xs"
                />
                <button
                  type="button"
                  onClick={handleCsvSeed}
                  className="w-full h-9 rounded-lg border border-[#E4E4E7] text-sm font-medium inline-flex items-center justify-center gap-1.5 hover:bg-[#F4F4F5]"
                >
                  <Upload className="w-4 h-4" />
                  Seed Students
                </button>
              </div>
            </section>

            <section className="md:col-span-7 bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl overflow-hidden">
              <div className="px-6 py-4 border-b border-[#E4E4E7] flex items-center justify-between">
                <h2 className="text-base font-semibold">Class Roster</h2>
                <span className="font-mono text-xs text-[#71717A]">
                  {students.length} students
                </span>
              </div>
              <ul className="divide-y divide-[#E4E4E7] max-h-[460px] overflow-y-auto">
                {students.map((s) => (
                  <li
                    key={s.id}
                    className="px-6 py-3 flex items-center justify-between text-sm"
                  >
                    <div>
                      <span className="font-mono text-xs text-[#71717A] mr-3">
                        {s.roll_number}
                      </span>
                      <span className="font-medium">{s.full_name}</span>
                    </div>
                    <span className="font-mono text-xs text-[#71717A]">
                      From {s.enrolled_from}
                    </span>
                  </li>
                ))}
              </ul>
            </section>
          </div>
        )}

        {activeTab === "attendance" && (
          <div className="space-y-6">
            <section className="bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl p-6 flex flex-wrap items-end justify-between gap-4">
              <div className="flex flex-wrap items-end gap-3">
                <div>
                  <label className="block text-xs text-[#71717A] mb-1">
                    From
                  </label>
                  <input
                    type="date"
                    value={pdfFrom}
                    onChange={(e) => setPdfFrom(e.target.value)}
                    className="h-9 px-3 rounded-lg border border-[#E4E4E7] font-mono text-xs"
                  />
                </div>
                <div>
                  <label className="block text-xs text-[#71717A] mb-1">
                    To
                  </label>
                  <input
                    type="date"
                    value={pdfTo}
                    onChange={(e) => setPdfTo(e.target.value)}
                    className="h-9 px-3 rounded-lg border border-[#E4E4E7] font-mono text-xs"
                  />
                </div>
                <button
                  type="button"
                  onClick={handleExportTabularPdf}
                  className="h-9 px-4 rounded-lg bg-[#2563EB] text-[#FFFFFF] text-xs font-medium inline-flex items-center gap-1.5"
                >
                  <Download className="w-4 h-4" />
                  Export Rows &amp; Columns PDF
                </button>
              </div>

              <div className="flex flex-wrap items-end gap-3">
                <div>
                  <label className="block text-xs text-[#71717A] mb-1">
                    Session Date
                  </label>
                  <input
                    type="date"
                    value={attDate}
                    onChange={(e) => setAttDate(e.target.value)}
                    className="h-9 px-3 rounded-lg border border-[#E4E4E7] font-mono text-xs"
                  />
                </div>
                <div>
                  <label className="block text-xs text-[#71717A] mb-1">
                    Slot
                  </label>
                  <select
                    value={attSlot}
                    onChange={(e) => setAttSlot(e.target.value as SessionSlot)}
                    className="h-9 px-3 rounded-lg border border-[#E4E4E7] text-xs bg-[#FFFFFF]"
                  >
                    <option value="morning">Morning</option>
                    <option value="afternoon">After Lunch</option>
                  </select>
                </div>
                <label className="inline-flex items-center gap-2 h-9 px-2 text-xs">
                  <input
                    type="checkbox"
                    checked={attHeld}
                    onChange={(e) => setAttHeld(e.target.checked)}
                  />
                  Held
                </label>
                <button
                  type="button"
                  onClick={handleOpenAttendanceSession}
                  className="h-9 px-4 rounded-lg border border-[#E4E4E7] text-xs font-medium hover:bg-[#F4F4F5]"
                >
                  Load / Edit Session
                </button>
              </div>
            </section>

            {attSessionId && (
              <section className="bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl overflow-hidden">
                <div className="px-6 py-4 border-b border-[#E4E4E7] flex flex-wrap items-center justify-between gap-3">
                  <h3 className="text-sm font-semibold">
                    Editing {attDate} ·{" "}
                    {attSlot === "morning" ? "Morning" : "After Lunch"}
                  </h3>
                  <div className="flex items-center gap-3">
                    <input
                      type="text"
                      placeholder="Correction reason (optional)"
                      value={attReason}
                      onChange={(e) => setAttReason(e.target.value)}
                      className="h-9 px-3 rounded-lg border border-[#E4E4E7] text-xs w-56"
                    />
                    <button
                      type="button"
                      onClick={handleSaveAttendanceEdits}
                      className="h-9 px-4 rounded-lg bg-[#2563EB] text-[#FFFFFF] text-xs font-medium"
                    >
                      Save Changes
                    </button>
                  </div>
                </div>
                <ul className="divide-y divide-[#E4E4E7]">
                  {students
                    .filter((s) => s.is_active)
                    .map((s) => {
                      const current = attStatuses[s.id] ?? "absent";
                      return (
                        <li
                          key={s.id}
                          className="px-6 py-3 flex items-center justify-between gap-4"
                        >
                          <div>
                            <span className="font-mono text-xs text-[#71717A] mr-3">
                              {s.roll_number}
                            </span>
                            <span className="text-sm font-medium">
                              {s.full_name}
                            </span>
                          </div>
                          <div className="inline-flex rounded-lg border border-[#E4E4E7] p-0.5 bg-[#F9FAFB]">
                            {(["present", "absent", "od"] as const).map((st) => (
                              <button
                                key={st}
                                type="button"
                                onClick={() =>
                                  setAttStatuses((prev) => ({
                                    ...prev,
                                    [s.id]: st,
                                  }))
                                }
                                className={`px-3 py-1 rounded-md text-xs font-medium uppercase ${
                                  current === st
                                    ? st === "present"
                                      ? "bg-[#ECFDF5] text-[#047857]"
                                      : st === "absent"
                                        ? "bg-[#FEF2F2] text-[#B91C1C]"
                                        : "bg-[#FFFBEB] text-[#B45309]"
                                    : "text-[#71717A]"
                                }`}
                              >
                                {st === "od" ? "OD" : st[0].toUpperCase()}
                              </button>
                            ))}
                          </div>
                        </li>
                      );
                    })}
                </ul>
              </section>
            )}
          </div>
        )}

        {activeTab === "audit" && (
          <section className="bg-[#FFFFFF] border border-[#E4E4E7] rounded-xl overflow-hidden">
            <div className="px-6 py-4 border-b border-[#E4E4E7] flex items-center justify-between">
              <h2 className="text-base font-semibold">
                Attendance Audit Trail
              </h2>
              <span className="font-mono text-xs text-[#71717A]">
                Latest 50 changes
              </span>
            </div>
            {auditLogs.length === 0 ? (
              <p className="px-6 py-8 text-sm text-[#71717A]">
                No attendance changes recorded yet.
              </p>
            ) : (
              <ul className="divide-y divide-[#E4E4E7]">
                {auditLogs.map((a) => (
                  <li
                    key={a.id}
                    className="px-6 py-3.5 flex flex-wrap items-center justify-between gap-4 text-sm"
                  >
                    <div>
                      <span className="font-mono text-xs text-[#71717A] mr-2">
                        {a.students?.roll_number}
                      </span>
                      <span className="font-medium">
                        {a.students?.full_name}
                      </span>
                      <span className="text-xs text-[#71717A] ml-2">
                        ({a.attendance_sessions?.session_date}{" "}
                        {a.attendance_sessions?.session_slot === "morning"
                          ? "AM"
                          : "PM"}
                        )
                      </span>
                      {a.reason && (
                        <p className="text-xs text-[#71717A] mt-0.5">
                          Reason: {a.reason}
                        </p>
                      )}
                    </div>
                    <div className="text-right">
                      <p className="font-mono text-xs">
                        {a.old_status ?? "init"} → {a.new_status}
                      </p>
                      <p className="text-xs text-[#71717A]">
                        By {a.profiles?.full_name ?? "Unknown"}
                      </p>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </section>
        )}
      </main>
    </div>
  );
}
