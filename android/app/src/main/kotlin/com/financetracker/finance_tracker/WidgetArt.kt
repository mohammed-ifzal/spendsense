package com.financetracker.finance_tracker

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface

/** What every widget shows, worked out for today. Amounts are in paise. */
class WidgetData(
    val account: String,
    /** Null when nothing has been pushed yet, or it is from an earlier month. */
    val safe: Long?,
    val balance: Long,
    /** Spent on the seven days ending today, oldest first. */
    val week: List<Long>,
    /** First letters of those days. */
    val days: List<String>,
    val hidden: Boolean,
    val emptyText: String,
)

enum class WidgetStyle { NIGHT, BLUSH, WEEK, BAR }

/** Text colours of a widget. Its surfaces are in res/drawable. */
class WidgetInk(val text: Int, val muted: Int, val today: Int, val onButton: Int)

/**
 * The words and numbers on the home-screen widgets. A widget can't use the app's
 * fonts, so each piece of text is a small picture made at the screen's own
 * density and shown pixel for pixel. Everything else is ordinary layout, so
 * nothing is stretched whatever size the launcher picks.
 */
class WidgetArt(
    private val serif: Typeface,
    private val sans: Typeface,
    private val sansMedium: Typeface,
    private val density: Float,
) {
    /** "Safe to spend today" and the amount; with [balance] also the account under it. */
    fun headline(d: WidgetData, ink: WidgetInk, size: Float, room: Float, twoLines: Boolean, balance: Boolean): Bitmap {
        val label = if (twoLines) listOf("Safe to", "spend today") else listOf(LABEL)
        val labelSize = if (size > 38) 13.5f else 12.5f
        val step = labelSize + 3.5f
        if (d.safe == null) {
            val lines = wrap(d.emptyText, room, 15f)
            return piece(room, step * label.size + 8 + 20f * lines.size) { c ->
                label.forEachIndexed { i, s -> text(c, s, 0f, labelSize + step * i, room, sans, labelSize, ink.muted) }
                lines.forEachIndexed { i, s -> text(c, s, 0f, step * label.size + 20 + 20 * i, room, sansMedium, 15f, ink.text) }
            }
        }
        val fit = fitted(d, d.safe, size, room)
        val base = step * label.size + 2 + size * 0.86f
        val line = "${d.account} ${amountText(d, d.balance)}"
        return piece(
            maxOf(label.maxOf { width(it, sans, labelSize) }, amountWidth(d, d.safe, fit), if (balance) minOf(room, width(line, sans, 13f)) else 0f),
            base + if (balance) 26f else size * 0.16f,
        ) { c ->
            label.forEachIndexed { i, s -> text(c, s, 0f, labelSize + step * i, room, sans, labelSize, ink.muted) }
            amount(c, d, d.safe, 0f, base, fit, ink)
            if (balance) text(c, line, 0f, base + 21, room, sans, 13f, ink.muted, "${d.account} ${rupees(d, d.balance)}")
        }
    }

    /** "Daily balance" over the amount. */
    fun balance(d: WidgetData, ink: WidgetInk, room: Float): Bitmap {
        val name = "${d.account} balance"
        val sum = amountText(d, d.balance)
        return piece(minOf(room, maxOf(width(name, sans, 12.5f), width(sum, sansMedium, 16f))), 38f) { c ->
            text(c, name, 0f, 13f, room, sans, 12.5f, ink.muted)
            text(c, sum, 0f, 33f, room, sansMedium, 16f, ink.text, rupees(d, d.balance))
        }
    }

    /** The + of the Log button, with the word when there is room. */
    fun log(ink: WidgetInk, word: Boolean): Bitmap {
        val w = if (word) 22 + width("Log", sansMedium, 15.5f) else 16f
        return piece(w, 20f) { c ->
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 2.2f
                strokeCap = Paint.Cap.ROUND
                color = ink.onButton
            }
            c.drawLine(1.5f, 10f, 14.5f, 10f, p)
            c.drawLine(8f, 3.5f, 8f, 16.5f, p)
            if (word) text(c, "Log", 22f, 15.5f, 60f, sansMedium, 15.5f, ink.onButton)
        }
    }

    fun letter(s: String, ink: WidgetInk, today: Boolean): Bitmap {
        val face = if (today) sansMedium else sans
        return piece(width(s, face, 11f), 13f) { c ->
            text(c, s, 0f, 11f, 20f, face, 11f, if (today) ink.today else ink.muted)
        }
    }

    // ── Pieces ─────────────────────────────────────────────────────────

    private fun piece(w: Float, h: Float, draw: (Canvas) -> Unit): Bitmap {
        val bitmap = Bitmap.createBitmap(
            Math.ceil((w + 2) * density.toDouble()).toInt(), Math.ceil(h * density.toDouble()).toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(density, density)
        draw(canvas)
        return bitmap
    }

    private fun wrap(s: String, room: Float, size: Float): List<String> {
        val lines = mutableListOf("")
        for (word in s.split(' ')) {
            val next = if (lines.last().isEmpty()) word else "${lines.last()} $word"
            if (width(next, sansMedium, size) > room && lines.last().isNotEmpty()) lines.add(word) else lines[lines.size - 1] = next
        }
        return lines
    }

    private fun amountWidth(d: WidgetData, paise: Long, s: Float): Float =
        if (d.hidden) s * 1.48f
        else width("₹", serif, s * 0.47f) + s * 0.07f + width(grouped(paise / 100), serif, s) + width(cents(paise), serif, s * 0.47f)

    private fun fitted(d: WidgetData, paise: Long, size: Float, room: Float): Float {
        val w = amountWidth(d, paise, size)
        return if (w > room) size * room / w else size
    }

    /** The serif amount with a small ₹ and paise, or four dots. */
    private fun amount(c: Canvas, d: WidgetData, paise: Long, x: Float, base: Float, s: Float, ink: WidgetInk) {
        if (d.hidden) {
            val r = s * 0.115f
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ink.text }
            for (i in 0..3) c.drawCircle(x + r + i * r * 3.6f, base - s * 0.32f, r, p)
            return
        }
        val small = paint(serif, s * 0.47f, ink.muted)
        val large = paint(serif, s, ink.text)
        var at = x
        c.drawText("₹", at, base, small)
        at += small.measureText("₹") + s * 0.07f
        c.drawText(grouped(paise / 100), at, base, large)
        at += large.measureText(grouped(paise / 100))
        c.drawText(cents(paise), at, base, small)
    }

    /** Shrinks to fit. [short] is used first when given: an amount is never cut off. */
    private fun text(c: Canvas, s: String, x: Float, y: Float, room: Float, face: Typeface, size: Float, colour: Int, short: String? = null) {
        val p = paint(face, size, colour)
        val shown = if (short != null && p.measureText(s) * 0.85f > room) short else s
        val full = p.measureText(shown)
        if (full > room) p.textSize = size * room / full * 0.99f
        c.drawText(shown, x, y, p)
    }

    private fun width(s: String, face: Typeface, size: Float) = paint(face, size, 0).measureText(s)

    private fun paint(face: Typeface, size: Float, colour: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = face
        textSize = size
        color = colour
        // Exact letter widths: rounded ones look uneven at small sizes.
        isSubpixelText = true
        isLinearText = true
        hinting = Paint.HINTING_OFF
        fontFeatureSettings = "'lnum', 'tnum'"
    }

    private fun amountText(d: WidgetData, paise: Long) = if (d.hidden) "••••" else money(paise)
    private fun rupees(d: WidgetData, paise: Long) = amountText(d, paise).substringBefore('.')

    companion object {
        const val LABEL = "Safe to spend today"
        val NIGHT = WidgetInk(0xFFF5EDEF.toInt(), 0xFFBBABB2.toInt(), 0xFFF0A8B8.toInt(), 0xFF2A1620.toInt())
        val BLUSH = WidgetInk(0xFF2A1620.toInt(), 0xFF5C2F40.toInt(), 0xFF2A1620.toInt(), 0xFFF8C6D0.toInt())

        /** Bar heights out of 10,000. A day with nothing spent is a low stub. */
        fun levels(week: List<Long>): List<Int> {
            val most = maxOf(1L, week.max())
            return week.map { if (it <= 0) 600 else maxOf(1200, (it * 10000 / most).toInt()) }
        }

        private fun cents(paise: Long) = "." + (paise % 100).toString().padStart(2, '0')

        fun money(paise: Long): String {
            val a = Math.abs(paise)
            return (if (paise < 0) "−₹" else "₹") + grouped(a / 100) + cents(a)
        }

        /** Indian grouping: 12,34,567. */
        fun grouped(rupees: Long): String {
            val s = rupees.toString()
            if (s.length <= 3) return s
            val head = s.dropLast(3).reversed().chunked(2).joinToString(",").reversed()
            return "$head,${s.takeLast(3)}"
        }
    }
}
