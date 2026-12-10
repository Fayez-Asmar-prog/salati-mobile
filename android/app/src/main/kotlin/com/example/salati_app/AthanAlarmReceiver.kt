package com.example.salati_app

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat

class AthanAlarmReceiver : BroadcastReceiver() {

    companion object {
        const val IQAMA_CHANNEL_ID = "salati_iqama_channel"
        const val SILENT_RESTORE_CHANNEL_ID = "salati_silent_restore_channel"
        private var wakeLock: PowerManager.WakeLock? = null
        private var iqamaPlayer: MediaPlayer? = null
        private var lastTriggeredKey: String = ""
        private var lastTriggeredAtMs: Long = 0L

        fun acquireWakeLock(context: Context) {
            try {
                val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
                if (wakeLock == null) {
                    wakeLock = pm.newWakeLock(
                        PowerManager.PARTIAL_WAKE_LOCK,
                        "salati:alarm_receiver_wakelock"
                    ).apply {
                        setReferenceCounted(false)
                    }
                }
                wakeLock?.acquire(45 * 1000L)

                // إضاءة الشاشة فور إطلاق المنبه حتى لو كان الهاتف مقفلاً ومطفأ
                @Suppress("DEPRECATION")
                val screenLock = pm.newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP or PowerManager.ON_AFTER_RELEASE,
                    "salati:receiver_screen_wake"
                )
                screenLock.acquire(15 * 1000L)
            } catch (_: Exception) {}
        }

        fun releaseWakeLock() {
            try {
                if (wakeLock?.isHeld == true) {
                    wakeLock?.release()
                }
            } catch (_: Exception) {}
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return

        // 1. إيقاف الأذان
        if (action == "com.example.salati_app.ACTION_STOP_ATHAN") {
            AthanService.stopIfRunning(context)
            try {
                iqamaPlayer?.let { mp ->
                    if (mp.isPlaying) mp.stop()
                    mp.release()
                }
            } catch (_: Exception) {}
            iqamaPlayer = null
            return
        }

        // 2. استعادة الوضع العام (إلغاء الصامت التلقائي)
        if (action == "com.example.salati_app.ACTION_RESTORE_RINGER") {
            val prayerName = intent.getStringExtra("prayerName") ?: "الصلاة"
            restoreRingerMode(context, prayerName)
            return
        }

        // 3. تنبيه وقت الإقامة
        if (action == "com.example.salati_app.ACTION_IQAMA_ALERT") {
            val prayerName = intent.getStringExtra("prayerName") ?: "الصلاة"
            triggerIqamaAlert(context, prayerName)
            return
        }

        // 3.5 تحديث ويدجتات الشاشة الرئيسية الثلاثة والإشعار الثابت تلقائياً عند تغيّر الصلاة
        if (action == SalatiWidgetProvider.ACTION_WIDGET_REFRESH) {
            SalatiWidgetProvider.updateAllWidgets(context)
            SalatiFullPrayersWidgetProvider.updateAllWidgets(context)
            SalatiDhikrWidgetProvider.updateAllWidgets(context, advance = true)
            OngoingPrayerNotificationHelper.refresh(context)
            return
        }

        // 3.6 استعادة الإشعار الثابت بصمت إذا تم مسحه عبر زر "مسح الكل" على أندرويد 14+
        if (action == OngoingPrayerNotificationHelper.ACTION_ONGOING_DISMISSED) {
            OngoingPrayerNotificationHelper.handleDismissed(context)
            return
        }

        // 4. إطلاق أذان الصلاة
        if (action == "com.example.salati_app.ACTION_PRAYER_ATHAN") {
            val id = intent.getIntExtra("id", 0)
            val prayerTimeMillis = intent.getLongExtra("timeMillis", 0L)
            val triggerKey = "${id}_$prayerTimeMillis"
            val nowMs = System.currentTimeMillis()
            if (triggerKey == lastTriggeredKey && (nowMs - lastTriggeredAtMs) < 15000L) {
                return
            }
            lastTriggeredKey = triggerKey
            lastTriggeredAtMs = nowMs

            acquireWakeLock(context)

            val prayerName = intent.getStringExtra("prayerName") ?: "الصلاة"
            val voiceName = intent.getStringExtra("voiceName") ?: "athan_makkah"
            val athanMode = intent.getStringExtra("athanMode") ?: "أذان كامل"
            val vibration = intent.getBooleanExtra("vibration", true)
            val volume = intent.getDoubleExtra("volume", 1.0)
            val autoSilentMinutes = intent.getIntExtra("autoSilentMinutes", 0)
            val iqamaMinutes = intent.getIntExtra("iqamaMinutes", 0)
            val stopWithVolumeButtons = intent.getBooleanExtra("stopWithVolumeButtons", true)
            val stopWithShake = intent.getBooleanExtra("stopWithShake", false)
            val effectiveTimeMillis = if (prayerTimeMillis > 0L) prayerTimeMillis else nowMs

            // تشغيل خدمة الأذان الوحيدة
            val serviceIntent = Intent(context, AthanService::class.java).apply {
                this.action = "START"
                putExtra("prayerName", prayerName)
                putExtra("voiceName", voiceName)
                putExtra("athanMode", athanMode)
                putExtra("vibration", vibration)
                putExtra("volume", volume)
                putExtra("stopWithVolumeButtons", stopWithVolumeButtons)
                putExtra("stopWithShake", stopWithShake)
            }

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(serviceIntent)
                } else {
                    context.startService(serviceIntent)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }

            // إطلاق شاشة الأذان الحية
            try {
                val alertIntent = Intent(context, AthanAlertActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    putExtra("prayerName", prayerName)
                    putExtra("voiceName", voiceName)
                    putExtra("athanMode", athanMode)
                }
                context.startActivity(alertIntent)
            } catch (_: Exception) {}

            // تفعيل الوضع الصامت التلقائي وقت الصلاة
            if (autoSilentMinutes != 0) {
                applyAutoSilentMode(context, prayerName, autoSilentMinutes, effectiveTimeMillis)
            }

            // جدولة مؤقت الإقامة
            if (iqamaMinutes > 0) {
                scheduleIqamaAlert(context, id, prayerName, iqamaMinutes, effectiveTimeMillis)
            }

            // تحديث ويدجتات الشاشة الرئيسية الثلاثة والإشعار الثابت تلقائياً فور دخول وقت الصلاة
            SalatiWidgetProvider.updateAllWidgets(context)
            SalatiFullPrayersWidgetProvider.updateAllWidgets(context)
            SalatiDhikrWidgetProvider.updateAllWidgets(context, advance = true)
            OngoingPrayerNotificationHelper.refresh(context)
        }
    }

    // تفعيل وضع الصامت مع حفظ الحالة السابقة
    private fun applyAutoSilentMode(
        context: Context,
        prayerName: String,
        autoSilentMinutes: Int,
        prayerTimeMillis: Long
    ) {
        try {
            val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager

            // التحقق من صلاحية التحكم بالصامت (DND Policy)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && nm != null && !nm.isNotificationPolicyAccessGranted) {
                return
            }

            val prefs = context.getSharedPreferences("salati_dnd_prefs", Context.MODE_PRIVATE)
            val currentMode = audioManager.ringerMode
            if (currentMode != AudioManager.RINGER_MODE_SILENT) {
                prefs.edit().putInt("saved_previous_ringer_mode", currentMode).apply()
            }

            audioManager.ringerMode = AudioManager.RINGER_MODE_SILENT

            // إذا كانت المدة محددة بدقائق (مثلاً 15 أو 30 دقيقة)، نقوم بجدولة استعادة الوضع العام
            if (autoSilentMinutes > 0) {
                val restoreTimeMillis = prayerTimeMillis + (autoSilentMinutes * 60 * 1000L)
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                val restoreIntent = Intent(context, AthanAlarmReceiver::class.java).apply {
                    action = "com.example.salati_app.ACTION_RESTORE_RINGER"
                    putExtra("prayerName", prayerName)
                }

                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }

                val pi = PendingIntent.getBroadcast(context, 88801, restoreIntent, flags)
                alarmManager?.let { am ->
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, restoreTimeMillis, pi)
                    } else {
                        am.setExact(AlarmManager.RTC_WAKEUP, restoreTimeMillis, pi)
                    }
                }
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    // استعادة وضع الرنين العام
    private fun restoreRingerMode(context: Context, prayerName: String) {
        try {
            val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && nm != null && !nm.isNotificationPolicyAccessGranted) {
                return
            }

            val prefs = context.getSharedPreferences("salati_dnd_prefs", Context.MODE_PRIVATE)
            val prevMode = prefs.getInt("saved_previous_ringer_mode", AudioManager.RINGER_MODE_NORMAL)

            audioManager.ringerMode = prevMode

            // إرسال إشعار لطيف بإعادة الرنين
            createNotificationChannelIfNeeded(context, SILENT_RESTORE_CHANNEL_ID, "استعادة الوضع العام")
            val openIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
            val pi = PendingIntent.getActivity(
                context,
                88802,
                openIntent,
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE else PendingIntent.FLAG_UPDATE_CURRENT
            )

            val notif = NotificationCompat.Builder(context, SILENT_RESTORE_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("🔔 تم تفعيل الوضع العام للهاتف")
                .setContentText("انتهى وقت صلاة $prayerName وتمت استعادة رنين الهاتف بنجاح")
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()

            nm?.notify(88803, notif)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    // جدولة تنبيه وقت الإقامة
    private fun scheduleIqamaAlert(
        context: Context,
        id: Int,
        prayerName: String,
        iqamaMinutes: Int,
        prayerTimeMillis: Long
    ) {
        try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val iqamaMillis = prayerTimeMillis + (iqamaMinutes * 60 * 1000L)

            val intent = Intent(context, AthanAlarmReceiver::class.java).apply {
                action = "com.example.salati_app.ACTION_IQAMA_ALERT"
                putExtra("prayerName", prayerName)
            }

            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }

            val pi = PendingIntent.getBroadcast(context, 777000 + id, intent, flags)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, iqamaMillis, pi)
            } else {
                alarmManager.setExact(AlarmManager.RTC_WAKEUP, iqamaMillis, pi)
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    // إطلاق تنبيه الإقامة (صوت هادئ خفيف + اهتزاز + إشعار)
    private fun triggerIqamaAlert(context: Context, prayerName: String) {
        try {
            // اهتزاز لطيف نبضتين
            try {
                val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    vm?.defaultVibrator
                } else {
                    @Suppress("DEPRECATION")
                    context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                }

                val pattern = longArrayOf(0, 350, 200, 350)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator?.vibrate(VibrationEffect.createWaveform(pattern, -1))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator?.vibrate(pattern, -1)
                }
            } catch (_: Exception) {}

            // تشغيل صوت تنبيه بسيط وهادئ
            try {
                iqamaPlayer?.let { prev ->
                    try { if (prev.isPlaying) prev.stop() } catch (_: Exception) {}
                    try { prev.release() } catch (_: Exception) {}
                }
                iqamaPlayer = null

                val resId = context.resources.getIdentifier("athan_takbeer", "raw", context.packageName)
                if (resId != 0) {
                    val afd = context.resources.openRawResourceFd(resId)
                    iqamaPlayer = MediaPlayer().apply {
                        setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                        )
                        setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                        afd.close()
                        setVolume(0.6f, 0.6f)
                        setOnCompletionListener { mp ->
                            try { mp.release() } catch (_: Exception) {}
                            if (iqamaPlayer === mp) iqamaPlayer = null
                        }
                        setOnErrorListener { mp, _, _ ->
                            try { mp.release() } catch (_: Exception) {}
                            if (iqamaPlayer === mp) iqamaPlayer = null
                            true
                        }
                        prepare()
                        start()
                    }
                }
            } catch (_: Exception) {}

            // إرسال إشعار الإقامة
            createNotificationChannelIfNeeded(context, IQAMA_CHANNEL_ID, "تنبيهات إقامة الصلاة")
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            val openIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
            val pi = PendingIntent.getActivity(
                context,
                99933,
                openIntent,
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE else PendingIntent.FLAG_UPDATE_CURRENT
            )

            val notif = NotificationCompat.Builder(context, IQAMA_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("🕌 حان الآن وقت إقامة صلاة $prayerName")
                .setContentText("استووا واعتدلوا وتراصوا، تقبل الله طاعتكم")
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()

            nm?.notify(99934, notif)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun createNotificationChannelIfNeeded(context: Context, channelId: String, channelName: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            if (nm.getNotificationChannel(channelId) == null) {
                val channel = NotificationChannel(
                    channelId,
                    channelName,
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "إشعارات خدمة صلاتي"
                    enableVibration(true)
                }
                nm.createNotificationChannel(channel)
            }
        }
    }
}
