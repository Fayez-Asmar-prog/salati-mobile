package com.example.salati_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews

/**
 * ويدجت 3: صلاتي — أذكار واستغفار
 * يعرض ذكراً أو استغفاراً موثّقاً بالتشكيل مع زر تبديل فوري (↻) بلمسة واحدة دون فتح التطبيق
 * وتجديد تلقائي دوري.
 */
class SalatiDhikrWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_NEXT_DHIKR = "com.example.salati_app.ACTION_NEXT_DHIKR"
        private const val PREFS_NAME = "salati_dhikr_widget_prefs"
        private const val KEY_DHIKR_INDEX = "dhikr_index"

        private val CURATED_ADHKAR = listOf(
            "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ.",
            "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ.",
            "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَىٰ نَبِيِّنَا مُحَمَّدٍ.",
            "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ الْعَلِيِّ الْعَظِيمِ.",
            "لَا إِلَٰهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ.",
            "سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَٰهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ.",
            "لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ.",
            "رَبِّ اغْفِرْ لِي وَتُبْ عَلَيَّ إِنَّكَ أَنْتَ التَّوَّابُ الرَّحِيمُ.",
            "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ أَصْلِحْ لِي شَأْنِي كُلَّهُ.",
            "حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ.",
            "اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي.",
            "اللَّهُمَّ أَعِنِّي عَلَىٰ ذِكْرِكَ، وَشُكْرِكَ، وَحُسْنِ عِبَادَتِكَ.",
            "رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ.",
            "يَا مُقَلِّبَ الْقُلُوبِ ثَبِّتْ قَلْبِي عَلَىٰ دِينِكَ.",
            "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ.",
            "اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَىٰ وَالتُّقَىٰ وَالْعَفَافَ وَالْغِنَىٰ.",
            "أَسْتَغْفِرُ اللَّهَ الَّذِي لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ وَأَتُوبُ إِلَيْهِ.",
            "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا."
        )

        fun updateAllWidgets(context: Context, advance: Boolean = false) {
            try {
                val appWidgetManager = AppWidgetManager.getInstance(context)
                val componentName = ComponentName(context, SalatiDhikrWidgetProvider::class.java)
                val appWidgetIds = appWidgetManager.getAppWidgetIds(componentName)
                if (appWidgetIds.isEmpty()) return

                val index = if (advance) nextIndex(context) else currentIndex(context)
                for (appWidgetId in appWidgetIds) {
                    updateAppWidget(context, appWidgetManager, appWidgetId, index)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        private fun currentIndex(context: Context): Int {
            return try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val idx = prefs.getInt(KEY_DHIKR_INDEX, 0)
                ((idx % CURATED_ADHKAR.size) + CURATED_ADHKAR.size) % CURATED_ADHKAR.size
            } catch (_: Exception) {
                0
            }
        }

        private fun nextIndex(context: Context): Int {
            val next = (currentIndex(context) + 1) % CURATED_ADHKAR.size
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                prefs.edit().putInt(KEY_DHIKR_INDEX, next).apply()
            } catch (_: Exception) {}
            return next
        }

        private fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            index: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.salati_widget_dhikr)
            val safeIdx = ((index % CURATED_ADHKAR.size) + CURATED_ADHKAR.size) % CURATED_ADHKAR.size

            views.setTextViewText(R.id.widget_dhikr_title, "📿 ذكر واستغفار")
            views.setTextViewText(R.id.widget_dhikr_text, CURATED_ADHKAR[safeIdx])

            val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }

            // الضغط على نص الذكر يفتح تطبيق صلاتي
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val launchPi = PendingIntent.getActivity(context, 88995, launchIntent, piFlags)
            views.setOnClickPendingIntent(R.id.widget_dhikr_content, launchPi)

            // الضغط على زر التحديث (↻) يبدّل الذكر فوراً دون فتح التطبيق
            val nextIntent = Intent(context, SalatiDhikrWidgetProvider::class.java).apply {
                action = ACTION_NEXT_DHIKR
            }
            val nextPi = PendingIntent.getBroadcast(context, 88996, nextIntent, piFlags)
            views.setOnClickPendingIntent(R.id.widget_dhikr_refresh, nextPi)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_NEXT_DHIKR) {
            updateAllWidgets(context, advance = true)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val index = nextIndex(context)
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId, index)
        }
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        updateAllWidgets(context, advance = false)
    }
}
