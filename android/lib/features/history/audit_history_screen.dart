import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme.dart';
import '../../core/models.dart';

class AuditHistoryScreen extends StatefulWidget {
  const AuditHistoryScreen({super.key, required this.classInfo});
  final ClassInfo classInfo;

  @override
  State<AuditHistoryScreen> createState() => _AuditHistoryScreenState();
}

class _AuditHistoryScreenState extends State<AuditHistoryScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await _supabase
          .from('attendance_audit_log')
          .select(
            'id, old_status, new_status, changed_at, reason, '
            'profiles:changed_by(full_name), '
            'students(roll_number, full_name), '
            'attendance_sessions(session_date, session_slot)',
          )
          .eq('class_id', widget.classInfo.id)
          .order('changed_at', ascending: false)
          .limit(60);

      if (!mounted) return;
      setState(() {
        _logs = List<Map<String, dynamic>>.from(data as List);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audit History')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _logs.isEmpty
              ? const Center(
                  child: Text(
                    'No attendance changes recorded yet.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              : ListView.separated(
                  itemCount: _logs.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppColors.border),
                  itemBuilder: (context, idx) {
                    final item = _logs[idx];
                    final student = item['students'] as Map<String, dynamic>?;
                    final session =
                        item['attendance_sessions'] as Map<String, dynamic>?;
                    final editor = item['profiles'] as Map<String, dynamic>?;
                    final slot = session?['session_slot'] == 'afternoon'
                        ? 'After Lunch'
                        : 'Morning';
                    final reason = item['reason'] as String?;

                    return ListTile(
                      title: Text(
                        '${student?['roll_number'] ?? ''} · ${student?['full_name'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${session?['session_date'] ?? ''} ($slot) · By ${editor?['full_name'] ?? 'CR'}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          if (reason != null && reason.isNotEmpty)
                            Text(
                              'Reason: $reason',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                        ],
                      ),
                      trailing: Text(
                        '${item['old_status'] ?? 'init'} → ${item['new_status']}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
