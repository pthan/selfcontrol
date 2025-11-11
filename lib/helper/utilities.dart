import 'package:flutter/material.dart';

Future<DateTime?> showDateTimePicker(BuildContext context, {DateTime? initial}) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    firstDate: now,
    lastDate: now.add(const Duration(days: 3650)),
    initialDate: initial ?? now,
  );
  if (date == null) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial ?? now),
    initialEntryMode: TimePickerEntryMode.dial,
    builder: (ctx, child) {
      final mq = MediaQuery.of(ctx);
      return MediaQuery(
        data: mq.copyWith(alwaysUse24HourFormat: false),
        child: child ?? const SizedBox.shrink(),
      );
    },
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}
