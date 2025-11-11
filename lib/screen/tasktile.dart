import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../helper/utilities.dart';
import '../model/progresslog.dart';
import '../model/task.dart';
import '../model/todoitem.dart';
import '../service/notificationservice.dart';
import '_LogProgressDialog.dart';
import '_EditTaskDialog.dart';
import 'TaskProgressScreen.dart';

class TaskTile extends StatefulWidget {
  final Task task;
  const TaskTile({super.key, required this.task});

  @override
  State<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends State<TaskTile> {
  Task? _task;

  Future<double> _totalHours() async {
    final rows = await (await AppDb.instance.db).rawQuery(
      'SELECT SUM(hours) as h FROM progress_logs WHERE task_id = ?',
      [_task!.id!],
    );
    final h = rows.first['h'] as num?;
    return (h ?? 0).toDouble();
  }

  Future<bool> _isDone() async {
    final rows = await (await AppDb.instance.db)
        .rawQuery('SELECT is_done FROM tasks WHERE id = ?', [_task!.id!]);
    if (rows.isEmpty) return false;
    final v = rows.first['is_done'] as int?;
    return (v ?? 0) == 1;
  }

  @override
  void initState() {
    super.initState();
    _task = widget.task;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<double>(
      future: _totalHours(),
      builder: (_, snap) {
        final total = snap.data ?? 0;
        return FutureBuilder<bool>(
          future: _isDone(),
          builder: (context, doneSnap) {
            final achieved = (_task!.plannedHours != null && _task!.plannedHours! > 0 && (total + 1e-9) >= _task!.plannedHours!);
            final done = (doneSnap.data == true) || achieved;
            final titleStyle = done
                ? TextStyle(
                    decoration: TextDecoration.lineThrough,
                    color: Theme.of(context).disabledColor,
                  )
                : null;
            return Card(
              child: ExpansionTile(
                title: Row(
                  children: [
                    Expanded(child: Text(_task!.title, style: titleStyle)),
                    if (done)
                      Padding(
                        padding: const EdgeInsets.only(left: 8.0),
                        child: Chip(
                          label: const Text('Done'),
                          backgroundColor: Colors.green.shade100,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    IconButton(
                      tooltip: 'Edit Task',
                      onPressed: () async {
                        final updated = await showDialog<Task>(
                          context: context,
                          builder: (_) => EditTaskDialog(task: _task!),
                        );
                        if (updated != null) {
                          setState(() => _task = updated);
                        }
                      },
                      icon: const Icon(Icons.edit),
                    ),
                  ],
                ),
                subtitle: Builder(builder: (_) {
                  final planned = _task!.plannedHours;
                  if (planned == null || planned <= 0) {
                    return Text('Total: ${total.toStringAsFixed(1)} h | No plan');
                  }
                  final ratio = (planned > 0) ? (total / planned).clamp(0.0, 1.0) : 0.0;
                  final remainingHrs = (planned - total).clamp(0, double.infinity);
                  final remH = remainingHrs.floor();
                  final remM = ((remainingHrs - remH) * 60).round();
                  final remainingStr = remH == 0 && remM == 0
                      ? '0 m'
                      : '${remH > 0 ? '$remH h ' : ''}${remM > 0 ? '$remM m' : ''}'.trim();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Progress: ${total.toStringAsFixed(1)} / ${planned.toStringAsFixed(1)} h'),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('Remaining: $remainingStr'),
                    ],
                  );
                }),
                children: [
              Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ((_task!.note ?? '').isNotEmpty) ...[
                      Text(_task!.note!),
                      const SizedBox(height: 12),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          final changed = await showDialog(
                            context: context,
                            builder: (_) => LogProgressDialog(
                              initialGoalId: _task!.goalId,
                              initialTaskId: _task!.id,
                            ),
                          );
                          if (changed == true) setState(() {});
                        },
                        icon: const Icon(Icons.add_task),
                        label: const Text('Log Progress'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () async {
                            try {
                              await AppDb.instance.insert(
                                'progress_logs',
                                ProgressLog(taskId: _task!.id!, date: DateTime.now(), hours: 0.25).toMap(),
                              );
                              await AppDb.instance.recalcWorkingHoursFor(DateTime.now());
                              setState(() {});
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
                              }
                            }
                          },
                          child: const Text('+15 min'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () async {
                            try {
                              await AppDb.instance.insert(
                                'progress_logs',
                                ProgressLog(taskId: _task!.id!, date: DateTime.now(), hours: 0.5).toMap(),
                              );
                              await AppDb.instance.recalcWorkingHoursFor(DateTime.now());
                              setState(() {});
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
                              }
                            }
                          },
                          child: const Text('+30 min'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () async {
                            try {
                              await AppDb.instance.insert(
                                'progress_logs',
                                ProgressLog(taskId: _task!.id!, date: DateTime.now(), hours: 0.75).toMap(),
                              );
                              await AppDb.instance.recalcWorkingHoursFor(DateTime.now());
                              setState(() {});
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
                              }
                            }
                          },
                          child: const Text('+45 min'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          final dt = await showDateTimePicker(context);
                          if (dt == null) return;
                          final enabled = await NotificationService.instance.ensureNotificationsEnabled();
                          if (!enabled && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Enable notifications to receive alarms')),
                            );
                          }
                          try {
                            final id = await NotificationService.instance
                                .scheduleNotification(
                              title: _task!.title,
                              body: 'Task: ' + _task!.title,
                              when: dt,
                            );
                            await AppDb.instance.insert(
                              'todos',
                              TodoItem(
                                taskId: _task!.id!,
                                title: _task!.title,
                                dueAt: dt,
                                notificationId: id,
                              ).toMap(),
                            );
                            // Recompute planned hours for that day
                            await AppDb.instance.recalcWorkingHoursFor(dt);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Reminder scheduled'),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
                            }
                          }
                        },
                        icon: const Icon(Icons.alarm_add),
                        label: const Text('Set Reminder'),
                      ),
                    ),
                    // Inline history removed; see full history in TaskProgressScreen
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TaskProgressScreen(taskId: _task!.id!, taskTitle: _task!.title),
                            ),
                          );
                        },
                        icon: const Icon(Icons.list_alt),
                        label: const Text('View Progress'),
                      ),
                    ),
                  ],
                ),
              )
                ],
              ),
            );
          },
        );
      },
    );
  }
}
