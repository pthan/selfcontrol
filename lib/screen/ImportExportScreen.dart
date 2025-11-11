import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../helper/appdb.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../provider/taskprovider.dart';

class ImportExportScreen extends ConsumerStatefulWidget {
  const ImportExportScreen({super.key});

  @override
  ConsumerState<ImportExportScreen> createState() => _ImportExportScreenState();
}

class _ImportExportScreenState extends ConsumerState<ImportExportScreen> {
  bool _importing = false;
  double _progress = 0.0; // 0..1
  String _status = '';
  int _processed = 0;
  int _total = 0;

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

  // Excel sometimes yields CellValue types when reading; unwrap to primitives
  static dynamic _unwrapCell(dynamic v) {
    // CellValue has a `value` field; access reflectively to avoid tight coupling
    try {
      if (v != null && v.runtimeType.toString().endsWith('CellValue')) {
        // ignore: avoid_dynamic_calls
        final inner = (v as dynamic).value;
        return inner;
      }
    } catch (_) {}
    return v;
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

    // Working hours aggregates
    final wh = await db.query('working_hr');
    await sheetFrom(
      'working_hr',
      ['id', 'date', 'planned_hours', 'actual_hours'],
      wh
          .map((m) => [
                m['id'],
                m['date'],
                m['planned_hours'],
                m['actual_hours'],
              ])
          .toList(),
    );

    // Loop tasks
    final lt = await db.query('loop_task');
    await sheetFrom(
      'loop_task',
      [
        'id',
        'task_id',
        'title',
        'total_working_hr',
        'goal',
        'task',
        'start_time',
        'end_time',
        'expire_at',
        'is_forever',
        'status',
        'start_at',
      ],
      lt
          .map((m) => [
                m['id'],
                m['task_id'],
                m['title'],
                m['total_working_hr'],
                m['goal'],
                m['task'],
                m['start_time'],
                m['end_time'],
                m['expire_at'],
                m['is_forever'],
                m['status'],
                m['start_at'],
              ])
          .toList(),
    );

    // Note: Skip exporting Accounts as requested.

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

    // Always save to the public Downloads folder using MediaStore where available.
    // On Android <= 9, request legacy storage permission for compatibility.
    String savedPath;
    final Uint8List bytes = Uint8List.fromList(excel.encode()!);
    // Prefer direct write to public Downloads on Android
    try {
      if (Platform.isAndroid) {
        try {
          await Permission.storage.request();
          await Permission.manageExternalStorage.request();
        } catch (_) {}
        String? dlPath;
        try {
          final dlDirs = await getExternalStorageDirectories(type: StorageDirectory.downloads);
          if (dlDirs != null && dlDirs.isNotEmpty) {
            dlPath = dlDirs.first.path;
          }
        } catch (_) {}
        // Heuristic: if path looks app-scoped, try the well-known public path
        final publicDl = Directory('/storage/emulated/0/Download');
        if (await publicDl.exists()) {
          dlPath = publicDl.path;
        }
        if (dlPath != null) {
          final out = File(p.join(dlPath, 'self_control_export.xlsx'));
          await out.writeAsBytes(bytes);
          savedPath = out.path;
        } else {
          throw Exception('Public Downloads directory not found');
        }
      } else {
        throw Exception('Not Android');
      }
    } catch (e_android) {
      // Try FileSaver (uses MediaStore where available)
      try {
        savedPath = await FileSaver.instance.saveFile(
          name: 'self_control_export',
          bytes: bytes,
          ext: 'xlsx',
          mimeType: MimeType.microsoftExcel,
        );
      } catch (e_fs) {
        // Show system Save dialog and write there.
        try {
          final alt = await FilePicker.platform.saveFile(
            dialogTitle: 'Save Export (choose Downloads)',
            type: FileType.custom,
            allowedExtensions: ['xlsx'],
            fileName: 'self_control_export.xlsx',
          );
          if (alt != null) {
            final out = File(alt);
            await out.writeAsBytes(bytes);
            savedPath = out.path;
          } else {
            throw Exception('User cancelled file save');
          }
        } catch (e_picker) {
          // Last resort: app documents directory
          final dir = await getApplicationDocumentsDirectory();
          final file = File(p.join(dir.path, 'self_control_export.xlsx'));
          await file.writeAsBytes(bytes);
          savedPath = file.path;
          // Best-effort log for debugging
          // ignore: avoid_print
          print('Android direct write failed: ' + e_android.toString() +
              '; FileSaver failed: ' + e_fs.toString() +
              '; FilePicker failed: ' + e_picker.toString() +
              '; saved to app docs: ' + savedPath);
        }
      }
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported to: $savedPath'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              OpenFilex.open(savedPath);
            },
          ),
        ),
      );
    }
  }

  Future<void> _importExcel(BuildContext context) async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['xlsx']);
    if (result == null) {
      if (mounted) {
        setState(() {
          _importing = false;
          _status = '';
          _progress = 0.0;
          _processed = 0;
          _total = 0;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _importing = true;
        _progress = 0.0;
        _status = 'Analyzing workbook...';
        _processed = 0;
        _total = 0;
      });
    }
    final bytes = File(result.files.single.path!).readAsBytesSync();
    final ex = Excel.decodeBytes(bytes);
    final db = AppDb.instance;

    final sheetNames = <String>[
      'goals',
      'tasks',
      'progress_logs',
      'working_hr',
      'loop_task',
      'policy',
      'achievements',
    ];
    // Compute total rows to import (excluding header)
    int total = 0;
    final counts = <String, int>{};
    for (final name in sheetNames) {
      try {
        final sh = ex[name];
        final rows = sh?.rows ?? const <List<Data?>>[];
        final c = rows.isEmpty ? 0 : (rows.length - 1);
        counts[name] = c;
        total += c;
      } catch (_) {
        counts[name] = 0;
      }
    }
    if (mounted) {
      setState(() {
        _total = total;
        _processed = 0;
        _progress = total == 0 ? 1.0 : 0.0;
        _status = total == 0 ? 'Nothing to import' : 'Starting import...';
      });
    }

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
        if (mounted && _total > 0) {
          _processed += 1;
          final sheetCount = counts[name] ?? (rows.length - 1);
          setState(() {
            _progress = _processed / _total;
            _status = 'Importing ' + name + ' (' + i.toString() + '/' + sheetCount.toString() + ')';
          });
        }
      }
    }

    try {
      // Wrap inserts in a single transaction for speed and consistency
      await (await db.db).transaction((txn) async {
        Future<void> importWithTxn(String name, Future<void> Function(List<Data?> h, List<Data?> r) handleRow) async {
          final sheet = ex[name];
          if (sheet == null) return;
          final rows = sheet.rows;
          if (rows.isEmpty) return;
          final header = rows.first;
          for (var i = 1; i < rows.length; i++) {
            await handleRow(header, rows[i]);
            if (mounted && _total > 0) {
              _processed += 1;
              // Throttle UI updates to reduce jank
              if (_processed % 10 == 0 || i == rows.length - 1) {
                final sheetCount = counts[name] ?? (rows.length - 1);
                setState(() {
                  _progress = _processed / _total;
                  _status = 'Importing ' + name + ' (' + i.toString() + '/' + sheetCount.toString() + ')';
                });
              }
            }
          }
        }

        await importWithTxn('goals', (h, r) async {
          final m = {
            for (var i = 0; i < h.length; i++) _unwrapCell(h[i]?.value)?.toString(): _unwrapCell(r[i]?.value)
          };
          await txn.insert(
            'goals',
            {
              'id': _asInt(m['id'], defaultValue: 0) == 0 ? null : _asInt(m['id']),
              'title': m['title']?.toString(),
              'description': m['description']?.toString(),
              'end_date': (m['end_date'] ?? DateTime.now().toIso8601String()).toString(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });

        await importWithTxn('tasks', (h, r) async {
          final m = {
            for (var i = 0; i < h.length; i++) _unwrapCell(h[i]?.value)?.toString(): _unwrapCell(r[i]?.value)
          };
          await txn.insert(
            'tasks',
            {
              'id': _asInt(m['id'], defaultValue: 0) == 0 ? null : _asInt(m['id']),
              'goal_id': _asInt(m['goal_id'], defaultValue: 0),
              'title': m['title']?.toString(),
              'note': m['note']?.toString(),
              'is_done': _asInt(m['is_done'], defaultValue: 0),
              'planned_hours': _asDouble(m['planned_hours']),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });

        await importWithTxn('progress_logs', (h, r) async {
          final m = {
            for (var i = 0; i < h.length; i++) _unwrapCell(h[i]?.value)?.toString(): _unwrapCell(r[i]?.value)
          };
          await txn.insert(
            'progress_logs',
            {
              'id': _asInt(m['id'], defaultValue: 0) == 0 ? null : _asInt(m['id']),
              'task_id': _asInt(m['task_id'], defaultValue: 0),
              'date': (m['date'] ?? DateTime.now().toIso8601String()).toString(),
              'hours': _asDouble(m['hours']) ?? 0,
              'remark': m['remark']?.toString(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });

        await importWithTxn('working_hr', (h, r) async {
          final m = {
            for (var i = 0; i < h.length; i++) _unwrapCell(h[i]?.value)?.toString(): _unwrapCell(r[i]?.value)
          };
          await txn.insert(
            'working_hr',
            {
              'id': _asInt(m['id'], defaultValue: 0) == 0 ? null : _asInt(m['id']),
              'date': (m['date'] ?? DateTime.now().toIso8601String()).toString(),
              'planned_hours': _asDouble(m['planned_hours']) ?? 0.0,
              'actual_hours': _asDouble(m['actual_hours']) ?? 0.0,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });

        await importWithTxn('policy', (h, r) async {
          final m = {
            for (var i = 0; i < h.length; i++) _unwrapCell(h[i]?.value)?.toString(): _unwrapCell(r[i]?.value)
          };
          await txn.insert(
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

        await importWithTxn('achievements', (h, r) async {
          final m = {
            for (var i = 0; i < h.length; i++) _unwrapCell(h[i]?.value)?.toString(): _unwrapCell(r[i]?.value)
          };
          await txn.insert(
            'achievements',
            {
              'key': m['key']?.toString(),
              'shown_at': m['shown_at']?.toString(),
              'dismissed_until': m['dismissed_until']?.toString(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });

        await importWithTxn('loop_task', (h, r) async {
          final m = {
            for (var i = 0; i < h.length; i++) _unwrapCell(h[i]?.value)?.toString(): _unwrapCell(r[i]?.value)
          };
          await txn.insert(
            'loop_task',
            {
              'id': _asInt(m['id'], defaultValue: 0) == 0 ? null : _asInt(m['id']),
              'task_id': _asInt(m['task_id'], defaultValue: 0) == 0 ? null : _asInt(m['task_id']),
              'title': m['title']?.toString(),
              'total_working_hr': _asDouble(m['total_working_hr']),
              'goal': m['goal']?.toString(),
              'task': m['task']?.toString(),
              'start_time': m['start_time']?.toString(),
              'end_time': m['end_time']?.toString(),
              'expire_at': m['expire_at']?.toString(),
              'is_forever': _asInt(m['is_forever'], defaultValue: 0),
              'status': (m['status']?.toString() ?? 'running'),
              'start_at': m['start_at']?.toString(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _importing = false;
          _status = 'Error: ' + e.toString();
        });
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: ' + e.toString())),
        );
      }
      return;
    }

    // Note: Skip importing Accounts as requested.

    // Policy: ensure id = 1 row exists and update values
    // Intentionally skip importing To-Dos (daily or otherwise) as requested.

    if (mounted) {
      setState(() {
        _progress = 1.0;
        _status = 'Complete';
        _importing = false;
      });
    }

    // Refresh providers so data reflects immediately in the app
    ref.invalidate(goalsProvider);
    ref.invalidate(tasksByGoalProvider);
    ref.invalidate(logsByTaskProvider);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Import completed')),
      );
    }

    // Auto-hide the progress card shortly after completion
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _status = '';
        _progress = 0.0;
        _processed = 0;
        _total = 0;
        _importing = false;
      });
    });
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
            if (_importing || _progress > 0)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_status.isEmpty ? 'Preparing import...' : _status),
                          if (_total > 0)
                            Text(_processed.toString() + '/' + _total.toString()),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(value: _total == 0 ? null : _progress),
                    ],
                  ),
                ),
              ),
            ElevatedButton.icon(
              onPressed: _importing ? null : () => _exportExcel(context),
              icon: const Icon(Icons.file_download),
              label: const Text('Export (Goals, Tasks, Progress, Working Hours, Loop Tasks, Policy, Achievements)'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _importing ? null : () => _importExcel(context),
              icon: const Icon(Icons.file_upload),
              label: const Text('Import (Goals, Tasks, Progress, Working Hours, Loop Tasks, Policy, Achievements)'),
            ),
          ],
        ),
      ),
    );
  }
}
