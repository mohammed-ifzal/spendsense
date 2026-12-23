package com.financetracker.finance_tracker

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Bundle
import android.view.View
import android.widget.FrameLayout
import java.io.File

/**
 * Debug builds only: writes a picture of every widget, with made-up numbers and at
 * several sizes, to files/widgets. The launcher shows the same layouts.
 *   adb shell am start -n <package>.debug/com.financetracker.finance_tracker.WidgetPreviewActivity
 */
class WidgetPreviewActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val out = File(filesDir, "widgets").apply { mkdirs() }
        val account = intent.getStringExtra("account") ?: "Spending"
        fun data(safe: Long? = 90038, balance: Long = 845250, hidden: Boolean = false,
                 week: List<Long> = listOf(29000, 4000, 132500, 0, 8000, 45000, 30000)) =
            WidgetData(account, safe, balance, week, listOf("T", "F", "S", "S", "M", "T", "W"), hidden, getString(R.string.widget_empty))
        val cases = mapOf(
            "" to data(), "-hidden" to data(hidden = true), "-empty" to data(safe = null),
            "-big" to data(123456789, -123456789), "-fresh" to data(0, 0, week = List(7) { 0L }),
        )
        val widgets = listOf(
            Triple("night_wide", SpendWidgetProvider(), 328 to 139), Triple("night_small", NightSmallWidget(), 156 to 156),
            Triple("blush_wide", BlushWidget(), 328 to 139), Triple("blush_small", BlushSmallWidget(), 156 to 156),
            Triple("week_wide", WeekWidget(), 328 to 139), Triple("week_small", WeekSmallWidget(), 156 to 156),
            Triple("bar", BarWidget(), 328 to 72),
        )
        for ((name, widget, usual) in widgets) for ((case, d) in cases) for (size in listOf(usual,
            usual.first to usual.second - 20, usual.first + 30 to usual.second + 60)) {
            val density = resources.displayMetrics.density
            val w = (size.first * density).toInt()
            val h = (size.second * density).toInt()
            val view = widget.build(this, d, size.first.toFloat()).apply(this, FrameLayout(this))
            view.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
            view.layout(0, 0, w, h)
            val picture = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            view.draw(Canvas(picture))
            val tag = if (size == usual) "" else "@${size.first}x${size.second}"
            File(out, "$name$case$tag.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        File(out, "done").writeText("ok")
        finish()
    }
}
