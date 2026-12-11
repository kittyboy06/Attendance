import jsPDF from "jspdf";
import autoTable from "jspdf-autotable";
import type { AttendanceStatus, SessionSlot } from "@/lib/attendance";

export interface TabularPdfSession {
  id: string;
  session_date: string;
  session_slot: SessionSlot;
  held: boolean;
}

export interface TabularPdfStudent {
  id: string;
  roll_number: string;
  full_name: string;
  enrolled_from: string;
  enrolled_until: string | null;
}

export interface TabularPdfRecord {
  session_id: string;
  student_id: string;
  status: AttendanceStatus;
}

const STATUS_SHORT: Record<AttendanceStatus, string> = {
  present: "P",
  absent: "A",
  od: "OD",
};

export function exportAttendanceMatrixPdf(params: {
  className: string;
  fromDate: string;
  toDate: string;
  students: TabularPdfStudent[];
  sessions: TabularPdfSession[];
  records: TabularPdfRecord[];
}) {
  const doc = new jsPDF({ orientation: "landscape", unit: "pt", format: "a4" });

  const heldSessions = params.sessions
    .filter((s) => s.held)
    .sort((a, b) => {
      if (a.session_date !== b.session_date) {
        return a.session_date < b.session_date ? -1 : 1;
      }
      return a.session_slot === "morning" ? -1 : 1;
    });

  const recordMap = new Map<string, AttendanceStatus>();
  for (const r of params.records) {
    recordMap.set(`${r.session_id}:${r.student_id}`, r.status);
  }

  doc.setFont("helvetica", "bold");
  doc.setFontSize(14);
  doc.text(`${params.className} — Attendance Register`, 40, 38);

  doc.setFont("helvetica", "normal");
  doc.setFontSize(9);
  doc.setTextColor(100);
  doc.text(
    `Range: ${params.fromDate} to ${params.toDate}   |   Held sessions: ${heldSessions.length}   |   Students: ${params.students.length}   |   Exported: ${new Date().toISOString().slice(0, 16).replace("T", " ")} UTC`,
    40,
    54
  );
  doc.setTextColor(0);

  const sessionHeaders = heldSessions.map((s) => {
    const mmdd = s.session_date.slice(5);
    const slot = s.session_slot === "morning" ? "AM" : "PM";
    return `${mmdd}\n${slot}`;
  });

  const head = [
    ["Roll No", "Student Name", ...sessionHeaders, "Att.", "Total", "%"],
  ];

  const body = params.students.map((st) => {
    let attended = 0;
    let total = 0;

    const cells = heldSessions.map((sess) => {
      const enrolled =
        st.enrolled_from <= sess.session_date &&
        (!st.enrolled_until || st.enrolled_until >= sess.session_date);

      if (!enrolled) return "-";

      const status = recordMap.get(`${sess.id}:${st.id}`) ?? "absent";
      total += 1;
      if (status === "present" || status === "od") attended += 1;
      return STATUS_SHORT[status];
    });

    const pct = total === 0 ? "-" : `${((attended / total) * 100).toFixed(1)}%`;

    return [
      st.roll_number,
      st.full_name,
      ...cells,
      String(attended),
      String(total),
      pct,
    ];
  });

  autoTable(doc, {
    head,
    body,
    startY: 68,
    styles: {
      fontSize: 7.5,
      cellPadding: 3,
      halign: "center",
      valign: "middle",
    },
    columnStyles: {
      0: { halign: "left", cellWidth: 62 },
      1: { halign: "left", cellWidth: 110 },
    },
    headStyles: {
      fillColor: [37, 99, 235],
      textColor: 255,
      fontStyle: "bold",
    },
    alternateRowStyles: {
      fillColor: [249, 250, 251],
    },
  });

  const safeClass = params.className.replace(/[^a-zA-Z0-9_-]+/g, "_");
  doc.save(`Attendance_${safeClass}_${params.fromDate}_to_${params.toDate}.pdf`);
}
