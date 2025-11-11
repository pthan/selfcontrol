import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection; // avoid name clash with intl's TextDirection
import 'package:go_router/go_router.dart';
import 'dart:ui' as ui;
import 'dart:math' as math;

import '../helper/appdb.dart';

class SummaryTab extends StatefulWidget {
  const SummaryTab({super.key});

  @override
  State<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<SummaryTab> {
  int _tick = 0;
  void _refresh() => setState(() => _tick++);

  Future<Map<String, dynamic>> _load() async {
    final db = AppDb.instance;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = todayStart.add(const Duration(days: 1));
    final weekStart = todayStart.subtract(const Duration(days: 6));
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 1);

    final todayByGoal = await db.hoursByGoalBetween(todayStart, todayEnd);
    // Per-task breakdown for today, including planned and total-to-date to compute remaining
    final todayByTask = await (await db.db).rawQuery(
      '''
SELECT t.id as task_id,
       t.title as task_title,
       g.title as goal_title,
       COALESCE(SUM(pl.hours), 0) as today_hours,
       (SELECT COALESCE(SUM(pl2.hours), 0)
          FROM progress_logs pl2
         WHERE pl2.task_id = t.id) as total_hours,
       COALESCE(t.planned_hours, 0) as planned_hours
  FROM progress_logs pl
  JOIN tasks t ON pl.task_id = t.id
  JOIN goals g ON t.goal_id = g.id
 WHERE pl.date >= ? AND pl.date < ?
 GROUP BY t.id, t.title, g.title, t.planned_hours
 ORDER BY today_hours DESC
      ''', [todayStart.toIso8601String(), todayEnd.toIso8601String()],
    );
    final todayTotal = todayByGoal.fold<double>(0, (p, e) => p + ((e['hours'] as num?)?.toDouble() ?? 0));
    final todayGoals = todayByGoal.length;

    final weekDaily = await db.dailyTotals(weekStart, todayEnd);
    // Last 7 days inclusive of today
    final chartStart = todayStart.subtract(const Duration(days: 6));
    final workingSeries = await db.workingHoursBetween(chartStart, todayEnd);
    final monthDaily = await db.dailyTotals(monthStart, monthEnd);
    final allTotal = await db.totalHoursAll();
    final policy = await db.getPolicy();
    final policyDailyPlanHours = (policy['daily_hours'] as num?)?.toDouble() ?? 0.0;
    // Sum planned minutes from todos due today
    final pmRows = await (await db.db).rawQuery(
      'SELECT COALESCE(SUM(planned_minutes),0) as pm FROM todos WHERE due_at >= ? AND due_at < ? AND planned_minutes IS NOT NULL',
      [todayStart.toIso8601String(), todayEnd.toIso8601String()],
    );
    final pm = (pmRows.first['pm'] as num?)?.toInt() ?? 0;
    final todosPlanHours = (pm / 60.0);
    final dailyPlanHours = todosPlanHours > 0 ? todosPlanHours : policyDailyPlanHours;

    return {
      'todayByGoal': todayByGoal,
      'todayTotal': todayTotal,
      'todayGoals': todayGoals,
      'weekDaily': weekDaily,
      'todayByTask': todayByTask,
      'monthDaily': monthDaily,
      'allTotal': allTotal,
      'dailyPlanHours': dailyPlanHours,
      'todosPlanHours': todosPlanHours,
      'policyPlanHours': policyDailyPlanHours,
      'todayStart': todayStart,
      'weekStart': weekStart,
      'chartStart': chartStart,
      'todayEnd': todayEnd,
      'monthStart': monthStart,
      'monthEnd': monthEnd,
      'workingHr': workingSeries,
    };
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      key: ValueKey(_tick),
      future: _load(),
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = s.data!;
        final todayByGoal = List<Map<String, Object?>>.from(data['todayByGoal']);
        final todayTotal = data['todayTotal'] as double;
        final todayGoals = data['todayGoals'] as int;
        final weekDaily = List<Map<String, Object?>>.from(data['weekDaily']);
        final todayByTask = List<Map<String, Object?>>.from(data['todayByTask']);
        final monthDaily = List<Map<String, Object?>>.from(data['monthDaily']);
        final workingHr = List<Map<String, Object?>>.from(data['workingHr']);
        // Use policy daily hours as the planned baseline, show actual from todos
        final policyPlanHours = data['policyPlanHours'] as double;
        double whTodayPlanned = policyPlanHours;
        // Compute today's actual from series
        final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
        double whTodayActual = 0.0;
        for (final r in workingHr) {
          if ((r['d'] as String?) == todayKey) {
            final a = r['actual_hours'];
            whTodayActual = (a is num) ? a.toDouble() : double.tryParse(a.toString()) ?? 0.0;
            break;
          }
        }
        final allTotal = data['allTotal'] as double;
        final dailyPlanHours = data['dailyPlanHours'] as double;
        final todosPlanHours = data['todosPlanHours'] as double;

        final bottomInset = MediaQuery.of(context).padding.bottom;
        return ListView(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + bottomInset + 96),
          children: [
            Row(
              children: [
                Expanded(child: Text('Summary', style: Theme.of(context).textTheme.titleLarge)),
                IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh')
              ],
            ),
            const SizedBox(height: 8),
            const _PolicySuccessBanner(),
            const SizedBox(height: 8),
            const _TodaySummaryRibbon(),
            const SizedBox(height: 8),
            _TotalCard(allTotal: allTotal),
            const SizedBox(height: 8),
            _DailyPlanVsActualCard(plan: dailyPlanHours, actual: todayTotal),
            if (todosPlanHours <= 0 && policyPlanHours > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Using policy daily hours: ${policyPlanHours.toStringAsFixed(1)} h', style: Theme.of(context).textTheme.labelSmall),
              ),
            const SizedBox(height: 8),
            _TodayCard(total: todayTotal, byGoal: todayByGoal, goalsCount: todayGoals),
            const SizedBox(height: 8),
            _TodayTasksCard(rows: todayByTask),
            const SizedBox(height: 8),
            _BarsSectionTarget(
              title: 'Last 7 Days (vs ${policyPlanHours.toStringAsFixed(0)}h)',
              series: weekDaily,
              start: data['weekStart'] as DateTime,
              targetHours: policyPlanHours,
            ),
            const SizedBox(height: 8),
            _BarsSection(title: 'This Month', series: monthDaily),
            const SizedBox(height: 8),
            _WorkingHoursTodayCard(planned: whTodayPlanned, actual: whTodayActual),
            const SizedBox(height: 8),
            _WorkingHoursChartCard(
              title: 'Working Hours (Recent Days, vs ${policyPlanHours.toStringAsFixed(1)}h)',
              series: workingHr,
              start: data['chartStart'] as DateTime,
              daysCount: 7,
              targetHours: policyPlanHours,
            ),
          ],
        );
      },
    );
  }
}

class _TodaySummaryRibbon extends StatelessWidget {
  const _TodaySummaryRibbon();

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

    int goalTotal = 0;
    int goalFinished = 0;
    int goalRemaining = 0;
    int dailyTotal = 0;
    int dailyFinished = 0;
    int dailyRemaining = 0;
    for (final r in tRows) {
      final isDaily = intFrom(r['is_daily']) == 1;
      final done = intFrom(r['done']) == 1;
      final c = intFrom(r['c']);
      if (isDaily) {
        dailyTotal += c;
        if (done) {
          dailyFinished += c;
        } else {
          dailyRemaining += c;
        }
      } else {
        goalTotal += c;
        if (done) {
          goalFinished += c;
        } else {
          goalRemaining += c;
        }
      }
    }

    return {
      'goals': goals,
      'goalTotal': goalTotal,
      'goalFinished': goalFinished,
      'goalRemaining': goalRemaining,
      'dailyTotal': dailyTotal,
      'dailyFinished': dailyFinished,
      'dailyRemaining': dailyRemaining,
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Quick tile for total goals
        Row(children: [
          Container(
              child: _StatTile(
                icon: Icons.flag,
                color: cs.primary,
                label: 'Total Goals',
                value: m['goals']!.toString(),
              ),
            ),

          const SizedBox(height: 8),
          Container(
             margin:EdgeInsets.only(left: 10),

            child: _StatTile(
                icon: Icons.dashboard,
                color: Colors.indigo,
                label: 'Today  Tasks',
                value: ((m['goalTotal'] ?? 0) + (m['dailyTotal'] ?? 0)).toString(),
              ),

          ),
        ],),
            const SizedBox(height: 8),
            // Goal tasks group
            _GroupPanel(
              title: 'Goal Tasks Today',
              tiles: [
                _StatTile(
                  icon: Icons.task_alt,
                  color: Colors.blueAccent,
                  label: 'Today Goal Tasks',
                  value: m['goalTotal']!.toString(),
                ),
                _StatTile(
                  icon: Icons.check_circle,
                  color: Colors.green,
                  label: 'Finished Goal',
                  value: m['goalFinished']!.toString(),
                ),
              ],
              remainLabel: _RemainBadge(
                text: 'Remaining Goal: ${m['goalRemaining']}',
              ),
            ),
            const SizedBox(height: 8),
            // Daily activities group
            _GroupPanel(
              title: 'Daily Activities Today',
              tiles: [
                _StatTile(
                  icon: Icons.calendar_today,
                  color: Colors.purple,
                  label: 'Daily Activities',
                  value: m['dailyTotal']!.toString(),
                ),
                _StatTile(
                  icon: Icons.check_circle_outline,
                  color: Colors.teal,
                  label: 'Finished Daily',
                  value: m['dailyFinished']!.toString(),
                ),
              ],
              remainLabel: _RemainBadge(
                text: 'Remaining Daily: ${m['dailyRemaining']}',
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GroupPanel extends StatelessWidget {
  final String title;
  final List<Widget> tiles;
  final Widget remainLabel;
  const _GroupPanel({required this.title, required this.tiles, required this.remainLabel});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.segment, color: cs.primary),
                const SizedBox(width: 6),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 12, children: tiles),
            const SizedBox(height: 8),
            remainLabel,
          ],
        ),
      ),
    );
  }
}

class _RemainBadge extends StatelessWidget {
  final String text;
  const _RemainBadge({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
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
    // Compute width using screen size to avoid unconstrained issues inside Wrap
    final screenW = MediaQuery.of(context).size.width;
    const outerPad = 24.0; // approximate page padding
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

class _PolicySuccessBanner extends StatefulWidget {
  const _PolicySuccessBanner();

  @override
  State<_PolicySuccessBanner> createState() => _PolicySuccessBannerState();
}

class _PolicySuccessBannerState extends State<_PolicySuccessBanner> {
  late Future<List<_AchModel>> _f;

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<List<_AchModel>> _load() async {
    final policy = await AppDb.instance.getPolicy();
    final dailyGoal = (policy['daily_hours'] as num?)?.toDouble() ?? 0.0;
    final weeklyGoal = (policy['weekly_hours'] as num?)?.toDouble() ?? 0.0;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final today = await AppDb.instance.hoursBetween(start, end);
    final weekStart = start.subtract(Duration(days: start.weekday - 1));
    final weekEnd = weekStart.add(const Duration(days: 7));
    final week = await AppDb.instance.hoursBetween(weekStart, weekEnd);
    final acc = await AppDb.instance.getAccount();
    final name = (acc != null ? acc['name'] as String : '');

    final items = <_AchModel>[];
    if (dailyGoal > 0 && today >= dailyGoal) {
      final key = 'daily_${DateFormat('yyyyMMdd').format(start)}';
      if (await _shouldShow(key)) {
        await AppDb.instance.upsertAchievementShown(key, DateTime.now());
        items.add(_AchModel(
          key: key,
          icon: Icons.celebration,
          color: Colors.green,
          title: 'Congratulations${name.isEmpty ? '' : ' $name'}! Daily goal met',
          subtitle: '${today.toStringAsFixed(1)} / ${dailyGoal.toStringAsFixed(1)} hours today',
        ));
      }
    }
    if (weeklyGoal > 0 && week >= weeklyGoal) {
      final key = 'weekly_${DateFormat('yyyyMMdd').format(weekStart)}';
      if (await _shouldShow(key)) {
        await AppDb.instance.upsertAchievementShown(key, DateTime.now());
        items.add(_AchModel(
          key: key,
          icon: Icons.emoji_events,
          color: Colors.teal,
          title: 'Weekly goal achieved',
          subtitle: '${week.toStringAsFixed(1)} / ${weeklyGoal.toStringAsFixed(1)} hours this week',
        ));
      }
    }
    return items;
  }

  Future<bool> _shouldShow(String key) async {
    final row = await AppDb.instance.getAchievement(key);
    final now = DateTime.now();
    if (row == null) return true;
    final dismissedUntil = row['dismissed_until'] as String?;
    if (dismissedUntil != null && dismissedUntil.isNotEmpty) {
      final until = DateTime.tryParse(dismissedUntil);
      if (until != null && now.isBefore(until)) return false;
    }
    final shownAtStr = row['shown_at'] as String?;
    if (shownAtStr != null) {
      final shownAt = DateTime.tryParse(shownAtStr);
      if (shownAt != null && now.difference(shownAt) > const Duration(hours: 24)) return false;
    }
    return true;
  }

  Future<void> _dismiss(String key) async {
    await AppDb.instance.dismissAchievementFor(key, const Duration(hours: 24));
    if (mounted) setState(() => _f = Future.value([]));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_AchModel>>(
      future: _f,
      builder: (ctx, s) {
        if (!s.hasData || s.data!.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...s.data!.map((m) => _SuccessCard(
                  icon: m.icon,
                  color: m.color,
                  title: m.title,
                  subtitle: m.subtitle,
                  onClose: () => _dismiss(m.key),
                )),
          ],
        );
      },
    );
  }
}

class _AchModel {
  final String key;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  _AchModel({required this.key, required this.icon, required this.color, required this.title, required this.subtitle});
}

class _SuccessCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onClose;
  const _SuccessCard({required this.icon, required this.color, required this.title, required this.subtitle, this.onClose});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gold = Color(0xFFFFD700);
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
        child: ListTile(
          leading: CircleAvatar(backgroundColor: gold, child: Icon(icon, color: cs.onPrimary)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle),
          trailing: IconButton(icon: const Icon(Icons.close), onPressed: onClose),
        ),
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  final double allTotal;
  const _TotalCard({required this.allTotal});
  @override
  Widget build(BuildContext context) {
    final h = allTotal.floor();
    final m = ((allTotal - h) * 60).round();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.timer_outlined),
        title: const Text('Total Operations'),
        subtitle: Text('$h h $m m'),
      ),
    );
  }
}

class _DailyPlanVsActualCard extends StatelessWidget {
  final double plan;
  final double actual;
  const _DailyPlanVsActualCard({required this.plan, required this.actual});

  @override
  Widget build(BuildContext context) {
    final met = plan > 0 && actual >= plan;
    final remaining = plan > 0 ? (plan - actual).clamp(0.0, double.infinity) : 0.0;
    final ratio = plan > 0 ? (actual / plan).clamp(0.0, 1.0) : 0.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Today's Plan vs Actual", style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 10,
                      backgroundColor: Colors.grey.shade300,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 160,
                  child: Text(
                    plan > 0
                        ? '${actual.toStringAsFixed(1)} / ${plan.toStringAsFixed(1)} h\nRemaining: ${remaining.toStringAsFixed(1)} h'
                        : 'Actual: ${actual.toStringAsFixed(1)} h\nPlan not set',
                    textAlign: TextAlign.right,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(met ? Icons.check_circle : Icons.schedule,
                    color: met ? Colors.green : Colors.orange, size: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  final double total;
  final List<Map<String, Object?>> byGoal;
  final int goalsCount;
  const _TodayCard({required this.total, required this.byGoal, required this.goalsCount});

  @override
  Widget build(BuildContext context) {
    final h = total.floor();
    final m = ((total - h) * 60).round();
    final double max = (byGoal
            .map((e) => (e['hours'] as num?)?.toDouble() ?? 0)
            .fold<double>(0, (p, v) => v > p ? v : p))
        .clamp(0, double.infinity)
        .toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Today', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Goals updated: $goalsCount | Total: $h h $m m'),
            const SizedBox(height: 8),
            if (byGoal.isEmpty) const Text('No progress yet today.')
            else ...byGoal
                .map((g) => _BarRow(
                      label: g['goal_title'] as String,
                      value: ((g['hours'] as num?)?.toDouble() ?? 0.0),
                      max: (max <= 0 ? 1.0 : max),
                    ))
                .toList(),
          ],
        ),
      ),
    );
  }
}

class _BarsSection extends StatelessWidget {
  final String title;
  final List<Map<String, Object?>> series; // expects keys: 'd' (YYYY-MM-DD), 'hours'
  const _BarsSection({required this.title, required this.series});
  @override
  Widget build(BuildContext context) {
    final double max = (series
            .map((e) => (e['hours'] as num?)?.toDouble() ?? 0)
            .fold<double>(0, (p, v) => v > p ? v : p))
        .clamp(0, double.infinity)
        .toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (series.isEmpty) const Text('No data')
            else ...series.map((e) {
              final d = e['d'] as String? ?? '';
              final double v = ((e['hours'] as num?)?.toDouble() ?? 0.0);
              final label = _formatDay(d);
              return _BarRow(label: label, value: v, max: (max <= 0 ? 1.0 : max));
            }).toList(),
          ],
        ),
      ),
    );
  }

  String _formatDay(String d) {
    try {
      final dt = DateTime.parse(d);
      return DateFormat('MMM d (EEE)').format(dt);
    } catch (_) {
      return d;
    }
  }
}

class _BarsSectionTarget extends StatelessWidget {
  final String title;
  final List<Map<String, Object?>> series; // expects keys: 'd' (YYYY-MM-DD), 'hours'
  final DateTime start; // start day for 7-day window
  final double targetHours; // daily target (e.g., 10.0)
  const _BarsSectionTarget({
    required this.title,
    required this.series,
    required this.start,
    required this.targetHours,
  });

  double _asDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  @override
  Widget build(BuildContext context) {
    // Build a map of day (yyyy-mm-dd) -> hours
    final Map<String, double> byDay = {};
    for (final e in series) {
      final d = e['d'] as String?;
      final h = _asDouble(e['hours']);
      if (d != null && d.isNotEmpty) byDay[d] = h;
    }
    // Collect seven days from start inclusive
    final days = List.generate(7, (i) => start.add(Duration(days: i)));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...days.map((dt) {
              final key = DateFormat('yyyy-MM-dd').format(dt);
              final v = byDay[key] ?? 0.0;
              final ratio = targetHours <= 0 ? 0.0 : (v / targetHours).clamp(0.0, 1.0);
              final pct = (targetHours <= 0) ? 0 : ((v / targetHours) * 100).clamp(0, 100).round();
              final remaining = (targetHours - v).clamp(0.0, double.infinity);
              final met = v >= targetHours;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(width: 120, child: Text(DateFormat('MMM d (EEE)').format(dt))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 10,
                          backgroundColor: Colors.grey.shade300,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 140,
              child: Text(
                '${v.toStringAsFixed(1)} / ${targetHours.toStringAsFixed(1)} h\nProgress: ${pct}% | Remaining: ${remaining.toStringAsFixed(1)} h',
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.labelSmall,
              ),
                    ),
                    const SizedBox(width: 6),
                    Icon(met ? Icons.check_circle : Icons.cancel,
                        color: met ? Colors.green : Colors.red, size: 16),
                  ],
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }
}

class _TodayTasksCard extends StatelessWidget {
  final List<Map<String, Object?>> rows;
  const _TodayTasksCard({required this.rows});

  double _asDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Card(child: ListTile(title: Text('No task activity today')));
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Today's Tasks Progress", style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...rows.map((r) {
              final goal = (r['goal_title'] as String?) ?? '';
              final task = (r['task_title'] as String?) ?? '';
              final today = _asDouble(r['today_hours']);
              final total = _asDouble(r['total_hours']);
              final planned = _asDouble(r['planned_hours']);
              final remaining = (planned > 0) ? (planned - total).clamp(0.0, double.infinity) : 0.0;
              final ratio = (planned > 0) ? (total / planned).clamp(0.0, 1.0) : 0.0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$goal | $task', maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Today: ${today.toStringAsFixed(1)} h'),
                        if (planned > 0)
                          Text('Remaining: ${remaining.toStringAsFixed(1)} h'),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  const _BarRow({required this.label, required this.value, required this.max});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label)),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (max <= 0) ? 0 : (value / max).clamp(0.0, 1.0),
                minHeight: 10,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 56, child: Text('${value.toStringAsFixed(1)} h', textAlign: TextAlign.right)),
        ],
      ),
    );
  }
}

class _WorkingHoursChartCard extends StatefulWidget {
  final String title;
  final List<Map<String, Object?>> series; // keys: d (yyyy-MM-dd), planned_hours, actual_hours
  final DateTime start; // window start
  final int daysCount; // number of days to render (enables horizontal scroll)
  final double targetHours; // policy daily goal baseline
  const _WorkingHoursChartCard({required this.title, required this.series, required this.start, this.daysCount = 7, required this.targetHours});

  @override
  State<_WorkingHoursChartCard> createState() => _WorkingHoursChartCardState();
}

class _WorkingHoursChartCardState extends State<_WorkingHoursChartCard> {
  int? _selectedIndex;

  double _niceUpperBound(double v) {
    // Round up to a human-friendly number: 1,2,2.5,5,10 * 10^k
    if (v <= 0) return 1.0;
    final k = (math.log(v) / math.ln10).floor();
    final pow10 = math.pow(10, k).toDouble();
    final n = v / pow10;
    double m;
    if (n <= 1) m = 1;
    else if (n <= 2) m = 2;
    else if (n <= 2.5) m = 2.5;
    else if (n <= 5) m = 5;
    else m = 10;
    return m * pow10;
  }

  List<double> _niceTicks(double maxVal) {
    final top = _niceUpperBound(maxVal);
    final step = top / 4; // 4 grid lines above baseline
    return [step, step * 2, step * 3, step * 4];
  }

  double _asDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  @override
  Widget build(BuildContext context) {
    // Build day-indexed maps from working_hr rows
    final Map<String, double> planned = {};
    final Map<String, double> actual = {};
    for (final r in widget.series) {
      final d = r['d'] as String?;
      if (d == null) continue;
      planned[d] = _asDouble(r['planned_hours']);
      actual[d] = _asDouble(r['actual_hours']);
    }
    final days = List.generate(widget.daysCount, (i) => widget.start.add(Duration(days: i)));
    final labels = <String>[];
    for (int i = 0; i < days.length; i++) {
      final d = days[i];
      if (i == days.length - 1) {
        labels.add(DateFormat('MMM d').format(d)); // today label with month
      } else {
        labels.add(DateFormat('d').format(d)); // previous days as day-of-month only
      }
    }
    // Use planned/actual directly from working_hr table per day
    final pVals = <double>[];
    final aVals = <double>[];
    double maxV = 0.0;
    for (int i = 0; i < days.length; i++) {
      final d = days[i];
      final key = DateFormat('yyyy-MM-dd').format(d);
      final pv = planned[key] ?? 0.0; // per-day planned from table
      final av = actual[key] ?? 0.0; // per-day actual
      pVals.add(pv);
      aVals.add(av);
      if (pv > maxV) maxV = pv;
      if (av > maxV) maxV = av;
    }
    if (maxV <= 0) maxV = 1.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            LayoutBuilder(builder: (ctx, cons) {
              final width = cons.maxWidth;
              const leftPad = 44.0;
              const rightPad = 24.0; // extra space so today's tooltip doesn't clip
              final chartW = width - leftPad - rightPad;
              final stepX = chartW / (labels.length - 1);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  final dx = d.localPosition.dx;
                  final idx = ((dx - leftPad) / stepX).round().clamp(0, labels.length - 1);
                  setState(() => _selectedIndex = idx);
                },
                child: SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: _LineChart(
                    labels: labels,
                    // Draw Actual first, then Planned on top so targets remain visible when equal
                    series: [
                      _Series(name: 'Actual', color: Colors.blue, values: aVals),
                      // Draw Planned as a regular line (no step) to match Actual’s style
                      _Series(name: 'Planned', color: Colors.orange, values: pVals, step: false),
                    ],
                    // Fixed 15h scale to match requested ticks 1,3,5,8,10,15
                    maxY: 15.0,
                    labelColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.72),
                    gridColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.25),
                    selectedIndex: _selectedIndex,
                    ticks: null, // use fixed ticks 1,3,5,8,10,15
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              children: const [
                _LegendDot(color: Colors.orange, label: 'Planned'),
                _LegendDot(color: Colors.blue, label: 'Actual'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkingHoursTodayCard extends StatelessWidget {
  final double planned;
  final double actual;
  const _WorkingHoursTodayCard({required this.planned, required this.actual});

  @override
  Widget build(BuildContext context) {
    final ratio = planned > 0 ? (actual / planned).clamp(0.0, 1.0) : 0.0;
    final met = planned > 0 && actual >= planned;
    final remaining = (planned - actual).clamp(0.0, double.infinity);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push('/todayWorking'),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Today's Working Hours", style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 10,
                      backgroundColor: Colors.grey.shade300,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 160,
                  child: Text(
                    planned > 0
                        ? '${actual.toStringAsFixed(1)} / ${planned.toStringAsFixed(1)} h\nRemaining: ${remaining.toStringAsFixed(1)} h'
                        : 'Actual: ${actual.toStringAsFixed(1)} h\nPlan not set',
                    textAlign: TextAlign.right,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(met ? Icons.check_circle : Icons.schedule,
                    color: met ? Colors.green : Colors.orange, size: 16),
              ],
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _Series {
  final String name;
  final Color color;
  final List<double> values; // length = 7
  final bool step; // whether to draw with step/stair style
  const _Series({required this.name, required this.color, required this.values, this.step = false});
}

class _LineChart extends StatelessWidget {
  final List<String> labels; // x-axis labels
  final List<_Series> series; // series to draw
  final double maxY; // maximum value to scale
  final Color labelColor;
  final Color gridColor;
  final int? selectedIndex; // show labels when tapped
  final List<double>? ticks; // custom y ticks (above baseline)
  const _LineChart({required this.labels, required this.series, required this.maxY, required this.labelColor, required this.gridColor, this.selectedIndex, this.ticks});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LineChartPainter(labels: labels, series: series, maxY: maxY, labelColor: labelColor, gridColor: gridColor, selectedIndex: selectedIndex, ticks: ticks),
      size: Size.infinite,
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<String> labels;
  final List<_Series> series;
  final double maxY;
  final Color labelColor;
  final Color gridColor;
  final int? selectedIndex;
  final List<double>? ticks;
  _LineChartPainter({required this.labels, required this.series, required this.maxY, required this.labelColor, required this.gridColor, this.selectedIndex, this.ticks});

  final double _leftPad = 44;
  final double _bottomPad = 28;
  final double _rightPad = 24; // add right margin for labels/tooltip
  // if ticks is provided, use it; otherwise fallback to these
  final List<double> _fixedTicks = const [1, 3, 5, 8, 10, 15];

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final chartW = width - _leftPad - _rightPad;
    final chartH = height - _bottomPad - 8;
    final origin = Offset(_leftPad, height - _bottomPad);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // Axes
    canvas.drawLine(origin, Offset(origin.dx + chartW, origin.dy), gridPaint);
    canvas.drawLine(origin, Offset(origin.dx, origin.dy - chartH), gridPaint);

    // Horizontal grid + labels
    final textPainter = TextPainter(textDirection: ui.TextDirection.ltr, maxLines: 1);
    // Baseline at 0h
    canvas.drawLine(Offset(origin.dx, origin.dy), Offset(origin.dx + chartW, origin.dy), gridPaint..strokeWidth = 1);
    final tickValues = ticks ?? _fixedTicks;
    for (final v in tickValues) {
      final y = origin.dy - (v / maxY) * chartH;
      canvas.drawLine(Offset(origin.dx, y), Offset(origin.dx + chartW, y), gridPaint);
      textPainter.text = TextSpan(text: v.toStringAsFixed(0), style: TextStyle(fontSize: 10, color: labelColor));
      textPainter.layout();
      textPainter.paint(canvas, Offset(origin.dx - textPainter.width - 6, y - textPainter.height / 2));
    }

    // X labels
    final stepX = chartW / (labels.length - 1);
    for (int i = 0; i < labels.length; i++) {
      final x = origin.dx + stepX * i;
      final tp = TextPainter(textDirection: ui.TextDirection.ltr, maxLines: 1);
      tp.text = TextSpan(text: labels[i], style: TextStyle(fontSize: 10, color: labelColor));
      tp.layout(maxWidth: stepX + 6);
      tp.paint(canvas, Offset(x - tp.width / 2, origin.dy + 4));
    }

    // Axis titles
    // Y-axis: "Hours" rotated vertically
    final axisTP = TextPainter(textDirection: ui.TextDirection.ltr, maxLines: 1);
    axisTP.text = TextSpan(text: 'Hours', style: TextStyle(fontSize: 11, color: labelColor, fontWeight: FontWeight.w600));
    axisTP.layout();
    canvas.save();
    canvas.translate(12, origin.dy - chartH / 2);
    canvas.rotate(-math.pi / 2);
    axisTP.paint(canvas, Offset(-axisTP.width / 2, -axisTP.height / 2));
    canvas.restore();
    // X-axis: "Date" centered under axis
    final xAxisTP = TextPainter(textDirection: ui.TextDirection.ltr, maxLines: 1);
    xAxisTP.text = TextSpan(text: 'Date', style: TextStyle(fontSize: 11, color: labelColor, fontWeight: FontWeight.w600));
    xAxisTP.layout();
    xAxisTP.paint(canvas, Offset(origin.dx + chartW / 2 - xAxisTP.width / 2, origin.dy + 20));

    double yFor(double v) => origin.dy - (v / maxY) * chartH;

    // Draw series lines
    for (final s in series) {
      final path = Path();
      for (int i = 0; i < s.values.length; i++) {
        final x = origin.dx + stepX * i;
        final y = yFor(s.values[i].clamp(0.0, double.infinity));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          if (s.step) {
            // stair/step: horizontal from prev x to current x at prev y, then vertical to current y
            final prevY = yFor(s.values[i - 1].clamp(0.0, double.infinity));
            path.lineTo(x, prevY);
            path.lineTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
      }
      final paint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.name == 'Planned' ? 2.6 : 2.0;
      canvas.drawPath(path, paint);
      // Draw points
      final dotPaint = Paint()..color = s.color;
      for (int i = 0; i < s.values.length; i++) {
        final x = origin.dx + stepX * i;
        final y = yFor(s.values[i].clamp(0.0, double.infinity));
        // draw a small white halo for contrast then colored dot
        final halo = Paint()..color = Colors.white;
        canvas.drawCircle(Offset(x, y), 3.2, halo);
        canvas.drawCircle(Offset(x, y), 2.4, dotPaint);
      }
    }

    // Tooltip for selected index
    if (selectedIndex != null && selectedIndex! >= 0 && selectedIndex! < labels.length) {
      final i = selectedIndex!;
      final x = origin.dx + stepX * i;
      // Find values by series name
      double? plannedV;
      double? actualV;
      for (final s in series) {
        if (s.name == 'Planned') plannedV = s.values[i];
        if (s.name == 'Actual') actualV = s.values[i];
      }
      // Draw vertical guide
      final guidePaint = Paint()
        ..color = gridColor
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      canvas.drawLine(Offset(x, origin.dy - chartH), Offset(x, origin.dy), guidePaint);

      final tp = TextPainter(textDirection: ui.TextDirection.ltr, maxLines: 1);
      void drawTag(double v, Color color, double dy, String label) {
        final text = TextSpan(text: label, style: const TextStyle(fontSize: 10, color: Colors.white));
        tp.text = text;
        tp.layout();
        final pad = 4.0;
        final boxW = tp.width + 2 * pad;
        // Default position to the right
        double boxLeft = x + 6;
        // If it would clip off the chart area, flip to the left
        final chartRight = _leftPad + chartW;
        if (boxLeft + boxW > chartRight) {
          boxLeft = x - 6 - boxW;
          if (boxLeft < 4) boxLeft = 4; // clamp to canvas
        }
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(boxLeft, dy - tp.height - 2 * pad, boxW, tp.height + 2 * pad),
          const Radius.circular(6),
        );
        final bg = Paint()..color = Colors.black.withOpacity(0.7);
        canvas.drawRRect(rect, bg);
        tp.paint(canvas, Offset(boxLeft + pad, dy - tp.height - pad));
        // small color indicator
        final dot = Paint()..color = color;
        final dotX = (boxLeft < x) ? (boxLeft + boxW + 4) : (boxLeft - 4);
        canvas.drawCircle(Offset(dotX, dy - tp.height / 2 - 1), 3, dot);
      }

      if (plannedV != null) {
        final y = yFor(plannedV!.clamp(0.0, double.infinity));
        drawTag(plannedV!, const Color(0xFFFFA000), y - 6, 'Planned ${plannedV!.toStringAsFixed(1)} h');
      }
      if (actualV != null) {
        final y = yFor(actualV!.clamp(0.0, double.infinity));
        drawTag(actualV!, const Color(0xFF1976D2), y + 24, 'Actual ${actualV!.toStringAsFixed(1)} h');
      }
    } else if (labels.isNotEmpty) {
      // Persistent labels for the latest day (right-most) without tapping
      final i = labels.length - 1;
      final x = origin.dx + stepX * i;
      double? plannedV;
      double? actualV;
      for (final s in series) {
        if (s.name == 'Planned') plannedV = s.values[i];
        if (s.name == 'Actual') actualV = s.values[i];
      }
      final tp = TextPainter(textDirection: ui.TextDirection.ltr, maxLines: 1);
      void drawMiniTag(double v, Color color, double dy, String label) {
        final text = TextSpan(text: label, style: const TextStyle(fontSize: 9, color: Colors.white));
        tp.text = text;
        tp.layout();
        const pad = 3.0;
        final boxW = tp.width + 2 * pad;
        double boxLeft = x + 6;
        final chartRight = _leftPad + chartW;
        if (boxLeft + boxW > chartRight) boxLeft = x - 6 - boxW;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(boxLeft, dy - tp.height - 2 * pad, boxW, tp.height + 2 * pad),
          const Radius.circular(6),
        );
        final bg = Paint()..color = Colors.black.withOpacity(0.65);
        canvas.drawRRect(rect, bg);
        tp.paint(canvas, Offset(boxLeft + pad, dy - tp.height - pad));
        final dot = Paint()..color = color;
        canvas.drawCircle(Offset(x, dy), 2.2, dot);
      }
      if (plannedV != null) {
        final y = yFor(plannedV!.clamp(0.0, double.infinity));
        drawMiniTag(plannedV!, const Color(0xFFFFA000), y - 8, 'P ${plannedV!.toStringAsFixed(1)}h');
      }
      if (actualV != null) {
        final y = yFor(actualV!.clamp(0.0, double.infinity));
        drawMiniTag(actualV!, const Color(0xFF1976D2), y + 18, 'A ${actualV!.toStringAsFixed(1)}h');
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) {
    return oldDelegate.labels != labels || oldDelegate.series != series || oldDelegate.maxY != maxY;
  }
}
