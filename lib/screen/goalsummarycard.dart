import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../helper/appdb.dart';
import '../model/goal.dart';

class GoalSummaryCard extends ConsumerWidget {
  final Goal goal;
  const GoalSummaryCard({super.key, required this.goal});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<double>(
      future: AppDb.instance.totalHoursForGoal(goal.id!),
      builder: (context, snapshot) {
        final hours = snapshot.data ?? 0.0;
        final now = DateTime.now();
        final remaining = goal.endDate.difference(now);
        final daysLeft = remaining.isNegative ? 0 : remaining.inDays;
        return Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: CircleAvatar(child: Text(daysLeft.toString())),
                title: Text(goal.title),
                subtitle: Text(
                  'Ends: ${DateFormat.yMMMd().format(goal.endDate)} • Total hours: ${hours.toStringAsFixed(1)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/goal/${goal.id}'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: _CountdownText(end: goal.endDate),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: FutureBuilder<Map<String, int>>(
                  future: AppDb.instance.taskCountsForGoal(goal.id!),
                  builder: (_, s) {
                    final c = s.data ?? const {'total': 0, 'remaining': 0, 'completed': 0};
                    return Text('Tasks: ${c['total']} (remaining: ${c['remaining']})');
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CountdownText extends StatefulWidget {
  final DateTime end;
  const _CountdownText({required this.end});

  @override
  State<_CountdownText> createState() => _CountdownTextState();
}

class _CountdownTextState extends State<_CountdownText> {
  Timer? _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final now = DateTime.now();
    if (!mounted) return;
    setState(() {
      _remaining = widget.end.difference(now);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final neg = _remaining.isNegative;
    final d = neg ? -_remaining : _remaining;
    final days = d.inDays;
    final remAfterDays = d - Duration(days: days);
    final hours = remAfterDays.inHours;
    final remAfterHours = remAfterDays - Duration(hours: hours);
    final minutes = remAfterHours.inMinutes;
    final seconds = (remAfterHours - Duration(minutes: minutes)).inSeconds;

    final parts = <String>[
      if (days > 0) '$days ${days == 1 ? 'day' : 'days'}',
      if (hours > 0 || days > 0) '$hours hr',
      if (minutes > 0 || hours > 0 || days > 0) '$minutes min',
      '$seconds sec',
    ].join(' ');

    final text = neg ? 'Overdue: $parts' : 'Remaining: $parts';
    return Text(
      text,
      style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600),
    );
  }
}

