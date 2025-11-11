import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../helper/utilities.dart';
import '../model/todoitem.dart';
import '../service/notificationservice.dart';
import '../model/goal.dart';
import '../model/task.dart';

class TodosListScreen extends StatefulWidget {
  const TodosListScreen({super.key});

  @override
  State<TodosListScreen> createState() => _TodosListScreenState();
}

class _TodosListScreenState extends State<TodosListScreen> {
  Future<List<TodoItem>> _loadTodos() async {
    final rows = await AppDb.instance.query('todos', orderBy: 'due_at DESC');
    return rows.map(TodoItem.fromMap).toList();
  }

  Future<void> _openEditDialog(TodoItem t) async {
    final titleCtrl = TextEditingController(text: t.title);
    DateTime dueAt = t.dueAt;
    DateTime? endAt;
    int? plannedMinutes = t.plannedMinutes;
    if (plannedMinutes != null && plannedMinutes > 0) {
      endAt = dueAt.add(Duration(minutes: plannedMinutes));
    }
    // Goal/Task editing
    List<Goal> goals = [];
    List<Task> tasks = [];
    int? goalId;
    int? taskId = t.taskId;
    bool isDaily = t.isDaily;
    bool alarmEnabled = t.notificationId != null;

    Future<void> loadGoalsAndTasks() async {
      final db = await AppDb.instance.db;
      final gRows = await db.rawQuery(
          'SELECT g.* FROM goals g WHERE EXISTS (SELECT 1 FROM tasks t WHERE t.goal_id = g.id) ORDER BY g.end_date ASC');
      goals = gRows.map(Goal.fromMap).toList();
      if (taskId != null) {
        // Find the task and its goal
        final tRows = await db.query('tasks', where: 'id = ?', whereArgs: [taskId], limit: 1);
        if (tRows.isNotEmpty) {
          final task = Task.fromMap(tRows.first);
          goalId = task.goalId;
          final ts = await db.query('tasks', where: 'goal_id = ?', whereArgs: [goalId], orderBy: 'id DESC');
          tasks = ts.map(Task.fromMap).toList();
        }
      }
      // Defaults when no task preset
      goalId ??= goals.isNotEmpty ? goals.first.id : null;
      if (goalId != null && tasks.isEmpty) {
        final ts = await db.query('tasks', where: 'goal_id = ?', whereArgs: [goalId], orderBy: 'id DESC');
        tasks = ts.map(Task.fromMap).toList();
      }
      taskId ??= tasks.isNotEmpty ? tasks.first.id : null;
    }

    await loadGoalsAndTasks();

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: const Text('Edit To-Do'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Start: ${DateFormat.yMMMd().add_Hm().format(dueAt)}'),
                      ),
                      TextButton(
                        onPressed: () async {
                          final dt = await showDateTimePicker(context, initial: dueAt);
                          if (dt != null) setStateDialog(() => dueAt = dt);
                        },
                        child: const Text('Pick'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in const [15, 30, 45, 60])
                          ChoiceChip(
                            label: Text(m == 60 ? '1 hr' : '$m min'),
                            selected: plannedMinutes == m,
                            onSelected: (sel) {
                              setStateDialog(() {
                                if (sel) {
                                  plannedMinutes = m;
                                  endAt = dueAt.add(Duration(minutes: m));
                                } else {
                                  plannedMinutes = null;
                                  endAt = null;
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: Text('End: ${endAt == null ? '—' : DateFormat.yMMMd().add_Hm().format(endAt!)}')),
                      TextButton(
                        onPressed: () async {
                          final initial = TimeOfDay.fromDateTime(endAt ?? dueAt.add(const Duration(hours: 1)));
                          final tod = await showTimePicker(context: context, initialTime: initial);
                          if (tod != null) {
                            final candidate = DateTime(dueAt.year, dueAt.month, dueAt.day, tod.hour, tod.minute);
                            final fixed = candidate.isBefore(dueAt) ? candidate.add(const Duration(days: 1)) : candidate;
                            setStateDialog(() {
                              endAt = fixed;
                              plannedMinutes = null;
                            });
                          }
                        },
                        child: const Text('Pick End'),
                      ),
                      if (endAt != null)
                        IconButton(
                          tooltip: 'Clear End',
                          onPressed: () => setStateDialog(() => endAt = null),
                          icon: const Icon(Icons.clear),
                        )
                    ],
                  ),
                  const Divider(height: 20),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Alarm reminder'),
                    value: alarmEnabled,
                    onChanged: (v) => setStateDialog(() => alarmEnabled = v),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Daily activity (no goal/task)'),
                    value: isDaily,
                    onChanged: (v) => setStateDialog(() {
                      isDaily = v;
                      if (v) {
                        taskId = null;
                      } else {
                        // ensure a default selection exists
                        taskId ??= tasks.isNotEmpty ? tasks.first.id : null;
                      }
                    }),
                  ),
                  if (!isDaily) ...[
                    Row(
                      children: [
                        const Text('Goal: '),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButton<int?>(
                            isExpanded: true,
                            value: goalId,
                            items: [
                              for (final g in goals)
                                DropdownMenuItem(
                                  value: g.id,
                                  child: Text(g.title),
                                )
                            ],
                            onChanged: (v) async {
                              if (v == null) return;
                              final db = await AppDb.instance.db;
                              final ts = await db.query('tasks', where: 'goal_id = ?', whereArgs: [v], orderBy: 'id DESC');
                              setStateDialog(() {
                                goalId = v;
                                tasks = ts.map(Task.fromMap).toList();
                                taskId = tasks.isNotEmpty ? tasks.first.id : null;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text('Task: '),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButton<int?>(
                            isExpanded: true,
                            value: taskId,
                            items: [
                              for (final tk in tasks)
                                DropdownMenuItem(
                                  value: tk.id,
                                  child: Text(tk.title),
                                )
                            ],
                            onChanged: (v) => setStateDialog(() => taskId = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  // Cancel existing alarm if present
                  if (t.notificationId != null) {
                    await NotificationService.instance.cancel(t.notificationId!);
                  }
                  int? newId;
                  if (alarmEnabled) {
                    final bodyText = titleCtrl.text.trim().isEmpty ? 'To-Do Reminder' : titleCtrl.text.trim();
                    newId = await NotificationService.instance.scheduleNotification(
                      title: 'To-Do Alarm',
                      body: bodyText,
                      when: dueAt,
                    );
                  }
                  // Compute planned minutes from endAt or chips
                  int? pm;
                  if (endAt != null) {
                    final diff = endAt!.difference(dueAt).inMinutes;
                    pm = diff > 0 ? diff : 0;
                  } else {
                    pm = (plannedMinutes != null && plannedMinutes! > 0) ? plannedMinutes : null;
                  }
                  final updated = TodoItem(
                    id: t.id,
                    taskId: isDaily ? null : taskId,
                    title: titleCtrl.text.trim().isEmpty ? t.title : titleCtrl.text.trim(),
                    dueAt: dueAt,
                    done: t.done,
                    isDaily: isDaily,
                    notificationId: newId,
                    plannedMinutes: pm,
                    taskType: t.taskType,
                  );
                  await AppDb.instance.update('todos', updated.toMap(), t.id!);
                  // Recalculate hours for old and new day
                  await AppDb.instance.recalcWorkingHoursFor(t.dueAt);
                  await AppDb.instance.recalcWorkingHoursFor(dueAt);
                  if (mounted) {
                    Navigator.pop(ctx);
                    setState(() {});
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Save failed: $e')),
                    );
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('All To-Dos'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<TodoItem>>(
        future: _loadTodos(),
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = s.data ?? const <TodoItem>[];
          if (items.isEmpty) {
            return const Center(child: Text('No to-dos yet.'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 0),
            itemBuilder: (_, i) {
              final t = items[i];
              final isLoop = t.taskType == 'loop';
              return ListTile(
                leading: Icon(t.done ? Icons.check_circle : Icons.radio_button_unchecked),
                title: Text(t.title.isEmpty ? '(untitled)' : t.title,
                    style: t.done
                        ? TextStyle(
                            decoration: TextDecoration.lineThrough,
                            color: Theme.of(context).disabledColor,
                          )
                        : null),
                subtitle: Text(() {
                  final start = DateFormat.yMMMd().add_Hm().format(t.dueAt);
                  if (t.plannedMinutes != null && t.plannedMinutes! > 0) {
                    final end = t.dueAt.add(Duration(minutes: t.plannedMinutes!));
                    return '$start  →  ${DateFormat.yMMMd().add_Hm().format(end)}';
                  }
                  return start;
                }()),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit),
                      onPressed: isLoop ? null : () => _openEditDialog(t),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete),
                      onPressed: isLoop ? null : () async {
                        if (t.notificationId != null) {
                          await NotificationService.instance.cancel(t.notificationId!);
                        }
                        await AppDb.instance.delete('todos', t.id!);
                        await AppDb.instance.recalcWorkingHoursFor(t.dueAt);
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
                onTap: () async {
                  final updated = TodoItem(
                    id: t.id,
                    taskId: t.taskId,
                    title: t.title,
                    dueAt: t.dueAt,
                    done: !t.done,
                    isDaily: t.isDaily,
                    notificationId: t.notificationId,
                    plannedMinutes: t.plannedMinutes,
                    taskType: t.taskType,
                  );
                  await AppDb.instance.update('todos', updated.toMap(), t.id!);
                  await AppDb.instance.recalcWorkingHoursFor(t.dueAt);
                  if (mounted) setState(() {});
                },
              );
            },
          );
        },
      ),
    );
  }
}
