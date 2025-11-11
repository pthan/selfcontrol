import 'package:flutter/material.dart';
import '../helper/appdb.dart';
import '../model/goal.dart';
import '../model/task.dart';
import '../model/progresslog.dart';

class LogProgressDialog extends StatefulWidget {
  final int? initialGoalId;
  final int? initialTaskId;
  const LogProgressDialog({super.key, this.initialGoalId, this.initialTaskId});

  @override
  State<LogProgressDialog> createState() => _LogProgressDialogState();
}

class _LogProgressDialogState extends State<LogProgressDialog> {
  List<Goal> _goals = [];
  List<Task> _tasks = [];
  int? _goalId;
  int? _taskId;
  double _hours = 0;
  final _hoursController = TextEditingController();
  final _remarkController = TextEditingController();
  bool _markDone = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final goalsRows = await AppDb.instance.query('goals', orderBy: 'end_date ASC');
    final goals = goalsRows.map(Goal.fromMap).toList();
    int? goalId = widget.initialGoalId ?? (goals.isNotEmpty ? goals.first.id : null);
    List<Task> tasks = [];
    if (goalId != null) {
      final taskRows = await AppDb.instance.query('tasks', where: 'goal_id = ?', whereArgs: [goalId], orderBy: 'id DESC');
      tasks = taskRows.map(Task.fromMap).toList();
    }
    setState(() {
      _goals = goals;
      _tasks = tasks;
      _goalId = goalId;
      _taskId = widget.initialTaskId ?? (tasks.isNotEmpty ? tasks.first.id : null);
      _loading = false;
    });
  }

  Future<void> _onGoalChanged(int? id) async {
    setState(() {
      _goalId = id;
      _tasks = [];
      _taskId = null;
      _loading = true;
    });
    if (id != null) {
      final taskRows = await AppDb.instance.query('tasks', where: 'goal_id = ?', whereArgs: [id], orderBy: 'id DESC');
      final tasks = taskRows.map(Task.fromMap).toList();
      setState(() {
        _tasks = tasks;
        _taskId = tasks.isNotEmpty ? tasks.first.id : null;
        _loading = false;
      });
    } else {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Log Progress'),
      content: _loading
          ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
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
                    const SizedBox(height: 12),
                    TextField(
                      controller: _hoursController,
                      decoration: const InputDecoration(labelText: 'Add hours (e.g., 1.5)'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (v) => _hours = double.tryParse(v) ?? 0,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _addMinutes(15),
                          child: const Text('+15 min'),
                        ),
                        OutlinedButton(
                          onPressed: _addMinutes(30),
                          child: const Text('+30 min'),
                        ),
                        OutlinedButton(
                          onPressed: _addMinutes(45),
                          child: const Text('+45 min'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _remarkController,
                      decoration: const InputDecoration(labelText: 'Remark (optional)'),
                      textInputAction: TextInputAction.done,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mark as done'),
                      value: _markDone,
                      onChanged: (v) => setState(() => _markDone = v ?? false),
                    ),
                  ],
                ),
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () async {
            try {
              if (_taskId == null) return;
              if (_hours > 0) {
                await AppDb.instance.insert(
                  'progress_logs',
                  ProgressLog(
                    taskId: _taskId!,
                    date: DateTime.now(),
                    hours: _hours,
                    remark: _remarkController.text.trim().isEmpty ? null : _remarkController.text.trim(),
                  ).toMap(),
                );
                // Update aggregated working hours for today
                await AppDb.instance.recalcWorkingHoursFor(DateTime.now());
                // Check policy after logging hours
                final policy = await AppDb.instance.getPolicy();
                final now = DateTime.now();
                final start = DateTime(now.year, now.month, now.day);
                final end = start.add(const Duration(days: 1));
                final todayHours = await AppDb.instance.hoursBetween(start, end);
                final dailyGoal = (policy['daily_hours'] as num?)?.toDouble() ?? 0.0;
                if (dailyGoal > 0 && todayHours >= dailyGoal && mounted) {
                  final acc = await AppDb.instance.getAccount();
                  final name = (acc != null ? acc['name'] as String : '');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Congratulations ${name.isEmpty ? '' : '$name! '}You met today\'s operation hours.')),
                  );
                }
                // Weekly check
                final weekday = start.weekday; // 1=Mon
                final weekStart = start.subtract(Duration(days: weekday - 1));
                final weekEnd = weekStart.add(const Duration(days: 7));
                final weekHours = await AppDb.instance.hoursBetween(weekStart, weekEnd);
                final weeklyGoal = (policy['weekly_hours'] as num?)?.toDouble() ?? 0.0;
                if (weeklyGoal > 0 && weekHours >= weeklyGoal && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Great job! Weekly goal achieved.')),
                  );
                }
              }
              if (_markDone) {
                await AppDb.instance.update('tasks', {
                  'is_done': 1,
                  'completed_at': DateTime.now().toIso8601String(),
                }, _taskId!);
                // Monthly tasks completion check
                final policy = await AppDb.instance.getPolicy();
                final now = DateTime.now();
                final firstOfMonth = DateTime(now.year, now.month, 1);
                final firstOfNext = DateTime(now.year, now.month + 1, 1);
                final completed = await AppDb.instance.tasksCompletedBetween(firstOfMonth, firstOfNext);
                final monthlyTarget = (policy['monthly_tasks'] as num?)?.toInt() ?? 0;
                if (monthlyTarget > 0 && completed >= monthlyTarget && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Fantastic! Monthly task completion target achieved.')),
                  );
                }
              }
              if (context.mounted) Navigator.of(context).pop(true);
            } catch (e) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Failed to save: $e')),
              );
            }
          },
          child: const Text('Save'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  VoidCallback _addMinutes(int m) {
    return () {
      setState(() {
        _hours += m / 60.0;
        // format nicely: drop trailing .00
        String txt = _hours.toStringAsFixed(2);
        if (txt.endsWith('0')) txt = _hours.toStringAsFixed(1);
        if (txt.endsWith('.0')) txt = _hours.toStringAsFixed(0);
        _hoursController.text = txt;
      });
    };
  }
}
