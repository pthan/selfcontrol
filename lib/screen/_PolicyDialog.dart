import 'package:flutter/material.dart';
import '../helper/appdb.dart';

class PolicyDialog extends StatefulWidget {
  const PolicyDialog({super.key});

  @override
  State<PolicyDialog> createState() => _PolicyDialogState();
}

class _PolicyDialogState extends State<PolicyDialog> {
  final _daily = TextEditingController();
  final _weekly = TextEditingController();
  final _monthly = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await AppDb.instance.getPolicy();
    setState(() {
      _daily.text = ((p['daily_hours'] as num?)?.toDouble() ?? 0).toString();
      _weekly.text = ((p['weekly_hours'] as num?)?.toDouble() ?? 0).toString();
      _monthly.text = ((p['monthly_tasks'] as num?)?.toInt() ?? 0).toString();
      _loading = false;
    });
  }

  @override
  void dispose() {
    _daily.dispose();
    _weekly.dispose();
    _monthly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Policy Settings'),
      content: _loading
          ? const SizedBox(height: 100, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _daily,
                      decoration: const InputDecoration(labelText: 'Goal hours per day'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _weekly,
                      decoration: const InputDecoration(labelText: 'Goal hours per week'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _monthly,
                      decoration: const InputDecoration(labelText: 'Task completions per month'),
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        FilledButton(
          onPressed: () async {
            final d = double.tryParse(_daily.text.trim()) ?? 0;
            final w = double.tryParse(_weekly.text.trim()) ?? 0;
            final m = int.tryParse(_monthly.text.trim()) ?? 0;
            await AppDb.instance.savePolicy(dailyHours: d, weeklyHours: w, monthlyTasks: m);
            if (mounted) Navigator.pop(context, true);
          },
          child: const Text('Save'),
        )
      ],
    );
  }
}

