package com.example.selfcontrol

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

class AlarmForegroundService : Service() {
    private var player: MediaPlayer? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> startAlarm(intent)
            ACTION_STOP -> stopAlarm()
            else -> startAlarm(intent)
        }
        return START_STICKY
    }

    private fun startAlarm(startIntent: Intent?) {
        // Build foreground notification
        ensureChannel()
        val stopIntent = Intent(this, AlarmForegroundService::class.java).apply { action = ACTION_STOP }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val stopPi = PendingIntent.getService(this, 1001, stopIntent, piFlags)

        val title = startIntent?.getStringExtra("title") ?: "To-Do Alarm"
        val text = startIntent?.getStringExtra("body") ?: "Alarm is ringing"
        val notif: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .addAction(0, "Close Alarm", stopPi)
            .build()

        startForeground(FOREGROUND_ID, notif)

        // Start looping sound
        val resId = resources.getIdentifier("alarm", "raw", packageName)
        player?.release()
        player = if (resId != 0) {
            MediaPlayer.create(this, resId)
        } else {
            MediaPlayer().apply {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                setDataSource(this@AlarmForegroundService, uri)
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                prepare()
            }
        }
        player?.isLooping = true
        player?.start()
    }

    private fun stopAlarm() {
        player?.stop()
        player?.release()
        player = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                val ch = NotificationChannel(CHANNEL_ID, "To-Do Alarms", NotificationManager.IMPORTANCE_HIGH)
                nm.createNotificationChannel(ch)
            }
        }
    }

    companion object {
        const val CHANNEL_ID = "todos_alarm"
        const val FOREGROUND_ID = 424242
        const val ACTION_START = "com.example.selfcontrol.action.START_ALARM"
        const val ACTION_STOP = "com.example.selfcontrol.action.STOP_ALARM"
    }
}
