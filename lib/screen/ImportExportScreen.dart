import 'dart:io';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../helper/appdb.dart';

class ImportExportScreen extends StatelessWidget {
  const ImportExportScreen({super.key});

  // Helpers to coerce dynamic values coming from Excel into DB-friendly types.
  static int _asInt(dynamic v, {int defaultValue = 0}) {
    if (v == null) return defaultValue;
    if (v is int) return v;
    if (v is double) return v.round();
    if (v is bool) return v ? 1 : 0;
    final s = v.toString();
    return int.tryParse(s) ?? defaultValue;
  }

  static double? _asDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString());
  }

  Future<void> _exportExcel(BuildContext context) async {
    final db = AppDb.instance;
    final excel = Excel.createExcel();
    CellValue _cell(dynamic v) {
      if (v == null) return  TextCellValue('');
      if (v is int) return IntCellValue(v);
      if (v is num) return DoubleCellValue(v.toDouble());
      return TextCellValue(v.toString());
    }

    Future<void> sheetFrom(
      String name,
      List<String> headers,
      List<List<dynamic>> rows,
    ) async {
      final s = excel[name]
        ..insertRowIterables(
          headers.map<CellValue>((h) => TextCellValue(h)).toList(),
          0,
        );
      for (final r in rows) {
        s.appendRow(r.map<CellValue>(_cell).toList());
      }
    }

    final goals = await db.query('goals');
    await sheetFrom(
      'goals',
      ['id', 'title', 'description', 'end_date'],
      goals
          .map((m) => [m['id'], m['title'], m['description'], m['end_date']])
          .toList(),
    );

    final tasks = await db.query('tasks');
    await sheetFrom(
      'tasks',
      ['id', 'goal_id', 'title', 'note', 'is_done', 'planned_hours'],
      tasks
          .map((m) => [
                m['id'],
                m['goal_id'],
                m['title'],
                m['note'],
                m['is_done'],
                m['planned_hours'],
              ])
          .toList(),
    );

    final logs = await db.query('progress_logs');
    await sheetFrom(
      'progress_logs',
      ['id', 'task_id', 'date', 'hours', 'remark'],
      logs
          .map((m) => [m['id'], m['task_id'], m['date'], m['hours'], m['remark']])
          .toList(),
    );

    // Accounts (single row app, but export all rows just in case)
    final accounts = await db.query('accounts');
    await sheetFrom(
      'accounts',
      ['id', 'name', 'pin', 'created_at'],
      accounts
          .map((m) => [m['id'], m['name'], m['pin'], m['created_at']])
          .toList(),
    );

    // Policy (single logical row id=1)
    final policyRows = await (await db.db).query('policy', where: 'id = 1');
    await sheetFrom(
      'policy',
      ['id', 'daily_hours', 'weekly_hours', 'monthly_tasks'],
      policyRows
          .map((m) => [m['id'], m['daily_hours'], m['weekly_hours'], m['monthly_tasks']])
          .toList(),
    );

    // Achievements
    final ach = await db.query('achievements');
    await sheetFrom(
      'achievements',
      ['key', 'shown_at', 'dismissed_until'],
      ach
          .map((m) => [m['key'], m['shown_at'], m['dismissed_until']])
          .toList(),
    );

    // Intentionally skip exporting To-Dos for faster processing.

    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'self_control_export.xlsx'));
    await file.writeAsBytes(excel.encode()!);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Exported to: ${file.path}')));
    }
  }

  Future<void> _importExcel(BuildContext context) async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['xlsx']);
    if (result == null) return;
    final bytes = File(result.files.single.path!).readAsBytesSync();
    final ex = Excel.decodeBytes(bytes);
    final db = AppDb.instance;

    Future<void> importSheet(
      String name,
      Future<void> Function(List<Data?> header, List<Data?> row) handleRow,
    ) async {
      final sheet = ex[name];
      if (sheet == null) return;
      final rows = sheet.rows;
      if (rows.isEmpty) return;
      final header = rows.first;
      for (var i = 1; i < rows.length; i++) {
        await handleRow(header, rows[i]);
      }
    }

    await importSheet('goals', (h, r) async {
      final m = {
        for (var i = 0; i < h.length; i++) h[i]?.value.toString(): r[i]?.value
      };
      await (await db.db).insert(
        'goals',
        {
          'id': m['id'],
          'title': m['title'],
          'description': m['description'],
          'end_date': m['end_date'] ?? DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    await importSheet('tasks', (h, r) async {
      final m = {
        for (var i = 0; i < h.length; i++) h[i]?.value.toString(): r[i]?.value
      };
      await (await db.db).insert(
        'tasks',
        {
          'id': m['id'],
          'goal_id': m['goal_id'],
          'title': m['title'],
          'note': m['note'],
          'is_done': _asInt(m['is_done'], defaultValue: 0),
          'planned_hours': _asDouble(m['planned_hours']),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    await importSheet('progress_logs', (h, r) async {
      final m = {
        for (var i = 0; i < h.length; i++) h[i]?.value.toString(): r[i]?.value
      };
      await (await db.db).insert(
        'progress_logs',
        {
          'id': m['id'],
          'task_id': m['task_id'],
          'date': m['date'] ?? DateTime.now().toIso8601String(),
          'hours': _asDouble(m['hours']) ?? 0,
          'remark': m['remark'],
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    // Accounts: single-account app — replace existing with first imported row
    await importSheet('accounts', (h, r) async {
      final m = {
        for (var i = 0; i < h.length; i++) h[i]?.value.toString(): r[i]?.value
      };
      final database = await db.db;
      // Clear then insert one (or multiple if file has them)
      // Using replace to keep id stable if provided
      await database.insert(
        'accounts',
        {
          'id': m['id'],
          'name': m['name'],
          'pin': m['pin'],
          'created_at': m['created_at'] ?? DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    // Policy: ensure id = 1 row exists and update values
    await importSheet('policy', (h, r) async {
      final m = {
        for (var i = 0; i < h.length; i++) h[i]?.value.toString(): r[i]?.value
      };
      final database = await db.db;
      await database.insert(
        'policy',
        {
          'id': 1,
          'daily_hours': _asDouble(m['daily_hours']) ?? 0.0,
          'weekly_hours': _asDouble(m['weekly_hours']) ?? 0.0,
          'monthly_tasks': _asInt(m['monthly_tasks'], defaultValue: 0),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    // Achievements: upsert all rows
    await importSheet('achievements', (h, r) async {
      final m = {
        for (var i = 0; i < h.length; i++) h[i]?.value.toString(): r[i]?.value
      };
      await (await db.db).insert(
        'achievements',
        {
          'key': m['key'],
          'shown_at': m['shown_at'],
          'dismissed_until': m['dismissed_until'],
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    // Intentionally skip importing To-Dos (daily or otherwise) as requested.

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Import completed')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import / Export')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: () => _exportExcel(context),
              icon: const Icon(Icons.file_download),
              label: const Text('Export (Goals, Tasks, Progress, Account, Policy, Achievements)'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => _importExcel(context),
              icon: const Icon(Icons.file_upload),
              label: const Text('Import (Goals, Tasks, Progress, Account, Policy, Achievements)'),
            ),
          ],
        ),
      ),
    );
  }
}
