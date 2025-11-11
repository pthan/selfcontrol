import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../provider/taskprovider.dart';
import '_TodayTodosCard.dart';
import 'goalsummarycard.dart';
import '_NewGoalDialog.dart';
import '_LogProgressDialog.dart';
import '_SummaryTab.dart';
import '_PolicyDialog.dart';
import '../helper/appdb.dart';
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Ensure today's loop tasks are materialized as to-dos so summary can reflect planned hours
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await AppDb.instance.ensureLoopTodosForToday();
        // No direct provider here; TodayTodosCard will pull updated provider when its tab is viewed
      } catch (_) {}
    });
    final goals = ref.watch(goalsProvider);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
      appBar: AppBar(title: const Text('Dashboard'), actions: [
        IconButton(onPressed: () => context.push('/importExport'), icon: const Icon(Icons.file_download)),
        IconButton(onPressed: () => context.push('/todos'), icon: const Icon(Icons.alarm)),
        IconButton(onPressed: () => context.push('/goals'), icon: const Icon(Icons.flag)),
        IconButton(
          tooltip: 'Policy',
          onPressed: () async {
            final changed = await showDialog(context: context, builder: (_) => const PolicyDialog());
            if (changed == true) {
              // No specific provider to refresh; the banner below recomputes on build.
              // Force rebuild
              // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
              (context as Element).reassemble();
            }
          },
          icon: const Icon(Icons.tune),
        ),
        IconButton(
          tooltip: 'Operations',
          onPressed: () async {
            final changed = await showDialog(context: context, builder: (_) => const LogProgressDialog());
            if (changed == true) {
              ref.invalidate(goalsProvider);
            }
          },
          icon: const Icon(Icons.add_task),
        ),
      ], bottom: const TabBar(tabs: [
        Tab(text: 'Summary', icon: Icon(Icons.insights)),
        Tab(text: 'Goals', icon: Icon(Icons.flag)),
        Tab(text: 'To-Dos', icon: Icon(Icons.alarm)),
      ])),
      body: TabBarView(
        children: [
          // Summary first
          const SummaryTab(),
          goals.when(
            data: (items) => ListView(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).padding.bottom + 96),
              children: [
                ...items.map((g) => GoalSummaryCard(goal: g)).toList(),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
          ),
          // To-Dos tab
          ListView(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).padding.bottom + 96),
            children: const [
              _WeeklySuccessBanner(),
              SizedBox(height: 8),
              TodayTodosCard(),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await showDialog(context: context, builder: (_) => const NewGoalDialog());
          ref.invalidate(goalsProvider);
        },
        label: const Text('New Goal'),
        icon: const Icon(Icons.add),
      ),
    ));
  }
}

class _WeeklySuccessBanner extends StatelessWidget {
  const _WeeklySuccessBanner();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: AppDb.instance.getPolicy(),
      builder: (ctx, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final p = snap.data!;
        final weeklyGoal = (p['weekly_hours'] as num?)?.toDouble() ?? 0.0;
        if (weeklyGoal <= 0) return const SizedBox.shrink();
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, now.day);
        final weekStart = start.subtract(Duration(days: start.weekday - 1));
        final weekEnd = weekStart.add(const Duration(days: 7));
        return FutureBuilder<double>(
          future: AppDb.instance.hoursBetween(weekStart, weekEnd),
          builder: (ctx, s2) {
            if (!s2.hasData) return const SizedBox.shrink();
            final weekHours = s2.data ?? 0.0;
            if (weekHours < weeklyGoal) return const SizedBox.shrink();
            return Card(
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.orangeAccent, Colors.yellowAccent],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                ),
                child: _ClosableBanner(
                  text: 'Weekly goal achieved! ${weekHours.toStringAsFixed(1)} / ${weeklyGoal.toStringAsFixed(1)} hours',
                  keyId: 'weekly_${weekStart.toIso8601String().substring(0,10)}',
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ClosableBanner extends StatefulWidget {
  final String text;
  final String keyId;
  const _ClosableBanner({required this.text, required this.keyId});

  @override
  State<_ClosableBanner> createState() => _ClosableBannerState();
}

class _ClosableBannerState extends State<_ClosableBanner> {
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _checkSuppressed();
  }

  Future<void> _checkSuppressed() async {
    final row = await AppDb.instance.getAchievement(widget.keyId);
    final now = DateTime.now();
    if (row != null) {
      final dismissedUntil = row['dismissed_until'] as String?;
      if (dismissedUntil != null && dismissedUntil.isNotEmpty) {
        final until = DateTime.tryParse(dismissedUntil);
        if (until != null && now.isBefore(until)) {
          if (mounted) setState(() => _visible = false);
        }
      }
    }
  }

  Future<void> _close() async {
    await AppDb.instance.dismissAchievementFor(widget.keyId, const Duration(hours: 24));
    if (mounted) setState(() => _visible = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: Color(0xFFFFD700),
            child: Icon(Icons.emoji_events, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          IconButton(onPressed: _close, icon: const Icon(Icons.close)),
        ],
      ),
    );
  }
}

class _TodaySummaryBar extends StatelessWidget {
  const _TodaySummaryBar();

  Future<Map<String, int>> _loadCounts() async {
    final db = await AppDb.instance.db;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));

    int intFrom(dynamic v) => (v is int)
        ? v
        : (v is num)
            ? v.toInt()
            : int.tryParse(v.toString()) ?? 0;

    final gRows = await db.rawQuery('SELECT COUNT(*) as c FROM goals');
    final goals = intFrom(gRows.first['c']);

    final tRows = await db.rawQuery(
      'SELECT is_daily, done, COUNT(*) as c FROM todos WHERE due_at >= ? AND due_at < ? GROUP BY is_daily, done',
      [start.toIso8601String(), end.toIso8601String()],
    );

    int tasksToday = 0;
    int dailyToday = 0;
    int finishedTasks = 0;
    int remainingTasks = 0;
    for (final r in tRows) {
      final isDaily = intFrom(r['is_daily']) == 1;
      final done = intFrom(r['done']) == 1;
      final c = intFrom(r['c']);
      if (isDaily) {
        dailyToday += c;
      } else {
        tasksToday += c;
        if (done) {
          finishedTasks += c;
        } else {
          remainingTasks += c;
        }
      }
    }

    return {
      'goals': goals,
      'tasksToday': tasksToday,
      'dailyToday': dailyToday,
      'finishedTasks': finishedTasks,
      'remainingTasks': remainingTasks,
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FutureBuilder<Map<String, int>>(
      future: _loadCounts(),
      builder: (ctx, s) {
        if (!s.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(height: 48, child: Center(child: CircularProgressIndicator())),
            ),
          );
        }
        final m = s.data!;
        return Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _StatTile(
                  icon: Icons.flag,
                  color: cs.primary,
                  label: 'Total Goals',
                  value: m['goals']!.toString(),
                ),
                _StatTile(
                  icon: Icons.task_alt,
                  color: Colors.blueAccent,
                  label: 'Today Tasks',
                  value: m['tasksToday']!.toString(),
                ),
                _StatTile(
                  icon: Icons.calendar_today,
                  color: Colors.purple,
                  label: 'Daily Activities',
                  value: m['dailyToday']!.toString(),
                ),
                _StatTile(
                  icon: Icons.check_circle,
                  color: Colors.green,
                  label: 'Finished Today',
                  value: m['finishedTasks']!.toString(),
                ),
                _StatTile(
                  icon: Icons.pending_actions,
                  color: Colors.orange,
                  label: 'Remaining Today',
                  value: m['remainingTasks']!.toString(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  const _StatTile({required this.icon, required this.color, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = color.withOpacity(0.12);
    final screenW = MediaQuery.of(context).size.width;
    const outerPad = 24.0;
    const spacing = 12.0;
    final cols = screenW >= 720 ? 3 : 2;
    final tileW = (screenW - (outerPad * 2) - (cols - 1) * spacing) / cols;
    return SizedBox(
      width: tileW.clamp(140, 600),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: color,
              child: Icon(icon, color: cs.onPrimary, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
