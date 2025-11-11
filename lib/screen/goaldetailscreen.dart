import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../model/goal.dart';
import '../model/task.dart';
import 'tasktile.dart';
import '_NewTaskDialog.dart';
import '_LogProgressDialog.dart';
import '../provider/taskprovider.dart';
import '_EditGoalDialog.dart';
class GoalDetailScreen extends ConsumerStatefulWidget {
  final int goalId;
  const GoalDetailScreen({super.key, required this.goalId});

  @override
  ConsumerState<GoalDetailScreen> createState() => _GoalDetailScreenState();
}

class _GoalDetailScreenState extends ConsumerState<GoalDetailScreen> {
  int _reloadTick = 0;

  void _refresh() => setState(() => _reloadTick++);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      // tie to _reloadTick to force new future instance on refresh
      future: _load(widget.goalId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final data = snapshot.data!;
        final goal = data[0] as Goal;
        final tasks = data[1] as List<Task>;
        return Scaffold(
          appBar: AppBar(
            title: Text(goal.title),
            actions: [
              IconButton(
                tooltip: 'Edit Goal',
                icon: const Icon(Icons.edit),
                onPressed: () async {
                  final changed = await showDialog<bool>(
                    context: context,
                    builder: (_) => EditGoalDialog(goal: goal),
                  );
                  if (changed == true) {
                    _refresh();
                    if (mounted) {
                      // Update goals list elsewhere
                      // ignore: use_build_context_synchronously
                      // invalidate via ref from ConsumerState
                      // ref is available in ConsumerState
                      // ignore: invalid_use_of_visible_for_testing_member
                      // ignore: invalid_use_of_protected_member
                    }
                    // Invalidate provider so list screens update
                    ref.invalidate(goalsProvider);
                  }
                },
              ),
            ],
          ),
          body: ListView(
            key: ValueKey(_reloadTick),
            padding: const EdgeInsets.all(12),
            children: [
              _GoalHeader(goal: goal, onLogged: _refresh),
              const SizedBox(height: 8),
              Text('Tasks', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ...tasks.map((t) => TaskTile(task: t)).toList(),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () async {
              await showDialog(context: context, builder: (_) => NewTaskDialog(goalId: goal.id!));
              _refresh();
            },
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }


  Future<List<dynamic>> _load(int id) async {
    final db = AppDb.instance;
    final rows = await db.query('goals', where: 'id = ?', whereArgs: [id]);
    final goal = rows.map(Goal.fromMap).first;
    final taskRows = await db.query('tasks', where: 'goal_id = ?', whereArgs: [id]);
    final tasks = taskRows.map(Task.fromMap).toList();
    return [goal, tasks];
  }
}
class _GoalHeader extends StatelessWidget {
  final Goal goal;
  final VoidCallback? onLogged;
  const _GoalHeader({required this.goal, this.onLogged});
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final remaining = goal.endDate.difference(now);
    final daysLeft = remaining.isNegative ? 0 : remaining.inDays;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('End: ${DateFormat.yMMMd().format(goal.endDate)}\nDays left: $daysLeft'),
                  const SizedBox(height: 6),
                  FutureBuilder<Map<String, int>>(
                    future: AppDb.instance.taskCountsForGoal(goal.id!),
                    builder: (_, s) {
                      final c = s.data ?? const {'total': 0, 'remaining': 0, 'completed': 0};
                      return Wrap(
                        spacing: 8,
                        children: [
                          Chip(label: Text('Completed: ${c['completed']}')),
                          Chip(label: Text('Remaining: ${c['remaining']}')),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                final changed = await showDialog(
                  context: context,
                  builder: (_) => LogProgressDialog(initialGoalId: goal.id),
                );
                if (changed == true && onLogged != null) onLogged!();
              },
              icon: const Icon(Icons.add_task),
              label: const Text('Log Progress'),
            )
          ],
        ),
      ),
    );
  }
}
