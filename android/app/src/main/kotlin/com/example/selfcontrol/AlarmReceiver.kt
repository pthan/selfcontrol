package com.example.selfcontrol

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_ALARM) {
            val serviceIntent = Intent(context, AlarmForegroundService::class.java).apply {
                action = AlarmForegroundService.ACTION_START
                // Forward title/body from the alarm intent if present
                putExtra("title", intent.getStringExtra("title"))
                putExtra("body", intent.getStringExtra("body"))
            }
            ContextCompat.startForegroundService(context, serviceIntent)
        }
    }

    companion object {
        const val ACTION_ALARM = "com.example.selfcontrol.ACTION_ALARM"
    }
}
