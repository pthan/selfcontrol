import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../model/todoitem.dart';
import '../provider/taskprovider.dart';
import '../model/progresslog.dart';

class TodayTodosCard extends ConsumerWidget {
  const TodayTodosCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todos = ref.watch(todosTodayProvider);
    return todos.when(
      data: (items) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      "Today's To-Dos",
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => ref.invalidate(todosTodayProvider),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (items.isEmpty) const Text('No items today.'),
              ...items.asMap().entries.map((entry) {
                final i = entry.key;
                final t = entry.value;
                final style = t.done
                    ? TextStyle(
                        decoration: TextDecoration.lineThrough,
                        color: Theme.of(context).disabledColor,
                      )
                    : null;
                Widget titleWidget = t.taskId == null
                    ? Text(t.title, style: style)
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
                          final text = (display.isEmpty ? t.title : display);
                          return Text(text, style: style);
                        },
                      );
                Widget subtitleWidget = t.taskId == null
                    ? (() {
                        final start = DateFormat.Hm().format(t.dueAt);
                        final end = (t.plannedMinutes != null && t.plannedMinutes! > 0)
                            ? DateFormat.Hm().format(
                                t.dueAt.add(Duration(minutes: t.plannedMinutes!)),
                              )
                            : null;
                        final time = end == null ? start : '$start - $end';
                        return Text(time);
                      })()
                    : FutureBuilder<List<Map<String, dynamic>>>(
                        future: AppDb.instance
                            .query('tasks', where: 'id = ?', whereArgs: [t.taskId]),
                        builder: (_, s) {
                          final start = DateFormat.Hm().format(t.dueAt);
                          final end = (t.plannedMinutes != null && t.plannedMinutes! > 0)
                              ? DateFormat.Hm().format(
                                  t.dueAt.add(Duration(minutes: t.plannedMinutes!)),
                                )
                              : null;
                          final time = end == null ? start : '$start - $end';
                          final taskTitle = (s.data != null && s.data!.isNotEmpty)
                              ? (s.data!.first['title'] as String)
                              : null;
                          return Text(taskTitle == null ? time : '$time | Task: $taskTitle');
                        },
                      );

                if (t.done) {
                  return ListTile(
                    leading: const Icon(Icons.check_circle, color: Colors.green),
                    title: Row(
                      children: [
                        Text('${i + 1}. ', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Expanded(child: titleWidget),
                      ],
                    ),
                    subtitle: subtitleWidget,
                  );
                }

                return CheckboxListTile(
                  value: t.done,
                  title: Row(
                    children: [
                      Text('${i + 1}. ', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Expanded(child: titleWidget),
                    ],
                  ),
                  subtitle: subtitleWidget,
                  onChanged: (v) async {
                    try {
                      // Optimistic immediate update: mark done/undone first, then log hours if needed.
                      final setDone = (v ?? false);
                      final updated = t.copyWith(done: setDone);
                      await AppDb.instance.update('todos', updated.toMap(), t.id!);
                      await AppDb.instance.recalcWorkingHoursFor(t.dueAt);
                      ref.invalidate(todosTodayProvider); // triggers instant strike-through

                    // If marking done and linked to a task (not a daily), prompt for quick logging.
                    if (setDone && t.taskId != null && !(t.isDaily)) {
                      final controller = TextEditingController();
                      final hours = await showDialog<double>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('Log Time'),
                          content: SingleChildScrollView(
                            child: SizedBox(
                              width: 360,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextField(
                                    controller: controller,
                                    autofocus: true,
                                    decoration: const InputDecoration(labelText: 'Hours (e.g., 1.5)'),
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton(
                                        onPressed: () => Navigator.pop(context, 0.25),
                                        child: const Text('+15 min'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () => Navigator.pop(context, 0.5),
                                        child: const Text('+30 min'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () => Navigator.pop(context, 0.75),
                                        child: const Text('+45 min'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Skip')),
                            FilledButton(
                              onPressed: () {
                                final h = double.tryParse(controller.text.trim());
                                Navigator.pop(context, h);
                              },
                              child: const Text('Save'),
                            ),
                          ],
                        ),
                      );
                      if ((hours ?? 0) > 0) {
                        await AppDb.instance.insert(
                          'progress_logs',
                          ProgressLog(
                            taskId: t.taskId!,
                            date: DateTime.now(),
                            hours: hours!,
                            remark: t.title.isEmpty ? null : t.title,
                          ).toMap(),
                        );
                        await AppDb.instance.recalcWorkingHoursFor(DateTime.now());
                        // Check policy thresholds and congratulate
                        final policy = await AppDb.instance.getPolicy();
                        final now = DateTime.now();
                        final start = DateTime(now.year, now.month, now.day);
                        final end = start.add(const Duration(days: 1));
                        final todayHours = await AppDb.instance.hoursBetween(start, end);
                        final dailyGoal = (policy['daily_hours'] as num?)?.toDouble() ?? 0.0;
                        if (dailyGoal > 0 && todayHours >= dailyGoal) {
                          final acc = await AppDb.instance.getAccount();
                          final name = (acc != null ? acc['name'] as String : '');
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Congratulations ${name.isEmpty ? '' : '$name! '}You met today\'s operation hours.')),
                            );
                          }
                        }
                        // Weekly check
                        final weekday = start.weekday; // 1=Mon
                        final weekStart = start.subtract(Duration(days: weekday - 1));
                        final weekEnd = weekStart.add(const Duration(days: 7));
                        final weekHours = await AppDb.instance.hoursBetween(weekStart, weekEnd);
                        final weeklyGoal = (policy['weekly_hours'] as num?)?.toDouble() ?? 0.0;
                        if (weeklyGoal > 0 && weekHours >= weeklyGoal) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Great job! Weekly goal achieved.')),
                            );
                          }
                        }
                      }
                    }
                    }
                    catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Update failed: $e')),
                        );
                      }
                    }
                  },
                );
              }),
            ],
          ),
        ),
      ),
      loading: () => const Card(
          child: SizedBox(
              height: 80, child: Center(child: CircularProgressIndicator()))),
      error: (e, _) => Card(
          child: Padding(
              padding: const EdgeInsets.all(12), child: Text('Error: $e'))),
    );
  }
}

extension on TodoItem {
  TodoItem copyWith({
    int? id,
    int? taskId,
    String? title,
    DateTime? dueAt,
    bool? done,
    int? notificationId,
    int? plannedMinutes,
  }) =>
      TodoItem(
        id: id ?? this.id,
        taskId: taskId ?? this.taskId,
        title: title ?? this.title,
        dueAt: dueAt ?? this.dueAt,
        done: done ?? this.done,
        isDaily: isDaily,
        notificationId: notificationId ?? this.notificationId,
        plannedMinutes: plannedMinutes ?? this.plannedMinutes,
      );
}
