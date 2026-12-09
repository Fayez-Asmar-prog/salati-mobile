package com.example.salati_app

import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class AthanAlertActivity : Activity() {

    private var stoppedReceiver: BroadcastReceiver? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // 1. إيقاظ الشاشة والظهور فوق قفل الشاشة في جميع إصدارات أندرويد
        wakeAndUnlockScreen()

        // إغلاق الشاشة تلقائياً عند توقف الأذان من أي مكان (زر الصوت، مسح الإشعار، انتهاء الصوت)
        try {
            stoppedReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (!isFinishing) {
                        finish()
                    }
                }
            }
            val filter = IntentFilter(AthanService.ACTION_ATHAN_STOPPED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(stoppedReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(stoppedReceiver, filter)
            }
        } catch (_: Exception) {}

        val prayerName = intent?.getStringExtra("prayerName") ?: "الصلاة"

        // 2. بناء واجهة شاشة الأذان برمجياً بتصميم إسلامي فخم وسريع بدون أي تأخير
        val rootLayout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dpToPx(24), dpToPx(48), dpToPx(24), dpToPx(48))
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(Color.parseColor("#0F2027"), Color.parseColor("#203A43"), Color.parseColor("#2C5364"))
            )
        }

        val iconView = TextView(this).apply {
            text = "🕌"
            textSize = 64f
            gravity = Gravity.CENTER
        }
        rootLayout.addView(iconView)

        val titleView = TextView(this).apply {
            text = "حان الآن موعد أذان $prayerName"
            textSize = 26f
            setTextColor(Color.WHITE)
            setTypeface(null, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(0, dpToPx(16), 0, dpToPx(8))
        }
        rootLayout.addView(titleView)

        val subtitleView = TextView(this).apply {
            text = "الله أكبر، الله أكبر.. حي على الصلاة.. حي على الفلاح"
            textSize = 17f
            setTextColor(Color.parseColor("#E0E0E0"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dpToPx(36))
        }
        rootLayout.addView(subtitleView)

        // زر إيقاف الأذان
        val stopButton = Button(this).apply {
            text = "⏹️ إيقاف صوت الأذان"
            textSize = 18f
            setTextColor(Color.WHITE)
            setTypeface(null, Typeface.BOLD)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#D32F2F"))
                cornerRadius = dpToPx(16).toFloat()
            }
            setPadding(dpToPx(24), dpToPx(16), dpToPx(24), dpToPx(16))
            setOnClickListener {
                stopAthanService()
                finish()
            }
        }
        val stopParams = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            setMargins(0, 0, 0, dpToPx(16))
        }
        rootLayout.addView(stopButton, stopParams)

        // زر فتح التطبيق
        val openAppButton = Button(this).apply {
            text = "📖 فتح تطبيق صلاتي"
            textSize = 16f
            setTextColor(Color.parseColor("#1B5E20"))
            setTypeface(null, Typeface.BOLD)
            background = GradientDrawable().apply {
                setColor(Color.WHITE)
                cornerRadius = dpToPx(16).toFloat()
            }
            setPadding(dpToPx(24), dpToPx(14), dpToPx(24), dpToPx(14))
            setOnClickListener {
                stopAthanService()
                val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                if (launchIntent != null) {
                    launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    startActivity(launchIntent)
                }
                finish()
            }
        }
        val openParams = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        )
        rootLayout.addView(openAppButton, openParams)

        setContentView(rootLayout)
    }

    override fun onDestroy() {
        try {
            stoppedReceiver?.let { unregisterReceiver(it) }
        } catch (_: Exception) {}
        stoppedReceiver = null
        super.onDestroy()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN) {
            // أي كبسة من كبسات الجوال (أزرار الصوت، الرجوع، إلخ) توقف الأذان فوراً
            stopAthanService()
            finish()
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        stopAthanService()
        finish()
        return true
    }

    private fun wakeAndUnlockScreen() {
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            km?.requestDismissKeyguard(this, null)
        }
    }

    private fun stopAthanService() {
        AthanService.stopIfRunning(this)
    }

    private fun dpToPx(dp: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            dp.toFloat(),
            resources.displayMetrics
        ).toInt()
    }
}
