package com.example.salati_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

/**
 * ويدجت 1: صلاتي — الصلاة القادمة (مصغّر)
 * شريط مصغّر افتراضياً 4×1 قابل للتصغير لـ 2×2 أو التوسيع لـ 4×2.
 */
class SalatiWidgetProvider : AppWidgetProvider() {

    private enum class CompactWidgetMode {
        STRIP,   // ارتفاع < 95dp (شريط صف واحد 4×1 أو 3×1)
        COMPACT, // عرض < 200dp وارتفاع >= 95dp (مربع 2×2)
        MEDIUM   // عرض >= 200dp وارتفاع >= 95dp (مستطيل 4×2)
    }

    companion object {
        const val PREFS_NAME = "salati_widget_prefs"
        const val KEY_PRAYERS_JSON = "prayers_json"
        const val KEY_LOCATION_LABEL = "location_label"
        const val KEY_HIJRI_DATE = "hijri_date"
        const val ACTION_WIDGET_REFRESH = "com.example.salati_app.ACTION_WIDGET_REFRESH"
        private const val WIDGET_ALARM_REQUEST_CODE = 88991

        fun saveWidgetDataAndRefresh(
            context: Context,
            locationLabel: String,
            hijriDate: String,
            prayersJson: String
        ) {
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                prefs.edit()
                    .putString(KEY_LOCATION_LABEL, locationLabel)
                    .putString(KEY_HIJRI_DATE, hijriDate)
                    .putString(KEY_PRAYERS_JSON, prayersJson)
                    .apply()
            } catch (_: Exception) {}

            updateAllWidgets(context)
            SalatiFullPrayersWidgetProvider.updateAllWidgets(context)
        }

        fun updateAllWidgets(context: Context) {
            try {
                val appWidgetManager = AppWidgetManager.getInstance(context)
                val componentName = ComponentName(context, SalatiWidgetProvider::class.java)
                val appWidgetIds = appWidgetManager.getAppWidgetIds(componentName)
                if (appWidgetIds.isEmpty()) return

                for (appWidgetId in appWidgetIds) {
                    val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
                    updateAppWidget(context, appWidgetManager, appWidgetId, options)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        private fun resolveMode(options: Bundle?): CompactWidgetMode {
            val rawWidth = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
            val rawHeight = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0) ?: 0

            // الافتراضي شريط مصغّر 4×1 (لا يشغل مساحة)
            val widthDp = if (rawWidth > 0) rawWidth else 250
            val heightDp = if (rawHeight > 0) rawHeight else 60

            return when {
                heightDp < 95 -> CompactWidgetMode.STRIP
                widthDp < 200 -> CompactWidgetMode.COMPACT
                else -> CompactWidgetMode.MEDIUM
            }
        }

        private fun layoutForMode(mode: CompactWidgetMode): Int {
            return when (mode) {
                CompactWidgetMode.STRIP -> R.layout.salati_widget_strip
                CompactWidgetMode.COMPACT -> R.layout.salati_widget_compact
                CompactWidgetMode.MEDIUM -> R.layout.salati_widget
            }
        }

        private fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            options: Bundle?
        ) {
            val mode = resolveMode(options)
            val views = RemoteViews(context.packageName, layoutForMode(mode))

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val launchPendingIntent = PendingIntent.getActivity(context, 88990, launchIntent, piFlags)
            views.setOnClickPendingIntent(R.id.widget_root, launchPendingIntent)

            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val locationLabel = prefs.getString(KEY_LOCATION_LABEL, "عمّان، الأردن") ?: "عمّان، الأردن"
            val fallbackHijri = prefs.getString(KEY_HIJRI_DATE, "") ?: ""
            val prayersJson = prefs.getString(KEY_PRAYERS_JSON, "[]") ?: "[]"

            val now = System.currentTimeMillis()
            var nextPrayer: JSONObject? = null
            var nextTimeMillis = Long.MAX_VALUE

            try {
                val arr = JSONArray(prayersJson)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    val t = obj.optLong("timeMillis", 0L)
                    if (t > now && t < nextTimeMillis) {
                        nextTimeMillis = t
                        nextPrayer = obj
                    }
                }
            } catch (_: Exception) {}

            if (mode == CompactWidgetMode.MEDIUM) {
                val displayHijri = nextPrayer?.optString("hijriDate", "")?.takeIf { it.isNotEmpty() }
                    ?: fallbackHijri
                val metaText = if (displayHijri.isNotEmpty()) {
                    "$locationLabel • $displayHijri"
                } else {
                    locationLabel
                }
                views.setTextViewText(R.id.widget_meta_info, metaText)
            }

            if (nextPrayer != null) {
                val prayerName = nextPrayer.optString("name", "الصلاة")
                val displayTime = nextPrayer.optString("displayTime", "--:--")
                val remainingMs = (nextTimeMillis - now).coerceAtLeast(1000L)
                val baseSubtitle = if (prayerName == "الشروق") "الوقت القادم" else "الصلاة القادمة"

                views.setTextViewText(
                    R.id.widget_subtitle,
                    if (mode == CompactWidgetMode.COMPACT) "🕌 $baseSubtitle" else baseSubtitle
                )
                views.setTextViewText(R.id.widget_prayer_name, prayerName)
                views.setTextViewText(R.id.widget_prayer_time, displayTime)

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    val baseElapsed = SystemClock.elapsedRealtime() + remainingMs
                    val prefixText = if (mode == CompactWidgetMode.MEDIUM) "⏳ متبقي " else "⏳ "
                    views.setTextViewText(R.id.widget_remaining_prefix, prefixText)
                    views.setViewVisibility(R.id.widget_remaining_prefix, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_countdown, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_status_text, View.GONE)
                    views.setChronometer(R.id.widget_countdown, baseElapsed, "%s", true)
                    views.setChronometerCountDown(R.id.widget_countdown, true)
                } else {
                    val totalMins = (remainingMs / 60000L).toInt()
                    val h = totalMins / 60
                    val m = totalMins % 60
                    val text = if (mode == CompactWidgetMode.MEDIUM) {
                        if (h > 0) "⏳ متبقي $h ساعة و $m دقيقة" else "⏳ متبقي $m دقيقة"
                    } else {
                        if (h > 0) "⏳ ${h}س ${m}د" else "⏳ ${m}د"
                    }
                    views.setViewVisibility(R.id.widget_remaining_prefix, View.GONE)
                    views.setViewVisibility(R.id.widget_countdown, View.GONE)
                    views.setViewVisibility(R.id.widget_status_text, View.VISIBLE)
                    views.setTextViewText(R.id.widget_status_text, text)
                }

                scheduleNextWidgetTransition(context, nextTimeMillis + 1500L)
            } else {
                views.setTextViewText(
                    R.id.widget_subtitle,
                    if (mode == CompactWidgetMode.COMPACT) "🕌 صلاتي" else "مواقيت الصلاة"
                )
                views.setTextViewText(R.id.widget_prayer_name, "صلاتي")
                views.setTextViewText(R.id.widget_prayer_time, "--:--")
                views.setViewVisibility(R.id.widget_remaining_prefix, View.GONE)
                views.setViewVisibility(R.id.widget_countdown, View.GONE)
                views.setViewVisibility(R.id.widget_status_text, View.VISIBLE)
                views.setTextViewText(
                    R.id.widget_status_text,
                    if (mode == CompactWidgetMode.MEDIUM) "اضغط هنا لتحديث المواقيت" else "افتح التطبيق"
                )
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        fun scheduleNextWidgetTransition(context: Context, triggerAtMillis: Long) {
            try {
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                val intent = Intent(context, AthanAlarmReceiver::class.java).apply {
                    action = ACTION_WIDGET_REFRESH
                }
                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                val pi = PendingIntent.getBroadcast(context, WIDGET_ALARM_REQUEST_CODE, intent, flags)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC, triggerAtMillis, pi)
                } else {
                    alarmManager.set(AlarmManager.RTC, triggerAtMillis, pi)
                }
            } catch (_: Exception) {}
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            updateAppWidget(context, appWidgetManager, appWidgetId, options)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateAppWidget(context, appWidgetManager, appWidgetId, newOptions)
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        updateAllWidgets(context)
    }
}
