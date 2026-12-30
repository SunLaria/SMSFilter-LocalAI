package com.hebsmsfilter.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Notification
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/** מתריע על SMS חשוד. לא קורא הודעות ישנות, לא שומר ולא שולח כלום. */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        val text = parts.joinToString("") { it.messageBody.orEmpty() }
        if (ModelStore.load(context)?.isSpam(text) != true) return

        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "הודעות חשודות", NotificationManager.IMPORTANCE_HIGH),
        )
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val sender = parts.firstOrNull()?.originatingAddress.orEmpty()
        manager.notify(
            text.hashCode(),
            Notification.Builder(context, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_dialog_alert)
                .setContentTitle("הודעה חשודה מ-$sender")
                .setContentText("נראית כמו ספאם או הונאה. לא ללחוץ על קישורים.")
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }

    companion object { const val CHANNEL = "spam" }
}
