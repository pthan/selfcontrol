package com.example.selfcontrol

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "selfcontrol/alarm"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleAlarmService" -> {
                    val epochAny = call.argument<Number>("epochMillis")
                    val reqAny = call.argument<Number>("requestCode")
                    val title = call.argument<String>("title")
                    val body = call.argument<String>("body")
                    val epochMillis = epochAny?.toLong() ?: run { result.error("ARG", "epochMillis missing", null); return@setMethodCallHandler }
                    val requestCode = reqAny?.toInt() ?: run { result.error("ARG", "requestCode missing", null); return@setMethodCallHandler }
                    try {
                        scheduleAlarmService(epochMillis, requestCode, title, body)
                        result.success(true)
                    } catch (e: SecurityException) {
                        // Fallback to inexact when exact alarms are not permitted
                        scheduleAlarmServiceInexact(epochMillis, requestCode, title, body)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("NATIVE", e.message, null)
                    }
                }
                "cancelAlarmService" -> {
                    val reqAny = call.argument<Number>("requestCode")
                    val requestCode = reqAny?.toInt() ?: run { result.error("ARG", "requestCode missing", null); return@setMethodCallHandler }
                    try {
                        cancelAlarmService(requestCode)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("NATIVE", e.message, null)
                    }
                }
                "stopAlarmServiceNow" -> {
                    stopAlarmServiceNow()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun pendingIntentFor(requestCode: Int): PendingIntent {
        val intent = Intent(applicationContext, AlarmReceiver::class.java).apply {
            action = AlarmReceiver.ACTION_ALARM
        }
        val flags = (PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        return PendingIntent.getBroadcast(applicationContext, requestCode, intent, flags)
    }

    private fun pendingIntentFor(requestCode: Int, title: String?, body: String?): PendingIntent {
        val intent = Intent(applicationContext, AlarmReceiver::class.java).apply {
            action = AlarmReceiver.ACTION_ALARM
            putExtra("title", title)
            putExtra("body", body)
        }
        val flags = (PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        return PendingIntent.getBroadcast(applicationContext, requestCode, intent, flags)
    }

    private fun scheduleAlarmService(epochMillis: Long, requestCode: Int, title: String?, body: String?) {
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = pendingIntentFor(requestCode, title, body)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, epochMillis, pi)
        } else {
            @Suppress("DEPRECATION")
            am.setExact(AlarmManager.RTC_WAKEUP, epochMillis, pi)
        }
    }

    private fun scheduleAlarmServiceInexact(epochMillis: Long, requestCode: Int, title: String?, body: String?) {
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = pendingIntentFor(requestCode, title, body)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, epochMillis, pi)
        } else {
            @Suppress("DEPRECATION")
            am.set(AlarmManager.RTC_WAKEUP, epochMillis, pi)
        }
    }

    private fun cancelAlarmService(requestCode: Int) {
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = pendingIntentFor(requestCode)
        am.cancel(pi)
    }

    private fun stopAlarmServiceNow() {
        val intent = Intent(applicationContext, AlarmForegroundService::class.java).apply {
            action = AlarmForegroundService.ACTION_STOP
        }
        applicationContext.startService(intent)
    }
}
