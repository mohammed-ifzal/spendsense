package com.financetracker.finance_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Typeface
import android.os.Bundle
import android.util.SizeF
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
 * uses the network. [WidgetArt] draws them. One small class per entry in the
 * launcher's widget list, all the same apart from the style.
 */
abstract class SpendWidget(private val style: WidgetStyle) : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) show(context, appWidgetManager, id, widgetData)
    }

    /** Resized or moved to a different grid: draw it again at the new size. */
    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle?,
    ) = show(context, manager, id, HomeWidgetPlugin.getData(context))

    private fun show(context: Context, manager: AppWidgetManager, id: Int, prefs: SharedPreferences) {
        val data = read(context, prefs)
        val options = manager.getAppWidgetOptions(id)
        val info = manager.getAppWidgetInfo(id)
        val density = context.resources.displayMetrics.density
        fun size(key: String, fallback: Int?) =
            options.getInt(key).takeIf { it > 0 }?.toFloat() ?: ((fallback ?: 480) / density)
        // Upright, a launcher gives the narrow width and the tall height.
        val w = size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, info?.minWidth)
        val h = size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, info?.minHeight)
        manager.updateAppWidget(id, build(context, data, SizeF(w, h), density))
    }

    private fun build(context: Context, data: WidgetData, size: SizeF, density: Float): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.spend_widget)
        val art = art(context)
        // Enough pixels to be sharp, few enough for the launcher's limit.
        val scale = minOf(density, 3f)
        val picture = art.draw(
            style, data, (size.width * scale).toInt(), (size.height * scale).toInt(), scale)
        views.setImageViewBitmap(R.id.widget_art, picture)
        views.setContentDescription(R.id.widget_art, describe(context, data))
        // An invisible, tappable area over the drawn button.
        val wide = WidgetArt.wide(size.width)
        val spot = when (style) {
            WidgetStyle.BAR -> R.id.widget_log_middle
            WidgetStyle.WEEK -> if (wide) R.id.widget_log_top_wide else R.id.widget_log_top
            else -> if (wide) R.id.widget_log_bottom_wide else R.id.widget_log_bottom
        }
        for (view in listOf(R.id.widget_log_bottom, R.id.widget_log_bottom_wide, R.id.widget_log_top,
            R.id.widget_log_top_wide, R.id.widget_log_middle)) {
            views.setViewVisibility(view, if (view == spot) View.VISIBLE else View.GONE)
            views.setOnClickPendingIntent(view, open(context, MainActivity.ACTION_QUICK_ENTRY, 1))
        }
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
        private var shared: WidgetArt? = null

        private fun art(context: Context): WidgetArt = shared ?: run {
            fun face(file: String, axes: String, fallback: Typeface) =
                Typeface.Builder(context.assets, "flutter_assets/assets/fonts/$file")
                    .setFontVariationSettings(axes).build() ?: fallback
            WidgetArt(
                serif = face("SourceSerif4.ttf", "'opsz' 40, 'wght' 400", Typeface.SERIF),
                sans = face("Geist.ttf", "'wght' 400", Typeface.SANS_SERIF),
                sansMedium = face("Geist.ttf", "'wght' 500", Typeface.DEFAULT_BOLD),
            ).also { shared = it }
        }
    }
}

/** Night, wide. Keeps the first widget's name, so one already placed carries on. */
class SpendWidgetProvider : SpendWidget(WidgetStyle.NIGHT)
class NightSmallWidget : SpendWidget(WidgetStyle.NIGHT)
class BlushWidget : SpendWidget(WidgetStyle.BLUSH)
class BlushSmallWidget : SpendWidget(WidgetStyle.BLUSH)
class WeekWidget : SpendWidget(WidgetStyle.WEEK)
class WeekSmallWidget : SpendWidget(WidgetStyle.WEEK)
class BarWidget : SpendWidget(WidgetStyle.BAR)
