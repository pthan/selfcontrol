import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  int? _plannedMinutes; // preset selection: 15,30,45,60
  DateTime? _endAt; // optional; if set, plannedMinutes = endAt - dueAt
  List<Goal> _goals = [];
  List<Task> _tasks = [];
  int? _goalId;
  int? _taskId;
  bool _isDaily = false; // false: Goal/Task, true: Daily activity
  bool _alarmRequired = false; // user decides whether to set an alarm
  bool _dailyEveryday = false; // for Daily Activity: save as EveryDay loop task
  bool _goalEveryday = false; // for Goal/Task: save as Everyday goal Task

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initGoals();
    _initDefaultDueAt();
    // Generate today's to-dos from loop tasks
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await AppDb.instance.ensureLoopTodosForToday();
        if (mounted) {
          // Refresh today's list and recompute next default
          ref.invalidate(todosTodayProvider);
          await _initDefaultDueAt();
        }
      } catch (_) {}
    });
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

  // Initialize default start time:
  // - If there are no to-dos today: next 15-minute mark from now (e.g., 09:45 -> 10:00)
  // - If there are to-dos today: 10 minutes after last end time (end = due + plannedMinutes when available)
  Future<void> _initDefaultDueAt() async {
    final now = DateTime.now();
    DateTime? candidate;
    try {
      final todays = await ref.read(todosTodayProvider.future);
      if (todays.isNotEmpty) {
        final last = todays.last;
        final end = last.plannedMinutes != null && last.plannedMinutes! > 0
            ? last.dueAt.add(Duration(minutes: last.plannedMinutes!))
            : last.dueAt;
        candidate = end.add(const Duration(minutes: 10));
      }
    } catch (_) {
      // ignore, fall back below
    }
    final base = candidate ?? now;
    final rounded = _ceilToNextQuarterHour(base);
    if (mounted) setState(() => _dueAt = rounded);
  }

  DateTime _ceilToNextQuarterHour(DateTime t) {
    final withoutSeconds = DateTime(t.year, t.month, t.day, t.hour, t.minute);
    final remainder = withoutSeconds.minute % 15;
    final add = remainder == 0 ? 15 : 15 - remainder;
    return withoutSeconds.add(Duration(minutes: add));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('To-Dos'),
        actions: [
          IconButton(
            tooltip: 'Open Full List',
            icon: const Icon(Icons.view_list),
            onPressed: () => context.push('/todosList'),
          ),
          IconButton(
            tooltip: 'EveryDay Tasks',
            icon: const Icon(Icons.repeat),
            onPressed: () => context.push('/todoTasks'),
          ),
        ],
      ),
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
                        'Start: ${DateFormat.yMMMd().add_Hm().format(_dueAt)}',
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
                      child: const Text('Pick Start'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Planned duration presets
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in const [15, 30, 45, 60])
                        ChoiceChip(
                          label: Text(m == 60 ? '1 hr' : '$m min'),
                          selected: _plannedMinutes == m,
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                _plannedMinutes = m;
                                _endAt = _dueAt.add(Duration(minutes: m));
                              } else {
                                _plannedMinutes = null;
                                _endAt = null;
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
                    Expanded(child: Text('Or End: ${_endAt == null ? '—' : DateFormat.Hm().format(_endAt!)}')),
                    TextButton(
                      onPressed: () async {
                        final initial = TimeOfDay.fromDateTime(_endAt ?? _dueAt.add(const Duration(hours: 1)));
                        final tod = await showTimePicker(
                          context: context,
                          initialTime: initial,
                          initialEntryMode: TimePickerEntryMode.dial,
                          builder: (ctx, child) {
                            final mq = MediaQuery.of(ctx);
                            return MediaQuery(
                              data: mq.copyWith(alwaysUse24HourFormat: false),
                              child: child ?? const SizedBox.shrink(),
                            );
                          },
                        );
                        if (tod != null) {
                          final candidate = DateTime(_dueAt.year, _dueAt.month, _dueAt.day, tod.hour, tod.minute);
                          // If selected time is before due, assume next day
                          final fixed = candidate.isBefore(_dueAt) ? candidate.add(const Duration(days: 1)) : candidate;
                          setState(() {
                            _endAt = fixed;
                            _plannedMinutes = null; // manual end overrides preset selection
                          });
                        }
                      },
                      child: const Text('Pick End (time)'),
                    ),
                    if (_endAt != null)
                      IconButton(
                        tooltip: 'Clear End',
                        onPressed: () => setState(() => _endAt = null),
                        icon: const Icon(Icons.clear),
                      )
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
                // Loop options depending on selection
                if (_isDaily)
                  CheckboxListTile(
                    value: _dailyEveryday,
                    onChanged: (v) => setState(() => _dailyEveryday = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('EveryDay'),
                  )
                else
                  CheckboxListTile(
                    value: _goalEveryday,
                    onChanged: (v) => setState(() => _goalEveryday = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Everyday goal Task'),
                  ),
                const SizedBox(height: 8),
                if (!_isDaily)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<int>(
                        value: _goalId,
                        decoration: const InputDecoration(labelText: 'Goal'),
                        items: _goals
                            .map((g) => DropdownMenuItem<int>(value: g.id, child: Text(g.title)))
                            .toList(),
                        onChanged: (v) => _onGoalChanged(v),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        value: _taskId,
                        decoration: const InputDecoration(labelText: 'Task'),
                        items: _tasks
                            .map((t) => DropdownMenuItem<int>(value: t.id, child: Text(t.title)))
                            .toList(),
                        onChanged: (v) => setState(() => _taskId = v),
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

                    // Prevent overlap: if new start falls within [start, end) of another today's to-do
                    try {
                      final dayStart = DateTime(_dueAt.year, _dueAt.month, _dueAt.day);
                      final dayEnd = dayStart.add(const Duration(days: 1));
                      final rows = await (await AppDb.instance.db).rawQuery(
                        'SELECT * FROM todos WHERE due_at >= ? AND due_at < ? ORDER BY due_at ASC',
                        [dayStart.toIso8601String(), dayEnd.toIso8601String()],
                      );
                      for (final m in rows) {
                        final item = TodoItem.fromMap(m);
                        final s = item.dueAt;
                        final e = (item.plannedMinutes != null && item.plannedMinutes! > 0)
                            ? item.dueAt.add(Duration(minutes: item.plannedMinutes!))
                            : item.dueAt; // zero-length -> only exact match (already handled above)
                        final overlaps = _dueAt.isAfter(s) && _dueAt.isBefore(e);
                        if (overlaps) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Start time overlaps another task from ${DateFormat.Hm().format(s)} to ${DateFormat.Hm().format(e)}')),
                            );
                          }
                          return;
                        }
                      }
                    } catch (_) {}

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
                    final bodyText = bodyParts.isEmpty ? 'To-Do Reminder' : bodyParts.join(' | ');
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
                    // Compute planned minutes either from end time or manual duration
                    int? plannedMinutes;
                    if (_endAt != null) {
                      final diff = _endAt!.difference(_dueAt).inMinutes;
                      plannedMinutes = diff > 0 ? diff : 0;
                    } else {
                      plannedMinutes = (_plannedMinutes != null && _plannedMinutes! > 0) ? _plannedMinutes : null;
                    }
                  await AppDb.instance.insert(
                    'todos',
                    TodoItem(
                      taskId: _isDaily ? null : _taskId,
                      title: _title.text.trim().isEmpty && (!_isDaily && _taskId != null) ? bodyText : _title.text.trim(),
                      dueAt: _dueAt,
                      isDaily: _isDaily,
                      notificationId: id,
                      plannedMinutes: plannedMinutes,
                      taskType: 'normal',
                    ).toMap(),
                  );
                    // Create/Update loop_task when requested
                    try {
                      final totalHr = (plannedMinutes != null && plannedMinutes > 0) ? (plannedMinutes / 60.0) : null;
                      final endTime = (plannedMinutes != null && plannedMinutes > 0) ? _dueAt.add(Duration(minutes: plannedMinutes)) : _endAt;
                      if (_isDaily && _dailyEveryday) {
                        await AppDb.instance.insert('loop_task', {
                          'task_id': null,
                          'title': _title.text.trim().isEmpty ? (taskTitle ?? 'Daily Task') : _title.text.trim(),
                          'total_working_hr': totalHr,
                          'goal': null,
                          'task': null,
                          'start_time': _dueAt.toIso8601String(),
                          'end_time': endTime?.toIso8601String(),
                          'expire_at': null,
                          'is_forever': 1,
                          'status': 'running',
                          'start_at': DateTime(_dueAt.year, _dueAt.month, _dueAt.day).toIso8601String(),
                        });
                      }
                      if (!_isDaily && _goalEveryday && _goalId != null) {
                        final goal = _goals.firstWhere((g) => g.id == _goalId!);
                        final taskTitleSel = (_taskId != null) ? (_tasks.firstWhere((t) => t.id == _taskId!).title) : null;
                        await AppDb.instance.insert('loop_task', {
                          'task_id': _taskId,
                          'title': _title.text.trim().isEmpty ? (taskTitleSel ?? bodyText) : _title.text.trim(),
                          'total_working_hr': totalHr,
                          'goal': goal.title,
                          'task': taskTitleSel,
                          'start_time': _dueAt.toIso8601String(),
                          'end_time': endTime?.toIso8601String(),
                          'expire_at': goal.endDate.toIso8601String(),
                          'is_forever': 0,
                          'status': 'running',
                          'start_at': DateTime(_dueAt.year, _dueAt.month, _dueAt.day).toIso8601String(),
                        });
                      }
                    } catch (_) {/* ignore loop_task errors to not block todo creation */}
                    // Update aggregated working hours for this day
                    await AppDb.instance.recalcWorkingHoursFor(_dueAt);
                    // Trigger immediate refresh of today's list for UI and next default
                    ref.invalidate(todosTodayProvider);
                    // After insertion, reset fields and set next start to last end + 10 min
                    try {
                      final todays = await ref.read(todosTodayProvider.future);
                      DateTime nextStart = DateTime.now().add(const Duration(hours: 1));
                      if (todays.isNotEmpty) {
                        final last = todays.last;
                        final end = last.plannedMinutes != null && last.plannedMinutes! > 0
                            ? last.dueAt.add(Duration(minutes: last.plannedMinutes!))
                            : last.dueAt;
                        nextStart = end.add(const Duration(minutes: 10));
                      }
                      setState(() {
                        _title.clear();
                        _dueAt = nextStart;
                        _plannedMinutes = null;
                        _endAt = null;
                        _isDaily = false;
                        _alarmRequired = false;
                        _dailyEveryday = false;
                        _goalEveryday = false;
                      });
                    } catch (_) {
                      setState(() {
                        _title.clear();
                        _dueAt = DateTime.now().add(const Duration(hours: 1));
                        _plannedMinutes = null;
                        _endAt = null;
                        _isDaily = false;
                        _alarmRequired = false;
                        _dailyEveryday = false;
                        _goalEveryday = false;
                      });
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(scheduled ? 'To-do added and alarm scheduled' : 'To-do added')),
                      );
                    }
                    // provider already invalidated above
                  },
                  icon: const Icon(Icons.add_alert),
                  label: const Text('Add Daily Task'),
                ),
              ],
            ),
          ),
          // Show last task for today under the form (if exists)
          Consumer(
            builder: (context, ref, _) {
              final todosAsync = ref.watch(todosTodayProvider);
              return todosAsync.when(
                data: (list) {
                  if (list.isEmpty) return const SizedBox.shrink();
                  final last = list.last;
                  final start = last.dueAt;
                  final end = (last.plannedMinutes != null && last.plannedMinutes! > 0)
                      ? last.dueAt.add(Duration(minutes: last.plannedMinutes!))
                      : null;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(last.title.isNotEmpty ? last.title : 'Last Task Today'),
                        subtitle: Text(
                          'Start: ${DateFormat.yMMMd().add_Hm().format(start)}\n'
                          + (end != null ? 'End:   ${DateFormat.yMMMd().add_Hm().format(end)}' : 'End:   —'),
                        ),
                      ),
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              );
            },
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
    DateTime? endAt; // local end time editor
    int? plannedMinutes = t.plannedMinutes;
    if (plannedMinutes != null && plannedMinutes > 0) {
      endAt = dueAt.add(Duration(minutes: plannedMinutes));
    }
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
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in const [15, 30, 45, 60])
                          StatefulBuilder(
                            builder: (ctx2, setState2) => ChoiceChip(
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
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: Text('Or End: ${endAt == null ? '—' : DateFormat.Hm().format(endAt!)}')),
                      TextButton(
                        onPressed: () async {
                          final initial = TimeOfDay.fromDateTime(endAt ?? dueAt.add(const Duration(hours: 1)));
                          final tod = await showTimePicker(
                            context: context,
                            initialTime: initial,
                            initialEntryMode: TimePickerEntryMode.dial,
                            builder: (ctx, child) {
                              final mq = MediaQuery.of(ctx);
                              return MediaQuery(
                                data: mq.copyWith(alwaysUse24HourFormat: false),
                                child: child ?? const SizedBox.shrink(),
                              );
                            },
                          );
                          if (tod != null) {
                            final candidate = DateTime(dueAt.year, dueAt.month, dueAt.day, tod.hour, tod.minute);
                            final fixed = candidate.isBefore(dueAt) ? candidate.add(const Duration(days: 1)) : candidate;
                            setStateDialog(() {
                              endAt = fixed;
                              plannedMinutes = null;
                            });
                          }
                        },
                        child: const Text('Pick End (time)'),
                      ),
                      if (endAt != null)
                        IconButton(
                          tooltip: 'Clear End',
                          onPressed: () => setStateDialog(() => endAt = null),
                          icon: const Icon(Icons.clear),
                        )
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
                // Compute planned minutes
                int? pm;
                if (endAt != null) {
                  final diff = endAt!.difference(dueAt).inMinutes;
                  pm = diff > 0 ? diff : 0;
                } else {
                  pm = (plannedMinutes != null && plannedMinutes! > 0) ? plannedMinutes : null;
                }
                final updated = TodoItem(
                  id: t.id,
                  taskId: t.taskId,
                  title: titleCtrl.text.trim().isEmpty ? t.title : titleCtrl.text.trim(),
                  dueAt: dueAt,
                  done: t.done,
                  notificationId: newId,
                  plannedMinutes: pm,
                  taskType: t.taskType,
                );
                await AppDb.instance.update('todos', updated.toMap(), t.id!);
                // Recalculate for old and new dates in case date changed
                await AppDb.instance.recalcWorkingHoursFor(t.dueAt);
                await AppDb.instance.recalcWorkingHoursFor(dueAt);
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
