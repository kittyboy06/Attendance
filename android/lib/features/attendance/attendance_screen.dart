import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme.dart';
import '../../core/models.dart';
import '../export/pdf_register_service.dart';
import '../history/audit_history_screen.dart';
import '../roster/roster_screen.dart';
import '../settings/settings_screen.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({
    super.key,
    required this.initialClass,
    required this.onSignOut,
    required this.onLockApp,
  });

  final ClassInfo initialClass;
  final VoidCallback onSignOut;
  final VoidCallback onLockApp;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final _supabase = Supabase.instance.client;
  final _searchCtrl = TextEditingController();

  late ClassInfo _classInfo;
  DateTime _selectedDate = DateTime.now();
  SessionSlot _selectedSlot =
      DateTime.now().hour < 13 ? SessionSlot.morning : SessionSlot.afternoon;

  AttendanceSessionModel? _session;
  List<StudentModel> _students = [];
  Map<String, AttendanceStatus> _savedStatuses = {};
  Map<String, AttendanceStatus> _draftStatuses = {};

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _classInfo = widget.initialClass;
    _loadSession();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _formattedDate => DateFormat('yyyy-MM-dd').format(_selectedDate);
  String get _displayDate => DateFormat('dd MMM yyyy').format(_selectedDate);

  int get _dirtyCount {
    var count = 0;
    for (final entry in _draftStatuses.entries) {
      if (_savedStatuses[entry.key] != entry.value) count++;
    }
    return count;
  }

  Future<void> _loadSession({bool? overrideHeld}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final sessionRes = await _supabase.rpc(
        'create_or_open_session',
        params: {
          'p_class_id': _classInfo.id,
          'p_session_date': _formattedDate,
          'p_session_slot': _selectedSlot.dbValue,
          'p_held': overrideHeld,
        },
      );

      final session =
          AttendanceSessionModel.fromMap(sessionRes as Map<String, dynamic>);

      final studentsData = await _supabase
          .from('students')
          .select()
          .eq('class_id', _classInfo.id)
          .eq('is_active', true)
          .lte('enrolled_from', _formattedDate)
          .order('roll_number');

      final students = (studentsData as List)
          .map((e) => StudentModel.fromMap(e as Map<String, dynamic>))
          .where((s) =>
              s.enrolledUntil == null ||
              s.enrolledUntil!.compareTo(_formattedDate) >= 0)
          .toList();

      final recordsData = await _supabase
          .from('attendance_records')
          .select('student_id, status')
          .eq('session_id', session.id);

      final statusMap = <String, AttendanceStatus>{};
      for (final s in students) {
        statusMap[s.id] = AttendanceStatus.absent;
      }
      for (final r in recordsData as List) {
        final m = r as Map<String, dynamic>;
        statusMap[m['student_id'] as String] =
            AttendanceStatus.fromDb(m['status'] as String);
      }

      if (!mounted) return;
      setState(() {
        _session = session;
        _students = students;
        _savedStatuses = Map<String, AttendanceStatus>.from(statusMap);
        _draftStatuses = Map<String, AttendanceStatus>.from(statusMap);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Failed to load session: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllPresent() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark All Present?'),
        content: Text(
          'Set all ${_students.length} students in ${_selectedSlot.label} on $_displayDate to Present. You can adjust individual students before saving.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() {
        for (final s in _students) {
          _draftStatuses[s.id] = AttendanceStatus.present;
        }
      });
    }
  }

  Future<void> _saveChanges() async {
    final session = _session;
    if (session == null || _dirtyCount == 0) return;

    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    String? reason;
    if (_formattedDate != todayStr) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Past Session Edit'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'Correction reason (optional)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      reason = ctrl.text.trim();
    }

    setState(() => _saving = true);
    try {
      final updates = _draftStatuses.entries
          .where((e) => _savedStatuses[e.key] != e.value)
          .map((e) => {'student_id': e.key, 'status': e.value.dbValue})
          .toList();

      await _supabase.rpc(
        'save_attendance_batch',
        params: {
          'p_session_id': session.id,
          'p_updates': updates,
          'p_reason': (reason == null || reason.isEmpty) ? null : reason,
        },
      );

      if (!mounted) return;
      setState(() {
        _savedStatuses = Map<String, AttendanceStatus>.from(_draftStatuses);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved ${updates.length} change(s).')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = _students.where((s) {
      if (query.isEmpty) return true;
      return s.rollNumber.toLowerCase().contains(query) ||
          s.fullName.toLowerCase().contains(query);
    }).toList();

    var pCount = 0;
    var aCount = 0;
    var odCount = 0;
    for (final s in _students) {
      final st = _draftStatuses[s.id] ?? AttendanceStatus.absent;
      if (st == AttendanceStatus.present) pCount++;
      if (st == AttendanceStatus.absent) aCount++;
      if (st == AttendanceStatus.od) odCount++;
    }

    final held = _session?.held ?? true;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${_classInfo.name} · Attendance',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: 'Export Daily PDF',
            onPressed: _session == null
                ? null
                : () => PdfRegisterService.shareDailyRegister(
                      classInfo: _classInfo,
                      session: _session!,
                      students: _students,
                      statuses: _draftStatuses,
                    ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'roster') {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RosterScreen(classInfo: _classInfo),
                  ),
                );
                _loadSession();
              } else if (value == 'history') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AuditHistoryScreen(classInfo: _classInfo),
                  ),
                );
              } else if (value == 'settings') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(
                      classInfo: _classInfo,
                      onUpdated: (updated) =>
                          setState(() => _classInfo = updated),
                    ),
                  ),
                );
              } else if (value == 'lock') {
                widget.onLockApp();
              } else if (value == 'signout') {
                widget.onSignOut();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'roster', child: Text('Manage Roster')),
              PopupMenuItem(value: 'history', child: Text('Audit History')),
              PopupMenuItem(value: 'settings', child: Text('Class Settings')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'lock', child: Text('Lock App')),
              PopupMenuItem(value: 'signout', child: Text('Sign Out')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () {
                            setState(() {
                              _selectedDate = _selectedDate
                                  .subtract(const Duration(days: 1));
                            });
                            _loadSession();
                          },
                        ),
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _selectedDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setState(() => _selectedDate = picked);
                              _loadSession();
                            }
                          },
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                                color: AppColors.cobalt,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _displayDate,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: DateFormat('yyyy-MM-dd')
                                      .format(_selectedDate) ==
                                  DateFormat('yyyy-MM-dd')
                                      .format(DateTime.now())
                              ? null
                              : () {
                                  setState(() {
                                    _selectedDate = _selectedDate
                                        .add(const Duration(days: 1));
                                  });
                                  _loadSession();
                                },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<SessionSlot>(
                      segments: const [
                        ButtonSegment(
                          value: SessionSlot.morning,
                          label: Text('Morning'),
                        ),
                        ButtonSegment(
                          value: SessionSlot.afternoon,
                          label: Text('After Lunch'),
                        ),
                      ],
                      selected: {_selectedSlot},
                      onSelectionChanged: (val) {
                        setState(() => _selectedSlot = val.first);
                        _loadSession();
                      },
                    ),
                    const Divider(height: 20, color: AppColors.border),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Switch(
                              value: held,
                              activeThumbColor: AppColors.cobalt,
                              onChanged: (v) => _loadSession(overrideHeld: v),
                            ),
                            const SizedBox(width: 4),
                            const Text('Session Held'),
                          ],
                        ),
                        OutlinedButton(
                          onPressed: held && _students.isNotEmpty
                              ? _markAllPresent
                              : null,
                          child: const Text('Mark All Present'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search, size: 20),
                hintText: 'Search',
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: _loadSession,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : !held
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'This session is marked as Not Held and is excluded from percentages.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.muted),
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              color: AppColors.border,
                            ),
                            itemBuilder: (context, index) {
                              final s = filtered[index];
                              final status = _draftStatuses[s.id] ??
                                  AttendanceStatus.absent;

                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            s.rollNumber,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                          Text(
                                            s.fullName,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    _StatusPillGroup(
                                      value: status,
                                      onChanged: (next) => setState(
                                        () => _draftStatuses[s.id] = next,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$pCount Present · $aCount Absent · $odCount OD',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed:
                        (_dirtyCount == 0 || _saving || !held) ? null : _saveChanges,
                    child: Text(
                      _saving
                          ? 'Saving...'
                          : _dirtyCount == 0
                              ? 'All Changes Saved'
                              : 'Save Attendance ($_dirtyCount changes)',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPillGroup extends StatelessWidget {
  const _StatusPillGroup({required this.value, required this.onChanged});

  final AttendanceStatus value;
  final ValueChanged<AttendanceStatus> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.subtleTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: AttendanceStatus.values.map((st) {
          final selected = value == st;
          Color bg = Colors.transparent;
          Color fg = AppColors.muted;
          if (selected) {
            switch (st) {
              case AttendanceStatus.present:
                bg = AppColors.presentBg;
                fg = AppColors.presentText;
                break;
              case AttendanceStatus.absent:
                bg = AppColors.absentBg;
                fg = AppColors.absentText;
                break;
              case AttendanceStatus.od:
                bg = AppColors.odBg;
                fg = AppColors.odText;
                break;
            }
          }
          return GestureDetector(
            onTap: () => onChanged(st),
            child: Container(
              constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                st.shortLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
