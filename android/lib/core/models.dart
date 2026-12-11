enum AttendanceStatus {
  present('present', 'P', 'Present'),
  absent('absent', 'A', 'Absent'),
  od('od', 'OD', 'Official Duty');

  const AttendanceStatus(this.dbValue, this.shortLabel, this.label);
  final String dbValue;
  final String shortLabel;
  final String label;

  static AttendanceStatus fromDb(String value) {
    return AttendanceStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => AttendanceStatus.absent,
    );
  }
}

enum SessionSlot {
  morning('morning', 'Morning'),
  afternoon('afternoon', 'After Lunch');

  const SessionSlot(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static SessionSlot fromDb(String value) {
    return SessionSlot.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => SessionSlot.morning,
    );
  }
}

class ClassInfo {
  const ClassInfo({
    required this.id,
    required this.name,
    required this.year,
    required this.department,
    required this.academicStartDate,
    required this.timezone,
  });

  final String id;
  final String name;
  final String year;
  final String department;
  final String academicStartDate;
  final String timezone;

  factory ClassInfo.fromMap(Map<String, dynamic> m) {
    return ClassInfo(
      id: m['id'] as String,
      name: m['name'] as String,
      year: m['year'] as String,
      department: m['department'] as String,
      academicStartDate: m['academic_start_date'] as String,
      timezone: (m['timezone'] as String?) ?? 'Asia/Kolkata',
    );
  }
}

class StudentModel {
  const StudentModel({
    required this.id,
    required this.classId,
    required this.rollNumber,
    required this.fullName,
    required this.enrolledFrom,
    required this.enrolledUntil,
    required this.isActive,
  });

  final String id;
  final String classId;
  final String rollNumber;
  final String fullName;
  final String enrolledFrom;
  final String? enrolledUntil;
  final bool isActive;

  factory StudentModel.fromMap(Map<String, dynamic> m) {
    return StudentModel(
      id: m['id'] as String,
      classId: m['class_id'] as String,
      rollNumber: m['roll_number'] as String,
      fullName: m['full_name'] as String,
      enrolledFrom: m['enrolled_from'] as String,
      enrolledUntil: m['enrolled_until'] as String?,
      isActive: (m['is_active'] as bool?) ?? true,
    );
  }
}

class AttendanceSessionModel {
  const AttendanceSessionModel({
    required this.id,
    required this.classId,
    required this.sessionDate,
    required this.sessionSlot,
    required this.held,
  });

  final String id;
  final String classId;
  final String sessionDate;
  final SessionSlot sessionSlot;
  final bool held;

  factory AttendanceSessionModel.fromMap(Map<String, dynamic> m) {
    return AttendanceSessionModel(
      id: m['id'] as String,
      classId: m['class_id'] as String,
      sessionDate: m['session_date'] as String,
      sessionSlot: SessionSlot.fromDb(m['session_slot'] as String),
      held: (m['held'] as bool?) ?? true,
    );
  }
}
