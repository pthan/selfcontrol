import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../helper/utilities.dart';
import '../model/todoitem.dart';
import '../model/goal.dart';
import '../model/task.dart';
import '../provider/taskprovider.dart';
import '../service/notificationservice.dart';

class TodoScreen extends ConsumerStatefulWidget {
  const TodoScreen({super.key});

  @override
  ConsumerState<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends ConsumerState<TodoScreen> {
  final _title = TextEditingController();
  DateTime _dueAt = DateTime.now().add(const Duration(hours: 1));
  List<Goal> _goals = [];
  List<Task> _tasks = [];
  int? _goalId;
  int? _taskId;
  bool _isDaily = false; // false: Goal/Task, true: Daily activity
  bool _alarmRequired = false; // user decides whether to set an alarm

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initGoals();
  }

  Future<void> _initGoals() async {
    // Only include goals that have at least one task
    final db = await AppDb.instance.db;
    final rows = await db.rawQuery(
        'SELECT g.* FROM goals g WHERE EXISTS (SELECT 1 FROM tasks t WHERE t.goal_id = g.id) ORDER BY g.end_date ASC');
    final goals = rows.map(Goal.fromMap).toList();
    int? gId = goals.isNotEmpty ? goals.first.id : null;
    List<Task> tasks = [];
    if (gId != null) {
      final ts = await AppDb.instance.query('tasks', where: 'goal_id = ?', whereArgs: [gId], orderBy: 'id DESC');
      tasks = ts.map(Task.fromMap).toList();
    }
    setState(() {
      _goals = goals;
      _tasks = tasks;
      _goalId = gId;
      _taskId = tasks.isNotEmpty ? tasks.first.id : null;
    });
  }

  Future<void> _onGoalChanged(int? id) async {
    setState(() {
      _goalId = id;
      _tasks = [];
      _taskId = null;
    });
    if (id != null) {
      final ts = await AppDb.instance.query('tasks', where: 'goal_id = ?', whereArgs: [id], orderBy: 'id DESC');
      final tList = ts.map(Task.fromMap).toList();
      setState(() {
        _tasks = tList;
        _taskId = tList.isNotEmpty ? tList.first.id : null;
      });
    }
  }

  Future<List<TodoItem>> _loadTodos() async {
    final rows = await AppDb.instance.query('todos', orderBy: 'due_at DESC');
    return rows.map(TodoItem.fromMap).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('To-Dos')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              children: [
                // Type selector
                Row(
                  children: [
                    Expanded(
                      child: RadioListTile<bool>(
                        title: const Text('Goal/Task'),
                        value: false,
                        groupValue: _isDaily,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (v) => setState(() => _isDaily = v ?? false),
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<bool>(
                        title: const Text('Daily Activity'),
                        value: true,
                        groupValue: _isDaily,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (v) => setState(() => _isDaily = v ?? false),
                      ),
                    ),
                  ],
                ),
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Due: ${DateFormat.yMMMd().add_Hm().format(_dueAt)}',
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final dt = await showDateTimePicker(
                          context,
                          initial: _dueAt,
                        );
                        if (dt != null) setState(() => _dueAt = dt);
                      },
                      child: const Text('Pick'),
                    ),
                  ],
                ),
                // Ask whether alarm is required
                CheckboxListTile(
                  value: _alarmRequired,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (v) => setState(() => _alarmRequired = v ?? false),
                  title: const Text('Set alarm'),
                ),
                const SizedBox(height: 8),
                if (!_isDaily)
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _goalId,
                          decoration: const InputDecoration(labelText: 'Goal'),
                          items: _goals
                              .map((g) => DropdownMenuItem<int>(value: g.id, child: Text(g.title)))
                              .toList(),
                          onChanged: (v) => _onGoalChanged(v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _taskId,
                          decoration: const InputDecoration(labelText: 'Task'),
                          items: _tasks
                              .map((t) => DropdownMenuItem<int>(value: t.id, child: Text(t.title)))
                              .toList(),
                          onChanged: (v) => setState(() => _taskId = v),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () async {
                    // Only request/validate notifications if alarm is required
                    if (_alarmRequired) {
                      final enabled = await NotificationService.instance.ensureNotificationsEnabled();
                      if (!enabled && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Enable notifications to receive alarms')),
                        );
                      }
                    }
                    // Validate inputs; avoid silent no-ops
                    if (_isDaily && _title.text.trim().isEmpty) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter a title for Daily Activity')),
                        );
                      }
                      return;
                    }
                    if (!_isDaily && _title.text.trim().isEmpty && _taskId == null) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Enter a title or select a task')),
                        );
                      }
                      return;
                    }
                    // Prevent scheduling in the past only when alarm is required
                    if (_alarmRequired) {
                      final now = DateTime.now().add(const Duration(seconds: 1));
                      if (_dueAt.isBefore(now)) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Pick a future time for the alarm')),
                          );
                        }
                        return;
                      }
                    }
                    // Prevent creating another to-do at the exact same time
                    final existing = await (await AppDb.instance.db).query(
                      'todos',
                      where: 'due_at = ?',
                      whereArgs: [_dueAt.toIso8601String()],
                      limit: 1,
                    );
                    if (existing.isNotEmpty) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('A to-do already exists at this time')),
                        );
                      }
                      return;
                    }

                    final taskTitle = (!_isDaily && _taskId != null)
                        ? (_tasks.firstWhere((t) => t.id == _taskId!).title)
                        : null;
                    final goalTitle = (!_isDaily && _goalId != null)
                        ? (_goals.firstWhere((g) => g.id == _goalId!).title)
                        : null;
                    final customNote = _title.text.trim();
                    // Compose a more descriptive title/body.
                    // Title shows the to-do title (custom note if provided, else task title, else generic),
                    // Body shows Goal and Task context when available.
                    final bodyParts = <String>[];
                    if (goalTitle != null) bodyParts.add('Goal: ' + goalTitle);
                    if (taskTitle != null) bodyParts.add('Task: ' + taskTitle);
                    final notifTitle = customNote.isNotEmpty
                        ? customNote
                        : (taskTitle ?? 'To-Do Alarm');
                    // Use an actual bullet character
                    final bodyText = bodyParts.isEmpty ? 'To-Do Reminder' : bodyParts.join(' • ');
                    int? id;
                    if (_alarmRequired) {
                      try {
                        id = await NotificationService.instance.scheduleNotification(
                        title: notifTitle,
                        body: bodyText,
                        when: _dueAt,
                      );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to schedule alarm: $e')),
                          );
                        }
                        return;
                      }
                    }
                    final scheduled = id != null;
                    await AppDb.instance.insert(
                      'todos',
                      TodoItem(
                        taskId: _isDaily ? null : _taskId,
                        title: _title.text.trim().isEmpty && (!_isDaily && _taskId != null) ? bodyText : _title.text.trim(),
                        dueAt: _dueAt,
                        isDaily: _isDaily,
                        notificationId: id,
                      ).toMap(),
                    );
                    setState(() {
                      _title.clear();
                      _dueAt = DateTime.now().add(const Duration(hours: 1));
                      _isDaily = false;
                      _alarmRequired = false;
                      // keep selected goal/task
                    });
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(scheduled ? 'To-do added and alarm scheduled' : 'To-do added')),
                      );
                    }
                    ref.invalidate(todosTodayProvider);
                  },
                  icon: const Icon(Icons.add_alert),
                  label: const Text('Add Daily Task'),
                ),
              ],
            ),
          ),
          const Divider(height: 0),
          Expanded(
            child: FutureBuilder<List<TodoItem>>(
              future: _loadTodos(),
              builder: (_, s) {
                if (s.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = s.data ?? [];
                return ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 0),
                  itemBuilder: (_, i) {
                    final t = items[i];
                    return ListTile(
                      leading: Icon(
                        t.done
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                      ),
                      title: t.taskId == null
                          ? Text(t.title)
                          : FutureBuilder<List<Map<String, dynamic>>>(
                              future: AppDb.instance
                                  .query('tasks', where: 'id = ?', whereArgs: [t.taskId]),
                              builder: (_, s) {
                                final taskTitle = (s.data != null && s.data!.isNotEmpty)
                                    ? (s.data!.first['title'] as String)
                                    : '';
                                final display = t.title.isNotEmpty
                                    ? '$taskTitle — ${t.title}'
                                    : taskTitle;
                                return Text(display.isEmpty ? t.title : display);
                              },
                            ),
                      subtitle: t.taskId == null
                          ? Text(DateFormat.yMMMd().add_Hm().format(t.dueAt))
                          : FutureBuilder<List<Map<String, dynamic>>>(
                              future: AppDb.instance
                                  .query('tasks', where: 'id = ?', whereArgs: [t.taskId]),
                              builder: (_, s) {
                                final time = DateFormat.yMMMd().add_Hm().format(t.dueAt);
                                final taskTitle = (s.data != null && s.data!.isNotEmpty)
                                    ? (s.data!.first['title'] as String)
                                    : null;
                                return Text(taskTitle == null ? time : '$time • Task: $taskTitle');
                              },
                            ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit',
                            icon: const Icon(Icons.edit),
                            onPressed: () => _openEditDialog(t),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: () async {
                              if (t.notificationId != null) {
                                await NotificationService.instance
                                    .cancel(t.notificationId!);
                              }
                              await AppDb.instance.delete('todos', t.id!);
                              setState(() {});
                              ref.invalidate(todosTodayProvider);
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
                        );
                        await AppDb.instance.update(
                          'todos',
                          updated.toMap(),
                          t.id!,
                        );
                        setState(() {});
                        ref.invalidate(todosTodayProvider);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

extension on _TodoScreenState {
  Future<void> _openEditDialog(TodoItem t) async {
    final titleCtrl = TextEditingController(text: t.title);
    DateTime dueAt = t.dueAt;
    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: const Text('Edit To-Do'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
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
                        child: Text('Due: ${DateFormat.yMMMd().add_Hm().format(dueAt)}'),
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
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                // Cancel existing alarm if present, then reschedule with new time
                if (t.notificationId != null) {
                  await NotificationService.instance.cancel(t.notificationId!);
                }
                final bodyText = titleCtrl.text.trim().isEmpty ? 'To-Do Reminder' : titleCtrl.text.trim();
                final newId = await NotificationService.instance.scheduleNotification(
                  title: 'To-Do Alarm',
                  body: bodyText,
                  when: dueAt,
                );
                final updated = TodoItem(
                  id: t.id,
                  taskId: t.taskId,
                  title: titleCtrl.text.trim().isEmpty ? t.title : titleCtrl.text.trim(),
                  dueAt: dueAt,
                  done: t.done,
                  notificationId: newId,
                );
                await AppDb.instance.update('todos', updated.toMap(), t.id!);
                if (mounted) {
                  Navigator.pop(ctx);
                  setState(() {});
                  ref.invalidate(todosTodayProvider);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
