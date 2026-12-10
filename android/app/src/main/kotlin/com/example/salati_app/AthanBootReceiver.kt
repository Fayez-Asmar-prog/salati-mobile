package com.example.salati_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray

class AthanBootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == "android.intent.action.MY_PACKAGE_REPLACED" ||
            action == "android.intent.action.QUICKBOOT_POWERON" ||
            action == "com.htc.intent.action.QUICKBOOT_POWERON"
        ) {
            restoreAlarms(context)
            SalatiWidgetProvider.updateAllWidgets(context)
            SalatiFullPrayersWidgetProvider.updateAllWidgets(context)
            SalatiDhikrWidgetProvider.updateAllWidgets(context, advance = false)
            OngoingPrayerNotificationHelper.refresh(context)
        }
    }

    private fun restoreAlarms(context: Context) {
        try {
            val prefs = context.getSharedPreferences("salati_native_alarms", Context.MODE_PRIVATE)
            val jsonString = prefs.getString("scheduled_alarms_json", null) ?: return
            val jsonArray = JSONArray(jsonString)
            val now = System.currentTimeMillis()

            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return

            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                val timeMillis = obj.optLong("timeMillis", 0L)
                if (timeMillis > now) {
                    val id = obj.optInt("id", 0)
                    val prayerName = obj.optString("prayerName", "الصلاة")
                    val voiceName = obj.optString("voiceName", "athan_makkah")
                    val athanMode = obj.optString("athanMode", "أذان كامل")
                    val vibration = obj.optBoolean("vibration", true)
                    val volume = obj.optDouble("volume", 1.0)
                    val autoSilentMinutes = obj.optInt("autoSilentMinutes", 0)
                    val iqamaMinutes = obj.optInt("iqamaMinutes", 0)
                    val stopWithVolumeButtons = obj.optBoolean("stopWithVolumeButtons", true)
                    val stopWithShake = obj.optBoolean("stopWithShake", false)

                    val alarmIntent = Intent(context, AthanAlarmReceiver::class.java).apply {
                        this.action = "com.example.salati_app.ACTION_PRAYER_ATHAN"
                        putExtra("id", id)
                        putExtra("prayerName", prayerName)
                        putExtra("timeMillis", timeMillis)
                        putExtra("voiceName", voiceName)
                        putExtra("athanMode", athanMode)
                        putExtra("vibration", vibration)
                        putExtra("volume", volume)
                        putExtra("autoSilentMinutes", autoSilentMinutes)
                        putExtra("iqamaMinutes", iqamaMinutes)
                        putExtra("stopWithVolumeButtons", stopWithVolumeButtons)
                        putExtra("stopWithShake", stopWithShake)
                    }

                    val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    } else {
                        PendingIntent.FLAG_UPDATE_CURRENT
                    }

                    val pendingIntent = PendingIntent.getBroadcast(context, id, alarmIntent, flags)

                    val showIntent = Intent(context, AthanAlertActivity::class.java).apply {
                        putExtra("prayerName", prayerName)
                    }
                    val showPendingIntent = PendingIntent.getActivity(context, id, showIntent, flags)

                    val alarmClockInfo = AlarmManager.AlarmClockInfo(timeMillis, showPendingIntent)
                    alarmManager.setAlarmClock(alarmClockInfo, pendingIntent)
                }
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
