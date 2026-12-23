package com.financetracker.finance_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Typeface
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Calendar
import java.util.concurrent.TimeUnit

/**
 * The home-screen widgets: safe to spend, the spending account's balance, the
 * last seven days and a Log button that opens quick entry like the tile does.
 * The app pushes the numbers (lib/services/widget_service.dart); a widget never
 * uses the network. [WidgetArt] draws the text. One small class per entry in the
 * launcher's widget list, all the same apart from the style.
 */
abstract class SpendWidget(private val style: WidgetStyle, private val small: Boolean = false) : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) show(context, appWidgetManager, id, widgetData)
    }

    /** Resized or moved to a different grid: large amounts may fit differently. */
    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle?,
    ) = show(context, manager, id, HomeWidgetPlugin.getData(context))

    private fun show(context: Context, manager: AppWidgetManager, id: Int, prefs: SharedPreferences) {
        val usual = if (small) 150 else 320
        // Only used to shrink a long amount; the layout does the rest.
        val width = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            .takeIf { it >= 110 } ?: usual
        manager.updateAppWidget(id, build(context, read(context, prefs), minOf(width, usual * 2).toFloat()))
    }

    internal fun build(context: Context, data: WidgetData, width: Float): RemoteViews {
        val blush = style == WidgetStyle.BLUSH
        val ink = if (blush) WidgetArt.BLUSH else WidgetArt.NIGHT
        val art = art(context)
        val dpi = context.resources.displayMetrics.densityDpi
        fun RemoteViews.picture(view: Int, bitmap: Bitmap) {
            bitmap.density = dpi // Shown one to one, so it stays sharp.
            setImageViewBitmap(view, bitmap)
        }
        val views = RemoteViews(
            context.packageName,
            when (style) {
                WidgetStyle.BAR -> R.layout.widget_bar
                WidgetStyle.WEEK -> if (small) R.layout.widget_week_small else R.layout.widget_week
                else -> if (small) R.layout.widget_small else R.layout.widget_wide
            },
        )
        // What is left for the words, after the margins, the button and the bars.
        val inside = width - if (small) 32 else 40
        val beside = inside - if (small) 50 else if (style == WidgetStyle.BAR) 116 else 132
        views.picture(
            R.id.widget_head,
            when (style) {
                WidgetStyle.BAR -> art.headline(data, ink, 30f, beside * 0.6f, twoLines = false, balance = false)
                WidgetStyle.WEEK -> if (small) art.headline(data, ink, 32f, beside, twoLines = true, balance = true)
                    else art.headline(data, ink, 42f, (inside - 72) * 0.6f, twoLines = false, balance = false)
                else -> if (small) art.headline(data, ink, 36f, inside, twoLines = false, balance = true)
                    else art.headline(data, ink, 46f, beside, twoLines = false, balance = false)
            },
        )
        if (!small) {
            views.setViewVisibility(R.id.widget_balance, if (data.safe == null) View.INVISIBLE else View.VISIBLE)
            if (data.safe != null) {
                views.picture(R.id.widget_balance, art.balance(data, ink, when (style) {
                    WidgetStyle.BAR -> beside * 0.4f
                    WidgetStyle.WEEK -> (inside - 72) * 0.4f
                    else -> beside
                }))
            }
        }
        if (style != WidgetStyle.BAR) {
            WidgetArt.levels(data.week).forEachIndexed { i, level ->
                val today = i == 6
                views.setImageViewResource(BARS[i], when {
                    blush -> if (today) R.drawable.widget_bar_blush_today else R.drawable.widget_bar_blush
                    else -> if (today) R.drawable.widget_bar_today else R.drawable.widget_bar_day
                })
                views.setInt(BARS[i], "setImageLevel", level)
                if (!small && style != WidgetStyle.WEEK) views.picture(LETTERS[i], art.letter(data.days[i], ink, today))
            }
        }
        val word = !small && style != WidgetStyle.WEEK
        views.picture(R.id.widget_log_text, art.log(ink, word))
        views.setInt(R.id.widget_log, "setBackgroundResource", when {
            blush -> if (!word) R.drawable.widget_round_blush else R.drawable.widget_button_blush
            else -> if (!word) R.drawable.widget_round else R.drawable.widget_button
        })
        views.setInt(R.id.widget_root, "setBackgroundResource",
            if (blush) R.drawable.widget_card_blush else R.drawable.widget_card)
        views.setContentDescription(R.id.widget_head, describe(context, data))
        views.setOnClickPendingIntent(R.id.widget_log, open(context, MainActivity.ACTION_QUICK_ENTRY, 1))
        views.setOnClickPendingIntent(R.id.widget_root, open(context, Intent.ACTION_MAIN, 2))
        return views
    }

    private fun describe(context: Context, d: WidgetData): String = when {
        d.safe == null -> d.emptyText
        d.hidden -> context.getString(R.string.widget_hidden_label)
        else -> "${WidgetArt.LABEL}: ${WidgetArt.money(d.safe)}. ${d.account} balance: ${WidgetArt.money(d.balance)}"
    }

    private fun read(context: Context, prefs: SharedPreferences): WidgetData {
        fun long(key: String) = prefs.getString(key, null)?.toLongOrNull()
        val now = Calendar.getInstance()
        val pushed = prefs.getString("day", null)?.split('-')?.mapNotNull { it.toIntOrNull() }
            ?.takeIf { it.size == 3 }
        val then = pushed?.let { (y, m, d) -> Calendar.getInstance().apply { clear(); set(y, m - 1, d) } }
        val today = Calendar.getInstance().apply {
            clear(); set(now[Calendar.YEAR], now[Calendar.MONTH], now[Calendar.DAY_OF_MONTH])
        }
        // Rounded, so a clock change can't lose a day.
        val passed = then?.let {
            Math.round((today.timeInMillis - it.timeInMillis) / TimeUnit.DAYS.toMillis(1).toDouble()).toInt()
        } ?: 0
        val week = prefs.getString("week", null)?.split(',')?.mapNotNull { it.toLongOrNull() }
            ?.takeIf { it.size == 7 } ?: List(7) { 0L }
        // Same month: the money left, shared over the days that are left now.
        val sameMonth = then != null && passed >= 0 &&
            then[Calendar.YEAR] == today[Calendar.YEAR] && then[Calendar.MONTH] == today[Calendar.MONTH]
        val daysLeft = today.getActualMaximum(Calendar.DAY_OF_MONTH) - today[Calendar.DAY_OF_MONTH] + 1
        val safe = long("left")?.takeIf { sameMonth }?.let { maxOf(0L, it) / daysLeft }
        val letters = listOf("S", "M", "T", "W", "T", "F", "S")
        return WidgetData(
            account = prefs.getString("account", null) ?: "",
            safe = safe,
            balance = long("balance") ?: 0,
            week = (week + List(7) { 0L }).drop(passed.coerceIn(0, 7)).take(7),
            days = List(7) { letters[(today[Calendar.DAY_OF_WEEK] - 1 + it + 1) % 7] },
            hidden = prefs.getBoolean("hidden", false),
            emptyText = context.getString(
                if (then == null) R.string.widget_empty else R.string.widget_old),
        )
    }

    private fun open(context: Context, action: String, code: Int): PendingIntent =
        PendingIntent.getActivity(
            context,
            code,
            Intent(context, MainActivity::class.java).apply {
                this.action = action
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    companion object {
        private val BARS = intArrayOf(R.id.bar_0, R.id.bar_1, R.id.bar_2, R.id.bar_3, R.id.bar_4, R.id.bar_5, R.id.bar_6)
        private val LETTERS = intArrayOf(R.id.day_0, R.id.day_1, R.id.day_2, R.id.day_3, R.id.day_4, R.id.day_5, R.id.day_6)

        private var faces: List<Typeface>? = null

        private fun art(context: Context): WidgetArt {
            fun face(file: String, axes: String, fallback: Typeface) =
                Typeface.Builder(context.assets, "flutter_assets/assets/fonts/$file")
                    .setFontVariationSettings(axes).build() ?: fallback
            val f = faces ?: listOf(
                face("SourceSerif4.ttf", "'opsz' 40, 'wght' 400", Typeface.SERIF),
                face("Geist.ttf", "'wght' 400", Typeface.SANS_SERIF),
                face("Geist.ttf", "'wght' 500", Typeface.DEFAULT_BOLD),
            ).also { faces = it }
            return WidgetArt(f[0], f[1], f[2], context.resources.displayMetrics.density)
        }
    }
}

/** Night, wide. Keeps the first widget's name, so one already placed carries on. */
class SpendWidgetProvider : SpendWidget(WidgetStyle.NIGHT)
class NightSmallWidget : SpendWidget(WidgetStyle.NIGHT, small = true)
class BlushWidget : SpendWidget(WidgetStyle.BLUSH)
class BlushSmallWidget : SpendWidget(WidgetStyle.BLUSH, small = true)
class WeekWidget : SpendWidget(WidgetStyle.WEEK)
class WeekSmallWidget : SpendWidget(WidgetStyle.WEEK, small = true)
class BarWidget : SpendWidget(WidgetStyle.BAR)
