import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
    final monthDaily = await db.dailyTotals(monthStart, monthEnd);
    final allTotal = await db.totalHoursAll();

    return {
      'todayByGoal': todayByGoal,
      'todayTotal': todayTotal,
      'todayGoals': todayGoals,
      'weekDaily': weekDaily,
      'todayByTask': todayByTask,
      'monthDaily': monthDaily,
      'allTotal': allTotal,
      'todayStart': todayStart,
      'weekStart': weekStart,
      'todayEnd': todayEnd,
      'monthStart': monthStart,
      'monthEnd': monthEnd,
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
        final allTotal = data['allTotal'] as double;

        return ListView(
          padding: const EdgeInsets.all(12),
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
            _TodayCard(total: todayTotal, byGoal: todayByGoal, goalsCount: todayGoals),
            const SizedBox(height: 8),
            _TodayTasksCard(rows: todayByTask),
            const SizedBox(height: 8),
            _BarsSectionTarget(
              title: 'Last 7 Days (vs 10h)',
              series: weekDaily,
              start: data['weekStart'] as DateTime,
              targetHours: 10.0,
            ),
            const SizedBox(height: 8),
            _BarsSection(title: 'This Month', series: monthDaily),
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
            Text('Goals updated: $goalsCount • Total: $h h $m m'),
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
                        '${v.toStringAsFixed(1)} / ${targetHours.toStringAsFixed(1)} h\n${pct}% • Remaining: ${remaining.toStringAsFixed(1)} h',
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
                    Text('$goal • $task', maxLines: 1, overflow: TextOverflow.ellipsis),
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
