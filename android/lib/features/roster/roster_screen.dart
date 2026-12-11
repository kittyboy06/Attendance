import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme.dart';
import '../../core/csv_parser.dart';
import '../../core/models.dart';

class RosterScreen extends StatefulWidget {
  const RosterScreen({super.key, required this.classInfo});
  final ClassInfo classInfo;

  @override
  State<RosterScreen> createState() => _RosterScreenState();
}

class _RosterScreenState extends State<RosterScreen> {
  final _supabase = Supabase.instance.client;
  final _searchController = TextEditingController();

  List<StudentModel> _students = [];
  bool _loading = true;
  String _filter = 'active'; // all | active | inactive

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadStudents() async {
    setState(() => _loading = true);
    try {
      final data = await _supabase
          .from('students')
          .select()
          .eq('class_id', widget.classInfo.id)
          .order('roll_number');
      if (!mounted) return;
      setState(() {
        _students = (data as List)
            .map((e) => StudentModel.fromMap(e as Map<String, dynamic>))
            .toList();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showAddOrEditDialog([StudentModel? existing]) async {
    final rollCtrl = TextEditingController(text: existing?.rollNumber ?? '');
    final nameCtrl = TextEditingController(text: existing?.fullName ?? '');
    final fromCtrl = TextEditingController(
      text: existing?.enrolledFrom ?? widget.classInfo.academicStartDate,
    );
    var isActive = existing?.isActive ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Student' : 'Edit Student'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: rollCtrl,
                  decoration: const InputDecoration(labelText: 'Roll Number'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: fromCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Enrolled From (YYYY-MM-DD)',
                  ),
                ),
                if (existing != null) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active in attendance'),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                ],
              ],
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
      ),
    );

    if (saved != true) return;

    try {
      if (existing == null) {
        await _supabase.from('students').insert({
          'class_id': widget.classInfo.id,
          'roll_number': rollCtrl.text.trim(),
          'full_name': nameCtrl.text.trim(),
          'enrolled_from': fromCtrl.text.trim(),
        });
      } else {
        await _supabase.from('students').update({
          'roll_number': rollCtrl.text.trim(),
          'full_name': nameCtrl.text.trim(),
          'enrolled_from': fromCtrl.text.trim(),
          'is_active': isActive,
        }).eq('id', existing.id);
      }
      await _loadStudents();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    }
  }

  Future<void> _pickAndPreviewCsv() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt'],
    );
    if (files.isEmpty || files.single.path == null) return;

    final raw = await File(files.single.path!).readAsString();
    final existingNorms =
        _students.map((s) => s.rollNumber.trim().toLowerCase()).toSet();
    final parsed = parseRosterCsv(
      rawCsv: raw,
      existingNormalizedRolls: existingNorms,
    );

    if (!mounted) return;

    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Import Roster Preview',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '${parsed.validRows.length} ready · ${parsed.invalidRows.length} skipped',
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  children: [
                    ...parsed.invalidRows.map(
                      (r) => ListTile(
                        dense: true,
                        title: Text(
                          r.rollNumber.isEmpty
                              ? 'Row ${r.rowNumber}'
                              : '${r.rollNumber} · ${r.fullName}',
                        ),
                        trailing: Text(
                          r.error ?? 'Skipped',
                          style: const TextStyle(
                            color: AppColors.absentText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    ...parsed.validRows.map(
                      (r) => ListTile(
                        dense: true,
                        title: Text('${r.rollNumber} · ${r.fullName}'),
                        trailing: const Text(
                          'Ready',
                          style: TextStyle(
                            color: AppColors.presentText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: parsed.validRows.isEmpty
                          ? null
                          : () => Navigator.pop(ctx, true),
                      child: Text('Import ${parsed.validRows.length}'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirm == true && parsed.validRows.isNotEmpty) {
      await _supabase.from('students').insert(
            parsed.validRows
                .map((r) => {
                      'class_id': widget.classInfo.id,
                      'roll_number': r.rollNumber,
                      'full_name': r.fullName,
                      'enrolled_from': widget.classInfo.academicStartDate,
                    })
                .toList(),
          );
      await _loadStudents();
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final filtered = _students.where((s) {
      if (_filter == 'active' && !s.isActive) return false;
      if (_filter == 'inactive' && s.isActive) return false;
      if (query.isEmpty) return true;
      return s.rollNumber.toLowerCase().contains(query) ||
          s.fullName.toLowerCase().contains(query);
    }).toList();

    final activeCount = _students.where((s) => s.isActive).length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.classInfo.name} · Roster',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              '$activeCount active',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _pickAndPreviewCsv,
            icon: const Icon(Icons.upload_file, size: 18),
            label: const Text('CSV'),
          ),
          IconButton(
            onPressed: () => _showAddOrEditDialog(),
            icon: const Icon(Icons.person_add_alt_1),
            tooltip: 'Add Student',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search, size: 20),
                hintText: 'Search',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: ['all', 'active', 'inactive'].map((f) {
                final selected = _filter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f[0].toUpperCase() + f.substring(1)),
                    selected: selected,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: AppColors.border),
                    itemBuilder: (context, index) {
                      final s = filtered[index];
                      return ListTile(
                        onTap: () => _showAddOrEditDialog(s),
                        title: Text(
                          s.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          '${s.rollNumber} · From ${s.enrolledFrom}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                        trailing: Text(
                          s.isActive ? 'Active' : 'Inactive',
                          style: TextStyle(
                            fontSize: 12,
                            color: s.isActive
                                ? AppColors.presentText
                                : AppColors.muted,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
