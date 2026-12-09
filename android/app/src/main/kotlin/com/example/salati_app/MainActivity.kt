package com.example.salati_app

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.salati_app/athan_native"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureLockScreenDisplay()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN && AthanService.isPlaying) {
            AthanService.stopIfRunning(this)
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    private fun configureLockScreenDisplay() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            km?.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "schedulePrayer" -> {
                    val id = call.argument<Int>("id") ?: 0
                    val prayerName = call.argument<String>("prayerName") ?: ""
                    val timeMillis = (call.argument<Number>("timeMillis"))?.toLong() ?: 0L
                    val voiceName = call.argument<String>("voiceName") ?: "athan_makkah"
                    val athanMode = call.argument<String>("athanMode") ?: "أذان كامل"
                    val vibration = call.argument<Boolean>("vibration") ?: true
                    val volume = (call.argument<Number>("volume"))?.toDouble() ?: 1.0
                    val autoSilentMinutes = call.argument<Int>("autoSilentMinutes") ?: 0
                    val iqamaMinutes = call.argument<Int>("iqamaMinutes") ?: 0
                    val stopWithVolumeButtons = call.argument<Boolean>("stopWithVolumeButtons") ?: true
                    val stopWithShake = call.argument<Boolean>("stopWithShake") ?: false

                    scheduleAlarmClock(
                        id, prayerName, timeMillis, voiceName, athanMode,
                        vibration, volume, autoSilentMinutes, iqamaMinutes,
                        stopWithVolumeButtons, stopWithShake
                    )
                    saveAlarmToPreferences(
                        id, prayerName, timeMillis, voiceName, athanMode,
                        vibration, volume, autoSilentMinutes, iqamaMinutes,
                        stopWithVolumeButtons, stopWithShake
                    )
                    result.success(true)
                }
                "startInstantAthan" -> {
                    val prayerName = call.argument<String>("prayerName") ?: "تجربة الأذان"
                    val voiceName = call.argument<String>("voiceName") ?: "athan_makkah"
                    val athanMode = call.argument<String>("athanMode") ?: "أذان كامل"
                    val vibration = call.argument<Boolean>("vibration") ?: true
                    val volume = (call.argument<Number>("volume"))?.toDouble() ?: 1.0
                    val stopWithVolumeButtons = call.argument<Boolean>("stopWithVolumeButtons") ?: true
                    val stopWithShake = call.argument<Boolean>("stopWithShake") ?: false

                    val serviceIntent = Intent(this, AthanService::class.java).apply {
                        action = "START"
                        putExtra("prayerName", prayerName)
                        putExtra("voiceName", voiceName)
                        putExtra("athanMode", athanMode)
                        putExtra("vibration", vibration)
                        putExtra("volume", volume)
                        putExtra("stopWithVolumeButtons", stopWithVolumeButtons)
                        putExtra("stopWithShake", stopWithShake)
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(serviceIntent)
                    } else {
                        startService(serviceIntent)
                    }

                    val alertIntent = Intent(this, AthanAlertActivity::class.java).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                        putExtra("prayerName", prayerName)
                        putExtra("voiceName", voiceName)
                        putExtra("athanMode", athanMode)
                    }
                    startActivity(alertIntent)
                    result.success(true)
                }
                "testAthan" -> {
                    val delaySeconds = call.argument<Int>("delaySeconds") ?: 5
                    val voiceName = call.argument<String>("voiceName") ?: "athan_makkah"
                    val athanMode = call.argument<String>("athanMode") ?: "أذان كامل"
                    val vibration = call.argument<Boolean>("vibration") ?: true
                    val volume = (call.argument<Number>("volume"))?.toDouble() ?: 1.0
                    val stopWithVolumeButtons = call.argument<Boolean>("stopWithVolumeButtons") ?: true
                    val stopWithShake = call.argument<Boolean>("stopWithShake") ?: false

                    val triggerMillis = System.currentTimeMillis() + (delaySeconds * 1000L)
                    scheduleAlarmClock(
                        9999, "تجربة الأذان", triggerMillis, voiceName, athanMode,
                        vibration, volume, 0, 0, stopWithVolumeButtons, stopWithShake
                    )
                    result.success(true)
                }
                "checkDndPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(nm.isNotificationPolicyAccessGranted)
                    } else {
                        result.success(true)
                    }
                }
                "requestDndPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ERROR", e.message, null)
                        }
                    } else {
                        result.success(true)
                    }
                }
                "restoreRingerMode" -> {
                    try {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val prefs = getSharedPreferences("salati_dnd_prefs", Context.MODE_PRIVATE)
                        val prev = prefs.getInt("saved_previous_ringer_mode", AudioManager.RINGER_MODE_NORMAL)
                        am.ringerMode = prev
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.message, null)
                    }
                }
                "stopAthan" -> {
                    AthanService.stopIfRunning(this)
                    result.success(true)
                }
                "cancelAllAlarms" -> {
                    cancelAllAlarms()
                    clearSavedAlarms()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun scheduleAlarmClock(
        id: Int,
        prayerName: String,
        timeMillis: Long,
        voiceName: String,
        athanMode: String,
        vibration: Boolean,
        volume: Double,
        autoSilentMinutes: Int,
        iqamaMinutes: Int,
        stopWithVolumeButtons: Boolean,
        stopWithShake: Boolean
    ) {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return

        val intent = Intent(this, AthanAlarmReceiver::class.java).apply {
            action = "com.example.salati_app.ACTION_PRAYER_ATHAN"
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

        val pendingIntent = PendingIntent.getBroadcast(this, id, intent, flags)

        val showIntent = Intent(this, AthanAlertActivity::class.java).apply {
            putExtra("prayerName", prayerName)
        }
        val showPendingIntent = PendingIntent.getActivity(this, id, showIntent, flags)

        val alarmClockInfo = AlarmManager.AlarmClockInfo(timeMillis, showPendingIntent)
        alarmManager.setAlarmClock(alarmClockInfo, pendingIntent)
    }

    private fun saveAlarmToPreferences(
        id: Int,
        prayerName: String,
        timeMillis: Long,
        voiceName: String,
        athanMode: String,
        vibration: Boolean,
        volume: Double,
        autoSilentMinutes: Int,
        iqamaMinutes: Int,
        stopWithVolumeButtons: Boolean,
        stopWithShake: Boolean
    ) {
        try {
            val prefs = getSharedPreferences("salati_native_alarms", Context.MODE_PRIVATE)
            val jsonString = prefs.getString("scheduled_alarms_json", "[]") ?: "[]"
            val jsonArray = JSONArray(jsonString)

            val newArray = JSONArray()
            for (i in 0 until jsonArray.length()) {
                val item = jsonArray.getJSONObject(i)
                if (item.optInt("id", -1) != id) {
                    newArray.put(item)
                }
            }

            val newObj = JSONObject().apply {
                put("id", id)
                put("prayerName", prayerName)
                put("timeMillis", timeMillis)
                put("voiceName", voiceName)
                put("athanMode", athanMode)
                put("vibration", vibration)
                put("volume", volume)
                put("autoSilentMinutes", autoSilentMinutes)
                put("iqamaMinutes", iqamaMinutes)
                put("stopWithVolumeButtons", stopWithVolumeButtons)
                put("stopWithShake", stopWithShake)
            }
            newArray.put(newObj)

            prefs.edit().putString("scheduled_alarms_json", newArray.toString()).apply()
        } catch (_: Exception) {}
    }

    private fun clearSavedAlarms() {
        try {
            val prefs = getSharedPreferences("salati_native_alarms", Context.MODE_PRIVATE)
            prefs.edit().remove("scheduled_alarms_json").apply()
        } catch (_: Exception) {}
    }

    private fun cancelAllAlarms() {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_NO_CREATE
        }

        val idsToCancel = (1..250).toList() + listOf(9999)
        for (id in idsToCancel) {
            // مطابقة الـ action الصحيح تماماً لإلغاء المنبهات المجدولة فعلياً من النظام
            val prayerIntent = Intent(this, AthanAlarmReceiver::class.java).apply {
                action = "com.example.salati_app.ACTION_PRAYER_ATHAN"
            }
            val pi = PendingIntent.getBroadcast(this, id, prayerIntent, flags)
            if (pi != null) {
                alarmManager.cancel(pi)
                pi.cancel()
            }

            // إلغاء أي منبهات قديمة بدون action كاحتياط
            val legacyIntent = Intent(this, AthanAlarmReceiver::class.java)
            val legacyPi = PendingIntent.getBroadcast(this, id, legacyIntent, flags)
            if (legacyPi != null) {
                alarmManager.cancel(legacyPi)
                legacyPi.cancel()
            }

            // إلغاء مؤقت الإقامة المقابل أيضاً
            val iqamaIntent = Intent(this, AthanAlarmReceiver::class.java).apply {
                action = "com.example.salati_app.ACTION_IQAMA_ALERT"
            }
            val iqamaPi = PendingIntent.getBroadcast(this, 777000 + id, iqamaIntent, flags)
            if (iqamaPi != null) {
                alarmManager.cancel(iqamaPi)
                iqamaPi.cancel()
            }
        }
    }
}
