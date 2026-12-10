package com.example.salati_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import kotlin.math.sqrt

class AthanService : Service(), SensorEventListener {
    companion object {
        const val CHANNEL_ID = "salati_alarm_service_channel_v5"
        const val NOTIFICATION_ID = 77701
        const val ACTION_ATHAN_STOPPED = "com.example.salati_app.ACTION_ATHAN_STOPPED"

        @Volatile
        var isPlaying: Boolean = false
            private set

        @Volatile
        private var savedAlarmVolume: Int? = null

        @Volatile
        private var didModifyAlarmVolume: Boolean = false

        fun restoreAlarmVolumeIfModified(context: Context) {
            if (!didModifyAlarmVolume) return
            val previousVolume = savedAlarmVolume
            didModifyAlarmVolume = false
            savedAlarmVolume = null
            if (previousVolume != null) {
                try {
                    val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    am?.setStreamVolume(AudioManager.STREAM_ALARM, previousVolume, 0)
                } catch (_: Exception) {}
            }
        }

        fun stopIfRunning(context: Context) {
            restoreAlarmVolumeIfModified(context)
            try {
                context.stopService(Intent(context, AthanService::class.java))
            } catch (_: Exception) {}
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                nm?.cancel(NOTIFICATION_ID)
            } catch (_: Exception) {}
            isPlaying = false
            try {
                val stoppedIntent = Intent(ACTION_ATHAN_STOPPED).apply {
                    setPackage(context.packageName)
                }
                context.sendBroadcast(stoppedIntent)
            } catch (_: Exception) {}
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var screenWakeLock: PowerManager.WakeLock? = null
    private var vibrator: Vibrator? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var hardwareReceiver: BroadcastReceiver? = null
    private var sensorManager: SensorManager? = null
    private var athanStartTimeMs: Long = 0L
    private var lastShakeTimeMs: Long = 0L

    override fun onBind(intent: Intent?): IBinder? {
        return null
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: "START"
        if (action == "STOP") {
            stopAthan()
            return START_NOT_STICKY
        }

        val prayerName = intent?.getStringExtra("prayerName") ?: "الصلاة"
        val voiceName = intent?.getStringExtra("voiceName") ?: "athan_makkah"
        val athanMode = intent?.getStringExtra("athanMode") ?: "أذان كامل"
        val vibration = intent?.getBooleanExtra("vibration", true) ?: true
        val volume = intent?.getDoubleExtra("volume", 1.0) ?: 1.0
        val stopWithVolumeButtons = intent?.getBooleanExtra("stopWithVolumeButtons", true) ?: true
        val stopWithShake = intent?.getBooleanExtra("stopWithShake", false) ?: false

        startAthan(prayerName, voiceName, athanMode, vibration, volume, stopWithVolumeButtons, stopWithShake)
        return START_NOT_STICKY
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "خدمة أذان صلاتي (المنبه الحي)",
                NotificationManager.IMPORTANCE_MAX
            ).apply {
                description = "تشغيل صوت الأذان في موعده وإيقاظ الهاتف والشاشة"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(null, null)
                enableVibration(false)
                setBypassDnd(true) // تخطي وضع عدم الإزعاج لضمان صدور صوت الأذان
            }
            val nm = getSystemService(NotificationManager::class.java)
            nm?.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(prayerName: String): Notification {
        val stopIntent = Intent(this, AthanAlarmReceiver::class.java).apply {
            action = "com.example.salati_app.ACTION_STOP_ATHAN"
        }
        val stopPendingIntent = PendingIntent.getBroadcast(
            this,
            9991,
            stopIntent,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE else PendingIntent.FLAG_UPDATE_CURRENT
        )

        val fullScreenIntent = Intent(this, AthanAlertActivity::class.java).apply {
            putExtra("prayerName", prayerName)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val fullScreenPendingIntent = PendingIntent.getActivity(
            this,
            9992,
            fullScreenIntent,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE else PendingIntent.FLAG_UPDATE_CURRENT
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("🕌 حان الآن موعد أذان $prayerName")
            .setContentText("الله أكبر، الله أكبر.. حي على الصلاة")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(fullScreenPendingIntent)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .setDeleteIntent(stopPendingIntent)
            .setOngoing(false)
            .setAutoCancel(true)
            .addAction(android.R.drawable.ic_media_pause, "⏹️ إيقاف الأذان", stopPendingIntent)
            .build()
    }

    private fun startAthan(
        prayerName: String,
        voiceName: String,
        athanMode: String,
        vibration: Boolean,
        volume: Double,
        stopWithVolumeButtons: Boolean,
        stopWithShake: Boolean
    ) {
        stopCurrentPlayback(notifyStopped = false)

        athanStartTimeMs = System.currentTimeMillis()

        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager

        // 1. إيقاظ المعالج واستمرار عمله
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "salati:athan_wakelock").apply {
            setReferenceCounted(false)
            acquire(5 * 60 * 1000L)
        }
        AthanAlarmReceiver.releaseWakeLock()

        // 2. إضاءة شاشة الهاتف
        try {
            @Suppress("DEPRECATION")
            screenWakeLock = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP or PowerManager.ON_AFTER_RELEASE,
                "salati:athan_screen_wake"
            ).apply {
                setReferenceCounted(false)
                acquire(15 * 1000L)
            }
        } catch (_: Exception) {}

        // 3. إطلاق الخدمة كـ Foreground Service بأعلى أولوية
        val notification = buildNotification(prayerName)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        isPlaying = true

        val volFloat = volume.toFloat().coerceIn(0.1f, 1.0f)

        // 4. حفظ مستوى صوت منبه الهاتف الأصلي دون خفضه أبداً؛
        // يتم رفعه مؤقتاً فقط إذا كان مكتوماً كلياً (0) أثناء الأذان الصوتي ثم استعادته فور الانتهاء.
        // أما مستوى صوت الأذان من إعدادات التطبيق فيُضبط عبر mediaPlayer.setVolume(volFloat, volFloat) فقط.
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        try {
            audioManager?.let { am ->
                val currentVol = am.getStreamVolume(AudioManager.STREAM_ALARM)
                if (!didModifyAlarmVolume) {
                    savedAlarmVolume = currentVol
                }
                if (athanMode != "صامت (اهتزاز فقط)" && currentVol == 0) {
                    val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                    val tempAudibleVol = (maxVol * 0.7f).toInt().coerceAtLeast(1)
                    am.setStreamVolume(AudioManager.STREAM_ALARM, tempAudibleVol, 0)
                    didModifyAlarmVolume = true
                }
            }
        } catch (_: Exception) {}

        // 5. طلب التركيز الصوتي (Audio Focus)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build()
                    )
                    .build()
                audioFocusRequest?.let { audioManager?.requestAudioFocus(it) }
            } else {
                @Suppress("DEPRECATION")
                audioManager?.requestAudioFocus(null, AudioManager.STREAM_ALARM, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            }
        } catch (_: Exception) {}

        // 6. الاهتزاز
        if (vibration) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    vibrator = vm?.defaultVibrator
                } else {
                    @Suppress("DEPRECATION")
                    vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                }
                val pattern = longArrayOf(0, 1000, 1000, 1000, 1000, 1000, 1000)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator?.vibrate(VibrationEffect.createWaveform(pattern, -1))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator?.vibrate(pattern, -1)
                }
            } catch (_: Exception) {}
        }

        if (athanMode == "صامت (اهتزاز فقط)") {
            registerHardwareStopListeners(stopWithVolumeButtons, stopWithShake)
            return
        }

        // 7. تحديد ملف الأذان المناسب
        var soundResName = voiceName
        if (athanMode == "تكبير فقط (الله أكبر مرتين)") {
            soundResName = "athan_takbeer"
        }

        // 8. تشغيل الأذان عبر MediaPlayer
        try {
            val resId = resources.getIdentifier(soundResName, "raw", packageName)
            if (resId != 0) {
                val afd = resources.openRawResourceFd(resId)
                mediaPlayer = MediaPlayer().apply {
                    setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .setFlags(AudioAttributes.FLAG_AUDIBILITY_ENFORCED)
                            .build()
                    )
                    setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                    setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                    afd.close()
                    setVolume(volFloat, volFloat)
                    setOnCompletionListener {
                        stopAthan()
                    }
                    setOnErrorListener { _, _, _ ->
                        stopAthan()
                        true
                    }
                    prepare()
                    start()
                }
            } else {
                stopAthan()
                return
            }
        } catch (e: Exception) {
            e.printStackTrace()
            stopAthan()
            return
        }

        // 9. تسجيل مستمعي أزرار الهاتف وإيقاف الأذان بالهز
        registerHardwareStopListeners(stopWithVolumeButtons, stopWithShake)
    }

    private fun registerHardwareStopListeners(stopWithVolumeButtons: Boolean, stopWithShake: Boolean) {
        try {
            val filter = IntentFilter().apply {
                if (stopWithVolumeButtons) {
                    addAction("android.media.VOLUME_CHANGED_ACTION")
                }
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            }
            hardwareReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    val act = intent?.action ?: return
                    val elapsed = System.currentTimeMillis() - athanStartTimeMs
                    if (act == "android.media.VOLUME_CHANGED_ACTION") {
                        // تجاهل البث الفوري الناتج عن ضبط الصوت البرمجي عند بدء الأذان فقط
                        if (elapsed > 500L) {
                            stopAthan()
                        }
                    } else if (act == Intent.ACTION_SCREEN_ON) {
                        // تجاهل إيقاظ الشاشة الأولي عند بدء الأذان، وإيقاف الأذان عند كبس زر التشغيل لاحقاً
                        if (elapsed > 2000L) {
                            stopAthan()
                        }
                    } else if (act == Intent.ACTION_SCREEN_OFF || act == Intent.ACTION_USER_PRESENT) {
                        if (elapsed > 800L) {
                            stopAthan()
                        }
                    }
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(hardwareReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                registerReceiver(hardwareReceiver, filter)
            }
        } catch (_: Exception) {}

        if (stopWithShake) {
            try {
                sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                val accel = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                if (accel != null) {
                    sensorManager?.registerListener(this, accel, SensorManager.SENSOR_DELAY_UI)
                }
            } catch (_: Exception) {}
        }
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || !isPlaying) return
        val elapsed = System.currentTimeMillis() - athanStartTimeMs
        if (elapsed < 1000L) return

        val x = event.values[0]
        val y = event.values[1]
        val z = event.values[2]
        val gForce = sqrt((x * x + y * y + z * z).toDouble()) / SensorManager.GRAVITY_EARTH
        if (gForce > 2.3) {
            val now = System.currentTimeMillis()
            if (now - lastShakeTimeMs > 400L) {
                lastShakeTimeMs = now
                stopAthan()
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun stopCurrentPlayback(notifyStopped: Boolean = true) {
        isPlaying = false

        try {
            sensorManager?.unregisterListener(this)
        } catch (_: Exception) {}
        sensorManager = null

        try {
            hardwareReceiver?.let { unregisterReceiver(it) }
        } catch (_: Exception) {}
        hardwareReceiver = null

        try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { audioManager?.abandonAudioFocusRequest(it) }
            } else {
                @Suppress("DEPRECATION")
                audioManager?.abandonAudioFocus(null)
            }
        } catch (_: Exception) {}
        audioFocusRequest = null

        mediaPlayer?.let { mp ->
            try {
                if (mp.isPlaying) {
                    mp.stop()
                }
            } catch (_: Exception) {}
            try {
                mp.reset()
            } catch (_: Exception) {}
            try {
                mp.release()
            } catch (_: Exception) {}
        }
        mediaPlayer = null

        // استعادة مستوى صوت منبه الهاتف الأصلي فوراً إذا تم تعديله مؤقتاً وقت الأذان
        restoreAlarmVolumeIfModified(this)

        try {
            vibrator?.cancel()
        } catch (_: Exception) {}
        vibrator = null

        try {
            if (screenWakeLock?.isHeld == true) {
                screenWakeLock?.release()
            }
        } catch (_: Exception) {}
        screenWakeLock = null

        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {}
        wakeLock = null

        if (notifyStopped) {
            try {
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                nm?.cancel(NOTIFICATION_ID)
            } catch (_: Exception) {}
            try {
                val stoppedIntent = Intent(ACTION_ATHAN_STOPPED).apply {
                    setPackage(packageName)
                }
                sendBroadcast(stoppedIntent)
            } catch (_: Exception) {}
        }
    }

    fun stopAthan() {
        stopCurrentPlayback(notifyStopped = true)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {}
        stopSelf()
    }

    override fun onDestroy() {
        stopCurrentPlayback(notifyStopped = true)
        super.onDestroy()
    }
}
