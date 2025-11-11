import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';

class TodayWorkingScreen extends StatelessWidget {
  const TodayWorkingScreen({super.key});

  Future<List<_Entry>> _load() async {
    final db = await AppDb.instance.db;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final sIso = start.toIso8601String();
    final eIso = end.toIso8601String();

    final logRows = await db.rawQuery(
      '''
SELECT pl.date as start,
       pl.hours as hours,
       pl.task_id as task_id,
       t.title as task_title,
       g.title as goal_title
  FROM progress_logs pl
  JOIN tasks t ON pl.task_id = t.id
  JOIN goals g ON t.goal_id = g.id
 WHERE pl.date >= ? AND pl.date < ?
 ORDER BY pl.date ASC
''',
      [sIso, eIso],
    );

    final todoRows = await db.rawQuery(
      '''
SELECT td.due_at as start,
       td.planned_minutes as pm,
       td.task_id as task_id,
       td.title as todo_title,
       t.title as task_title,
       g.title as goal_title
  FROM todos td
  LEFT JOIN tasks t ON td.task_id = t.id
  LEFT JOIN goals g ON t.goal_id = g.id
 WHERE td.done = 1
   AND td.planned_minutes IS NOT NULL AND td.planned_minutes > 0
   AND td.due_at >= ? AND td.due_at < ?
 ORDER BY td.due_at ASC
''',
      [sIso, eIso],
    );

    // Aggregate logs per task for today: earliest start and total minutes
    final Map<int, DateTime> earliestLogStart = {};
    final Map<int, int> totalLogMinutes = {};
    for (final r in logRows) {
      final int taskId = (r['task_id'] as num).toInt();
      final start = DateTime.parse(r['start'] as String);
      final minutes = ((r['hours'] as num?)?.toDouble() ?? 0.0) * 60.0;
      final addMin = minutes.isFinite ? minutes.round() : 0;
      final prevStart = earliestLogStart[taskId];
      if (prevStart == null || start.isBefore(prevStart)) {
        earliestLogStart[taskId] = start;
      }
      totalLogMinutes[taskId] = (totalLogMinutes[taskId] ?? 0) + addMin;
    }

    final entries = <_Entry>[];
    // Build done-todo entries, merging any logs for the same task into the label as a remark
    for (final r in todoRows) {
      final start = DateTime.parse(r['start'] as String);
      final pm = (r['pm'] as num?)?.toInt() ?? 0;
      final end = start.add(Duration(minutes: pm));
      final task = (r['task_title'] as String?) ?? '';
      final goal = (r['goal_title'] as String?) ?? '';
      final todoTitle = (r['todo_title'] as String?) ?? '';
      final int? taskId = (r['task_id'] as num?)?.toInt();

      String base;
      if (task.isNotEmpty) {
        final ctx = goal.isNotEmpty ? '$task | $goal' : task;
        base = todoTitle.isNotEmpty ? '$todoTitle — $ctx' : ctx;
      } else {
        base = todoTitle;
      }

      String label = base;
      if (taskId != null && earliestLogStart.containsKey(taskId)) {
        final fmt = DateFormat.Hm();
        final t = fmt.format(earliestLogStart[taskId]!);
        final m = totalLogMinutes[taskId] ?? 0;
        final remark = 'log at $t as ${m} min';
        label = '$base  —  $remark';
        // Consume logs for this task so we don't add a separate log entry below
        earliestLogStart.remove(taskId);
        totalLogMinutes.remove(taskId);
      }

      entries.add(_Entry(start: start, end: end, label: label, kind: _Kind.todoDone));
    }

    // Add remaining log-only entries (tasks that have logs but no done todo today)
    for (final r in logRows) {
      final int taskId = (r['task_id'] as num).toInt();
      if (!earliestLogStart.containsKey(taskId)) continue; // was merged into a todo
      final start = DateTime.parse(r['start'] as String);
      final hours = (r['hours'] as num?)?.toDouble() ?? 0.0;
      final end = start.add(Duration(minutes: (hours * 60).round()));
      final task = (r['task_title'] as String?) ?? '';
      final goal = (r['goal_title'] as String?) ?? '';
      final label = goal.isNotEmpty ? '$task | $goal' : task;
      entries.add(_Entry(start: start, end: end, label: label, kind: _Kind.log));
    }

    entries.sort((a, b) => a.start.compareTo(b.start));
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Today's Progress")),
      body: FutureBuilder<List<_Entry>>(
        future: _load(),
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final entries = s.data ?? const <_Entry>[];
          if (entries.isEmpty) {
            return const Center(child: Text('No progress yet today.'));
          }
          final fmt = DateFormat.Hm();
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (_, i) {
              final e = entries[i];
              final time = '${fmt.format(e.start)} - ${fmt.format(e.end)}';
              return ListTile(
                leading: Icon(e.kind == _Kind.log ? Icons.timer : Icons.check_circle, color: e.kind == _Kind.log ? Colors.blue : Colors.green),
                title: Text(e.label),
                subtitle: Text(time),
              );
            },
          );
        },
      ),
    );
  }
}

enum _Kind { log, todoDone }

class _Entry {
  final DateTime start;
  final DateTime end;
  final String label;
  final _Kind kind;
  const _Entry({required this.start, required this.end, required this.label, required this.kind});
}
