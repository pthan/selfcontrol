import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

// Background tap/action handler for notifications (Android/iOS).
// Keep this a top-level function and annotate as entry-point so it can
// be invoked when the app is terminated.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) async {
  // If we later add looping alarm audio, this is where we would stop it.
  // For now, the action configured with cancelNotification=true will dismiss it.
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();
  final _plugin = FlutterLocalNotificationsPlugin();
  static const MethodChannel _ch = MethodChannel('selfcontrol/alarm');
  static int _lastId = 0x12345;
  int _genId() {
    final nowBits = DateTime.now().microsecondsSinceEpoch & 0x1fffffff;
    _lastId = ((_lastId + 73) ^ nowBits) & 0x7fffffff;
    if (_lastId == 0) _lastId = 1;
    return _lastId;
  }

  Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();

    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: _onNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    // Do NOT request notification permission during startup; request lazily when scheduling
    // to avoid potential hangs on some devices before the first frame.
    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    // Pre-create an alarm-style channel. Attempt to use a custom alarm sound
    // if present at android/app/src/main/res/raw/alarm.(wav|mp3|ogg). If not,
    // fall back to default sound without failing app startup.
    final androidChannelImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidChannelImpl != null) {
      try {
        await androidChannelImpl.createNotificationChannel(
          const AndroidNotificationChannel(
            'todos_alarm',
            'To-Do Alarms',
            description: 'Alarms for scheduled to-do reminders',
            importance: Importance.max,
            playSound: true,
            sound: RawResourceAndroidNotificationSound('alarm'),
            enableVibration: true,
          ),
        );
      } catch (_) {
        // If custom sound resource is missing, create channel with default sound.
        await androidChannelImpl.createNotificationChannel(
          const AndroidNotificationChannel(
            'todos_alarm',
            'To-Do Alarms',
            description: 'Alarms for scheduled to-do reminders',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
      }
    }
  }

  Future<bool> ensureNotificationsEnabled() async {
    // Try to request on Android 13+
    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    try {
      await (androidImpl as dynamic)?.requestNotificationsPermission();
    } catch (_) {}
    // On some plugin versions, there is no API to query enablement status.
    // Assume true after requesting to avoid blocking scheduling.
    return true;
  }

  Future<int> scheduleNotification({
    required String title,
    required String body,
    required DateTime when,
  }) async {
    // Generate a collision-resistant 32-bit notification id
    final id = _genId();
    final tzDate = tz.TZDateTime.from(when, tz.local);
    Future<void> scheduleExact() async {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tzDate,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'todos_alarm',
            'To-Do Alarms',
            channelDescription: 'Alarms for scheduled to-do reminders',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.alarm,
            fullScreenIntent: true,
            ongoing: true,
            autoCancel: false,
            ticker: 'To-Do Alarm',
            // Use alarm audio attributes; if custom sound not available, the channel
            // default will be used.
            audioAttributesUsage: AudioAttributesUsage.alarm,
            actions: const [
              AndroidNotificationAction(
                'STOP_ALARM',
                'Close Alarm',
                showsUserInterface: true,
                cancelNotification: true,
              ),
            ],
          ),
          iOS: const DarwinNotificationDetails(
            interruptionLevel: InterruptionLevel.critical,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        // one-off schedule; avoid repeating components
        matchDateTimeComponents: null,
      );
    }
    // Try exact schedule first; on any failure, attempt inexact fallback
    try {
      await scheduleExact();
    } on PlatformException catch (e) {
      // For Android 12+, try to request exact alarms permission when needed
      if (e.code == 'exact_alarms_not_permitted') {
        final androidImpl = _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        try {
          await (androidImpl as dynamic)?.requestExactAlarmsPermission();
        } catch (_) {}
        try {
          await scheduleExact();
        } catch (_) {
          // fall through to fallback below
        }
      }
      // Fallback to inexact scheduling
      try {
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          tzDate,
          NotificationDetails(
            android: AndroidNotificationDetails(
              'todos_alarm',
              'To-Do Alarms',
              channelDescription: 'Alarms for scheduled to-do reminders',
              importance: Importance.max,
              priority: Priority.high,
              category: AndroidNotificationCategory.alarm,
              fullScreenIntent: true,
              ongoing: true,
              autoCancel: false,
              ticker: 'To-Do Alarm',
              audioAttributesUsage: AudioAttributesUsage.alarm,
              actions: const [
                AndroidNotificationAction(
                  'STOP_ALARM',
                  'Close Alarm',
                  showsUserInterface: true,
                  cancelNotification: true,
                ),
              ],
            ),
            iOS: const DarwinNotificationDetails(
              interruptionLevel: InterruptionLevel.critical,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: null,
        );
      } catch (_) {
        // If even fallback fails, let the caller decide via their own try/catch
        rethrow;
      }
    }
    // Also schedule native foreground service to loop sound at the same time.
    try {
      await _ch.invokeMethod('scheduleAlarmService', {
        'epochMillis': when.millisecondsSinceEpoch,
        'requestCode': id,
        'title': title,
        'body': body,
      });
    } catch (_) {
      // Ignore failures from the native alarm service; local notification already scheduled
    }
    return id;
  }

  Future<void> cancel(int id) async {
    await _plugin.cancel(id);
    try {
      await _ch.invokeMethod('cancelAlarmService', {'requestCode': id});
    } catch (_) {}
  }

  void _onNotificationResponse(NotificationResponse response) {
    // When user taps 'Close Alarm', also stop the foreground service.
    if (response.actionId == 'STOP_ALARM') {
      try {
        _ch.invokeMethod('stopAlarmServiceNow');
      } catch (_) {}
    }
  }
}
