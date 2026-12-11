import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme.dart';
import '../../core/models.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.classInfo,
    required this.onUpdated,
  });

  final ClassInfo classInfo;
  final ValueChanged<ClassInfo> onUpdated;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _supabase = Supabase.instance.client;
  late String _startDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _startDate = widget.classInfo.academicStartDate;
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_startDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;

    final formatted = DateFormat('yyyy-MM-dd').format(picked);
    if (!mounted) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recalculate All Percentages?'),
        content: Text(
          'Changing the academic start date to $formatted will recalculate attendance percentages for every student in ${widget.classInfo.name}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _saving = true);
    try {
      await _supabase
          .from('classes')
          .update({'academic_start_date': formatted})
          .eq('id', widget.classInfo.id);

      setState(() => _startDate = formatted);
      widget.onUpdated(
        ClassInfo(
          id: widget.classInfo.id,
          name: widget.classInfo.name,
          year: widget.classInfo.year,
          department: widget.classInfo.department,
          academicStartDate: formatted,
          timezone: widget.classInfo.timezone,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Class Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              title: const Text('Class'),
              subtitle: Text(
                'Year ${widget.classInfo.year} · ${widget.classInfo.department}',
              ),
              trailing: Text(widget.classInfo.name),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: const Text('Academic Start Date'),
              subtitle: const Text(
                'Defines which held sessions count toward student percentages.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              trailing: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : OutlinedButton(
                      onPressed: _pickDate,
                      child: Text(_startDate),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
