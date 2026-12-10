package com.example.salati_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject

/**
 * مدير الإشعار الدائم بالعدّ التنازلي للصلاة القادمة باستخدام Chronometer النظام الأصلي
 * بأولوية IMPORTANCE_DEFAULT بدون صوت أو اهتزاز للظهور بوضوح على Samsung One UI و HONOR MagicOS
 * دون أي Timer بالخلفية (صفر استهلاك للبطارية).
 */
object OngoingPrayerNotificationHelper {
    private const val PREFS_NAME = "salati_widget_prefs"
    private const val KEY_ONGOING_ENABLED = "ongoing_countdown_enabled"
    private const val KEY_PRAYERS_JSON = "prayers_json"
    private const val KEY_LOCATION_LABEL = "location_label"
    private const val LEGACY_CHANNEL_ID = "salati_ongoing_countdown_channel_v1"
    private const val CHANNEL_ID = "salati_ongoing_countdown_channel_v2"
    private const val NOTIFICATION_ID = 77702
    private const val TRANSITION_REQUEST_CODE = 88992
    private const val DISMISS_REQUEST_CODE = 88997
    const val ACTION_ONGOING_DISMISSED = "com.example.salati_app.ACTION_ONGOING_DISMISSED"

    @Volatile
    private var lastDismissRefreshMs: Long = 0L

    fun handleDismissed(context: Context) {
        if (!isEnabled(context)) return
        val now = System.currentTimeMillis()
        if (now - lastDismissRefreshMs < 500L) return
        lastDismissRefreshMs = now
        refresh(context)
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putBoolean(KEY_ONGOING_ENABLED, enabled).apply()
        } catch (_: Exception) {}

        if (enabled) {
            refresh(context)
        } else {
            cancel(context)
        }
    }

    fun isEnabled(context: Context): Boolean {
        return try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.getBoolean(KEY_ONGOING_ENABLED, true)
        } catch (_: Exception) {
            false
        }
    }

    fun cancel(context: Context) {
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(NOTIFICATION_ID)
        } catch (_: Exception) {}

        try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, AthanAlarmReceiver::class.java).apply {
                action = SalatiWidgetProvider.ACTION_WIDGET_REFRESH
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_NO_CREATE
            }
            val pi = PendingIntent.getBroadcast(context, TRANSITION_REQUEST_CODE, intent, flags)
            if (pi != null) {
                alarmManager.cancel(pi)
                pi.cancel()
            }
        } catch (_: Exception) {}
    }

    fun refresh(context: Context) {
        if (!isEnabled(context)) {
            cancel(context)
            return
        }

        try {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val locationLabel = prefs.getString(KEY_LOCATION_LABEL, "عمّان، الأردن") ?: "عمّان، الأردن"
            val prayersJson = prefs.getString(KEY_PRAYERS_JSON, "[]") ?: "[]"

            val now = System.currentTimeMillis()
            var nextPrayer: JSONObject? = null
            var nextTimeMillis = Long.MAX_VALUE

            val arr = JSONArray(prayersJson)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                val t = obj.optLong("timeMillis", 0L)
                if (t > now && t < nextTimeMillis) {
                    nextTimeMillis = t
                    nextPrayer = obj
                }
            }

            if (nextPrayer == null) {
                cancel(context)
                return
            }

            val prayerName = nextPrayer.optString("name", "الصلاة")
            val displayTime = nextPrayer.optString("displayTime", "")

            ensureChannel(context)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val contentPi = PendingIntent.getActivity(context, 88993, launchIntent, piFlags)

            val deleteIntent = Intent(context, AthanAlarmReceiver::class.java).apply {
                action = ACTION_ONGOING_DISMISSED
            }
            val deletePendingIntent = PendingIntent.getBroadcast(
                context,
                DISMISS_REQUEST_CODE,
                deleteIntent,
                piFlags
            )

            val isSunrise = prayerName == "الشروق"
            val titlePrefix = if (isSunrise) "الوقت القادم" else "الصلاة القادمة"
            val title = if (displayTime.isNotEmpty()) {
                "$titlePrefix: $prayerName ($displayTime)"
            } else {
                "$titlePrefix: $prayerName"
            }
            val contentText = if (isSunrise) {
                "المتبقي حتى شروق الشمس • $locationLabel"
            } else {
                "المتبقي حتى أذان $prayerName • $locationLabel"
            }

            val builder = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_salati)
                .setContentTitle(title)
                .setContentText(contentText)
                .setOngoing(true)
                .setAutoCancel(false)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setWhen(nextTimeMillis)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setCategory(NotificationCompat.CATEGORY_STATUS)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setContentIntent(contentPi)
                .setDeleteIntent(deletePendingIntent)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                builder.setChronometerCountDown(true)
            }

            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.notify(NOTIFICATION_ID, builder.build())

            scheduleNextRefresh(context, nextTimeMillis + 1500L)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            try {
                if (nm.getNotificationChannel(LEGACY_CHANNEL_ID) != null) {
                    nm.deleteNotificationChannel(LEGACY_CHANNEL_ID)
                }
            } catch (_: Exception) {}

            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "العدّ التنازلي للصلاة القادمة",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "إشعار ثابت وواضح أعلى شريط الإشعارات يعرض الوقت المتبقي للصلاة القادمة بدون صوت أو اهتزاز"
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                nm.createNotificationChannel(channel)
            }
        }
    }

    private fun scheduleNextRefresh(context: Context, triggerAtMillis: Long) {
        try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, AthanAlarmReceiver::class.java).apply {
                action = SalatiWidgetProvider.ACTION_WIDGET_REFRESH
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pi = PendingIntent.getBroadcast(context, TRANSITION_REQUEST_CODE, intent, flags)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC, triggerAtMillis, pi)
            } else {
                alarmManager.set(AlarmManager.RTC, triggerAtMillis, pi)
            }
        } catch (_: Exception) {}
    }
}
