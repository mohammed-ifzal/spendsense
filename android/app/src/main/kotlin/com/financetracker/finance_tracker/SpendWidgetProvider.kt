package com.financetracker.finance_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Calendar

/**
 * Home-screen widget: spending balance, today's spending and a Log button that
 * opens the same quick entry as the tile. Values are pushed by the app
 * (lib/services/widget_service.dart); the widget never uses the network.
 */
class SpendWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, build(context, widgetData))
        }
    }

    private fun build(context: Context, data: SharedPreferences): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.spend_widget)
        val whole = data.getString("whole", null)
        val hidden = data.getBoolean("hidden", false)

        views.setTextViewText(
            R.id.widget_title,
            data.getString("title", null) ?: context.getString(R.string.widget_name),
        )
        when {
            whole == null -> {
                views.setViewVisibility(R.id.widget_amount, View.GONE)
                views.setViewVisibility(R.id.widget_dots, View.GONE)
                views.setTextViewText(R.id.widget_note, context.getString(R.string.widget_empty))
            }
            hidden -> {
                views.setViewVisibility(R.id.widget_amount, View.GONE)
                views.setViewVisibility(R.id.widget_dots, View.VISIBLE)
                views.setTextViewText(R.id.widget_note, context.getString(R.string.widget_hidden))
            }
            else -> {
                val sign = if (data.getBoolean("negative", false)) "−₹" else "₹"
                val part = data.getString("part", null) ?: "00"
                views.setViewVisibility(R.id.widget_dots, View.GONE)
                views.setViewVisibility(R.id.widget_amount, View.VISIBLE)
                views.setImageViewBitmap(R.id.widget_amount, drawAmount(context, sign, whole, ".$part"))
                views.setContentDescription(R.id.widget_amount, "$sign$whole.$part")
                // Yesterday's figure must not pass for today's.
                val spent = data.getString("spent", null)
                views.setTextViewText(
                    R.id.widget_note,
                    if (spent != null && data.getString("day", null) == today()) spent
                    else context.getString(R.string.widget_none_today),
                )
            }
        }

        views.setOnClickPendingIntent(R.id.widget_log, open(context, MainActivity.ACTION_QUICK_ENTRY, 1))
        views.setOnClickPendingIntent(R.id.widget_root, open(context, Intent.ACTION_MAIN, 2))
        return views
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

    private fun today(): String = Calendar.getInstance().let {
        "${it[Calendar.YEAR]}-${it[Calendar.MONTH] + 1}-${it[Calendar.DAY_OF_MONTH]}"
    }

    /** A widget can't use the app's fonts, so the amount is drawn: small muted ₹ and paise. */
    private fun drawAmount(context: Context, sign: String, whole: String, part: String): Bitmap {
        val density = context.resources.displayMetrics.density
        val serif = Typeface.Builder(context.assets, "flutter_assets/assets/fonts/SourceSerif4.ttf")
            .setFontVariationSettings("'opsz' 40, 'wght' 400")
            .build() ?: Typeface.SERIF
        fun paint(size: Float, colour: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = serif
            textSize = size * density
            color = context.getColor(colour)
            fontFeatureSettings = "'lnum', 'tnum'"
        }
        val large = paint(40f, R.color.widget_text)
        val small = paint(40f * 0.47f, R.color.widget_muted)
        val gap = 3 * density
        val signWidth = small.measureText(sign) + gap
        val wholeWidth = large.measureText(whole)
        val width = signWidth + wholeWidth + small.measureText(part)
        val bitmap = Bitmap.createBitmap(
            (width + 2 * density).toInt(), (48 * density).toInt(), Bitmap.Config.ARGB_8888)
        val baseline = 37 * density
        Canvas(bitmap).apply {
            drawText(sign, 0f, baseline, small)
            drawText(whole, signWidth, baseline, large)
            drawText(part, signWidth + wholeWidth, baseline, small)
        }
        return bitmap
    }
}
