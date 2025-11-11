import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../model/progresslog.dart';

class TaskProgressScreen extends StatelessWidget {
  final int taskId;
  final String taskTitle;
  const TaskProgressScreen({super.key, required this.taskId, required this.taskTitle});

  Future<List<ProgressLog>> _load() async {
    final rows = await AppDb.instance.query('progress_logs', where: 'task_id = ?', whereArgs: [taskId], orderBy: 'date DESC');
    return rows.map(ProgressLog.fromMap).toList();
  }

  Future<double> _total() async {
    final rows = await (await AppDb.instance.db).rawQuery('SELECT SUM(hours) as h FROM progress_logs WHERE task_id = ?', [taskId]);
    final h = rows.first['h'] as num?;
    return (h ?? 0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Progress â€¢ $taskTitle')),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([_load(), _total()]),
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final logs = s.data![0] as List<ProgressLog>;
          final total = s.data![1] as double;
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: ListTile(
                  title: const Text('Total Logged'),
                  subtitle: Text('${total.toStringAsFixed(1)} h'),
                ),
              ),
              const SizedBox(height: 8),
              ...logs.map((e) {
                final hrs = e.hours;
                final h = hrs.truncate();
                final m = ((hrs - h) * 60).round();
                String dur = '';
                if (h > 0) dur = '$h h';
                if (m > 0) dur = dur.isEmpty ? '$m m' : '$dur $m m';
                if (dur.isEmpty) dur = '0 m';
                return Card(
                  child: ListTile(
                    title: Text('${DateFormat.yMMMd().add_Hm().format(e.date)} â€¢ $dur'),
                    subtitle: (e.remark == null || e.remark!.isEmpty) ? null : Text(e.remark!),
                  ),
                );
              })
            ],
          );
        },
      ),
    );
  }
}



