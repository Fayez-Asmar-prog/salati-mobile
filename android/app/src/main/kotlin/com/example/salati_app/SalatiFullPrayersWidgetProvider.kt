package com.example.salati_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * ويدجت 2: صلاتي — جدول الصلوات الخمس
 * يعرض دائماً المدينة والتاريخ الهجري والصلاة القادمة مع العدّ التنازلي الحي
 * وجدول الصلوات الخمس اليومية كاملة مع تمييز الصلاة القادمة باللون الذهبي
 * بشكل ثابت ومتطابق 100% على Samsung و HONOR و Xiaomi.
 */
class SalatiFullPrayersWidgetProvider : AppWidgetProvider() {

    private data class DailyPrayerRowIds(
        val prayerName: String,
        val rowId: Int,
        val labelId: Int,
        val timeId: Int
    )

    companion object {
        private val DAILY_PRAYER_ROWS = listOf(
            DailyPrayerRowIds("الفجر", R.id.row_fajr, R.id.label_fajr, R.id.time_fajr),
            DailyPrayerRowIds("الظهر", R.id.row_dhuhr, R.id.label_dhuhr, R.id.time_dhuhr),
            DailyPrayerRowIds("العصر", R.id.row_asr, R.id.label_asr, R.id.time_asr),
            DailyPrayerRowIds("المغرب", R.id.row_maghrib, R.id.label_maghrib, R.id.time_maghrib),
            DailyPrayerRowIds("العشاء", R.id.row_isha, R.id.label_isha, R.id.time_isha)
        )

        fun updateAllWidgets(context: Context) {
            try {
                val appWidgetManager = AppWidgetManager.getInstance(context)
                val componentName = ComponentName(context, SalatiFullPrayersWidgetProvider::class.java)
                val appWidgetIds = appWidgetManager.getAppWidgetIds(componentName)
                if (appWidgetIds.isEmpty()) return

                for (appWidgetId in appWidgetIds) {
                    updateAppWidget(context, appWidgetManager, appWidgetId)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        private fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.salati_widget_tall)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val launchPendingIntent = PendingIntent.getActivity(context, 88994, launchIntent, piFlags)
            views.setOnClickPendingIntent(R.id.widget_root, launchPendingIntent)

            val prefs = context.getSharedPreferences(SalatiWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE)
            val locationLabel = prefs.getString(SalatiWidgetProvider.KEY_LOCATION_LABEL, "عمّان، الأردن")
                ?: "عمّان، الأردن"
            val fallbackHijri = prefs.getString(SalatiWidgetProvider.KEY_HIJRI_DATE, "") ?: ""
            val prayersJson = prefs.getString(SalatiWidgetProvider.KEY_PRAYERS_JSON, "[]") ?: "[]"

            val now = System.currentTimeMillis()
            val allEntries = mutableListOf<JSONObject>()
            var nextPrayer: JSONObject? = null
            var nextTimeMillis = Long.MAX_VALUE

            try {
                val arr = JSONArray(prayersJson)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    allEntries.add(obj)
                    val t = obj.optLong("timeMillis", 0L)
                    if (t > now && t < nextTimeMillis) {
                        nextTimeMillis = t
                        nextPrayer = obj
                    }
                }
            } catch (_: Exception) {}

            val displayHijri = nextPrayer?.optString("hijriDate", "")?.takeIf { it.isNotEmpty() }
                ?: fallbackHijri
            val metaText = if (displayHijri.isNotEmpty()) {
                "$locationLabel • $displayHijri"
            } else {
                locationLabel
            }
            views.setTextViewText(R.id.widget_meta_info, metaText)

            if (nextPrayer != null) {
                val prayerName = nextPrayer.optString("name", "الصلاة")
                val displayTime = nextPrayer.optString("displayTime", "--:--")
                val remainingMs = (nextTimeMillis - now).coerceAtLeast(1000L)

                views.setTextViewText(
                    R.id.widget_subtitle,
                    if (prayerName == "الشروق") "الوقت القادم" else "الصلاة القادمة"
                )
                views.setTextViewText(R.id.widget_prayer_name, prayerName)
                views.setTextViewText(R.id.widget_prayer_time, displayTime)

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    val baseElapsed = SystemClock.elapsedRealtime() + remainingMs
                    views.setTextViewText(R.id.widget_remaining_prefix, "⏳ متبقي ")
                    views.setViewVisibility(R.id.widget_remaining_prefix, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_countdown, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_status_text, View.GONE)
                    views.setChronometer(R.id.widget_countdown, baseElapsed, "%s", true)
                    views.setChronometerCountDown(R.id.widget_countdown, true)
                } else {
                    val totalMins = (remainingMs / 60000L).toInt()
                    val h = totalMins / 60
                    val m = totalMins % 60
                    val text = if (h > 0) "⏳ متبقي $h ساعة و $m دقيقة" else "⏳ متبقي $m دقيقة"
                    views.setViewVisibility(R.id.widget_remaining_prefix, View.GONE)
                    views.setViewVisibility(R.id.widget_countdown, View.GONE)
                    views.setViewVisibility(R.id.widget_status_text, View.VISIBLE)
                    views.setTextViewText(R.id.widget_status_text, text)
                }

                SalatiWidgetProvider.scheduleNextWidgetTransition(context, nextTimeMillis + 1500L)
            } else {
                views.setTextViewText(R.id.widget_subtitle, "مواقيت الصلاة")
                views.setTextViewText(R.id.widget_prayer_name, "صلاتي")
                views.setTextViewText(R.id.widget_prayer_time, "--:--")
                views.setViewVisibility(R.id.widget_remaining_prefix, View.GONE)
                views.setViewVisibility(R.id.widget_countdown, View.GONE)
                views.setViewVisibility(R.id.widget_status_text, View.VISIBLE)
                views.setTextViewText(R.id.widget_status_text, "اضغط هنا لتحديث المواقيت")
            }

            populateDailyPrayersTable(views, allEntries, nextPrayer, now)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private fun populateDailyPrayersTable(
            views: RemoteViews,
            allEntries: List<JSONObject>,
            nextPrayer: JSONObject?,
            nowMillis: Long
        ) {
            val dayFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val todayKey = dayFmt.format(Date(nowMillis))
            val targetDayKey = nextPrayer?.optString("dayKey", "")?.takeIf { it.isNotEmpty() }
                ?: nextPrayer?.optLong("timeMillis", 0L)?.takeIf { it > 0L }?.let { dayFmt.format(Date(it)) }
                ?: todayKey

            val dayMap = mutableMapOf<String, String>()
            for (obj in allEntries) {
                val entryDayKey = obj.optString("dayKey", "").ifEmpty {
                    val t = obj.optLong("timeMillis", 0L)
                    if (t > 0L) dayFmt.format(Date(t)) else ""
                }
                if (entryDayKey == targetDayKey) {
                    val name = obj.optString("name", "")
                    val display = obj.optString("displayTime", "--:--")
                    if (name.isNotEmpty()) {
                        dayMap[name] = display
                    }
                }
            }

            if (dayMap.size < 5) {
                for (obj in allEntries) {
                    val name = obj.optString("name", "")
                    val display = obj.optString("displayTime", "--:--")
                    if (name.isNotEmpty() && !dayMap.containsKey(name)) {
                        dayMap[name] = display
                    }
                }
            }

            val rawNextName = nextPrayer?.optString("name", "") ?: ""
            val highlightedPrayerName = if (rawNextName == "الشروق") "الظهر" else rawNextName

            val goldColor = Color.parseColor("#FFFFD54F")
            val normalLabelColor = Color.parseColor("#E6FFFFFF")
            val normalTimeColor = Color.parseColor("#CCFFFFFF")

            for (row in DAILY_PRAYER_ROWS) {
                val isHighlighted = row.prayerName == highlightedPrayerName
                views.setTextViewText(row.labelId, row.prayerName)
                views.setTextViewText(row.timeId, dayMap[row.prayerName] ?: "--:--")
                views.setInt(
                    row.rowId,
                    "setBackgroundResource",
                    if (isHighlighted) R.drawable.salati_widget_row_active_bg else R.drawable.salati_widget_row_bg
                )
                views.setTextColor(row.labelId, if (isHighlighted) goldColor else normalLabelColor)
                views.setTextColor(row.timeId, if (isHighlighted) goldColor else normalTimeColor)
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        updateAllWidgets(context)
    }
}
