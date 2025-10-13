import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helper/appdb.dart';
import '../provider/taskprovider.dart';
import 'goalsummarycard.dart';
import '_NewGoalDialog.dart';
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Goals')),
      body: goals.when(
        data: (items) => ListView.builder(
          itemCount: items.length,
          itemBuilder: (_, i) {
            final g = items[i];
            return Dismissible(
              key: ValueKey(g.id),
              background: Container(color: Colors.redAccent),
              onDismissed: (_) async {
                await AppDb.instance.delete('goals', g.id!);
                ref.invalidate(goalsProvider);
              },
              child:  GoalSummaryCard(goal: g),
            );
          },
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: FloatingActionButton(onPressed: () async {
        await showDialog(context: context, builder: (_) => const NewGoalDialog());
        ref.invalidate(goalsProvider);
      }, child: const Icon(Icons.add)),
    );
  }
}
