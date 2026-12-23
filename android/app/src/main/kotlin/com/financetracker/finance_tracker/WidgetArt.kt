package com.financetracker.finance_tracker

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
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

/**
 * Draws the home-screen widgets. A widget can't use the app's fonts or charts, so
 * each one is a picture made at the size the launcher gives it. No Android context
 * in here, so the same code also draws the preview pictures.
 */
class WidgetArt(private val serif: Typeface, private val sans: Typeface, private val sansMedium: Typeface) {

    private class Look(
        val top: Int, val bottom: Int, val edge: Int, val text: Int, val muted: Int,
        val bar: Int, val today: Int, val button: Int, val onButton: Int,
    )

    private val night = Look(
        0xFF2A1A23.toInt(), 0xFF0A0608.toInt(), 0xFF40313A.toInt(), 0xFFF5EDEF.toInt(), 0xFFB7A7AE.toInt(),
        0xFF5A4650.toInt(), 0xFFF0A8B8.toInt(), 0xFFF0A8B8.toInt(), 0xFF2A1620.toInt(),
    )
    private val blush = Look(
        0xFFF8C6D0.toInt(), 0xFFE394A6.toInt(), 0xFFFFE3E9.toInt(), 0xFF2A1620.toInt(), 0xFF5C2F40.toInt(),
        0x662A1620, 0xFF2A1620.toInt(), 0xFF2A1620.toInt(), 0xFFF8C6D0.toInt(),
    )

    /** Where the Log button is, in dp from the bottom right corner of a [w] x [h] dp widget. */
    class Button(val width: Float, val height: Float, val right: Float, val bottom: Float)

    fun button(style: WidgetStyle, w: Float, h: Float): Button {
        val pad = pad(style, w, h)
        return when {
            style == WidgetStyle.BAR -> Button(92f, 44f, pad, (h - 44f) / 2)
            style == WidgetStyle.WEEK -> Button(if (wide(w)) 92f else 44f, 44f, pad - 2, h - 44f - pad + 2)
            wide(w) -> Button(92f, 44f, pad, pad)
            else -> Button(44f, 44f, pad - 2, pad - 2)
        }
    }

    fun draw(style: WidgetStyle, data: WidgetData, widthPx: Int, heightPx: Int, density: Float): Bitmap {
        val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(density, density)
        val w = widthPx / density
        val h = heightPx / density
        val look = if (style == WidgetStyle.BLUSH) blush else night
        val radius = minOf(26f, h / 2)
        val card = RectF(0f, 0f, w, h)
        val shape = Path().apply { addRoundRect(card, radius, radius, Path.Direction.CW) }
        canvas.save()
        canvas.clipPath(shape)
        canvas.drawPaint(Paint().apply {
            shader = LinearGradient(0f, 0f, w * 0.25f, h, look.top, look.bottom, Shader.TileMode.CLAMP)
        })
        when (style) {
            WidgetStyle.BAR -> bar(canvas, look, data, w, h)
            WidgetStyle.WEEK -> week(canvas, look, data, w, h)
            else -> today(canvas, look, data, w, h, style)
        }
        canvas.restore()
        // A lit top edge that fades out, instead of a flat outline.
        val line = RectF(0.5f, 0.5f, w - 0.5f, h - 0.5f)
        canvas.drawRoundRect(line, radius - 0.5f, radius - 0.5f, stroke(look.edge, 1f).apply {
            shader = LinearGradient(0f, 0f, 0f, h, look.edge, look.edge and 0x00FFFFFF or 0x33000000, Shader.TileMode.CLAMP)
        })
        button(canvas, look, button(style, w, h), w, h, label = style == WidgetStyle.BAR || wide(w))
        return bitmap
    }

    // ── The designs ────────────────────────────────────────────────────

    /** Night and Blush: the number first, balance under it, the week as a small strip. */
    private fun today(c: Canvas, look: Look, d: WidgetData, w: Float, h: Float, style: WidgetStyle) {
        val pad = pad(style, w, h)
        val button = button(style, w, h)
        if (wide(w)) {
            val split = w * 0.60f
            val room = split - pad - 8
            text(c, LABEL, pad, pad + 11, room, sans, 13f, look.muted)
            if (d.safe == null) return empty(c, look, d, pad, pad + 36, w - 2 * pad)
            val size = minOf(50f, h * 0.33f)
            val base = pad + 20 + size * 0.86f
            amount(c, look, d, d.safe, pad, base, room, size)
            pair(c, look, d, pad, h - pad, room)
            strip(c, look, d, RectF(split + 4, pad + 2, w - pad, h - pad - button.height - 12), letters = true)
        } else {
            text(c, LABEL, pad, pad + 10, w - 2 * pad, sans, 12.5f, look.muted)
            if (d.safe == null) return empty(c, look, d, pad, pad + 34, w - 2 * pad)
            val size = minOf(38f, h * 0.24f)
            val base = pad + 17 + size * 0.88f
            amount(c, look, d, d.safe, pad, base, w - 2 * pad, size)
            // On a small cell this line sits next to the button, not above it.
            val beside = base + 24 > h - button.bottom - button.height
            text(c, "${d.account} ${plain(d, d.balance)}", pad, base + 20,
                w - 2 * pad - (if (beside) button.width + 4 else 0f), sans, 12.5f, look.muted, rupees(d, d.balance))
            val top = maxOf(base + 32, h - pad - 38)
            strip(c, look, d, RectF(pad, top, w - pad - button.width - 14, h - pad), letters = false)
        }
    }

    /** Week: the last seven days fill the bottom of the card, edge to edge. */
    private fun week(c: Canvas, look: Look, d: WidgetData, w: Float, h: Float) {
        val pad = pad(WidgetStyle.WEEK, w, h)
        val button = button(WidgetStyle.WEEK, w, h)
        val room = w - 2 * pad - button.width - 8
        if (wide(w)) {
            text(c, LABEL, pad, pad + 11, room, sans, 13f, look.muted)
        } else {
            text(c, "Safe to", pad, pad + 9, room, sans, 12.5f, look.muted)
            text(c, "spend today", pad, pad + 25, room, sans, 12.5f, look.muted)
        }
        if (d.safe == null) return empty(c, look, d, pad, pad + 58, w - 2 * pad)
        val size = if (wide(w)) minOf(44f, h * 0.29f) else minOf(34f, h * 0.22f)
        val base = pad + (if (wide(w)) 17 else 32) + size * 0.9f
        amount(c, look, d, d.safe, pad, base, if (wide(w)) room else w - 2 * pad, size)
        text(c, "${d.account} ${plain(d, d.balance)}", pad, base + 19, w - 2 * pad, sans, 12.5f, look.muted,
            rupees(d, d.balance))
        val area = RectF(0f, minOf(base + 32, h - 26), w, h)
        val gap = 3f
        val each = (w - gap * 6) / 7
        val most = maxOf(1L, d.week.max())
        d.week.forEachIndexed { i, spent ->
            val share = if (d.hidden) 0.35f else spent.toFloat() / most
            val tall = maxOf(5f, area.height() * share)
            val left = i * (each + gap)
            val path = Path().apply {
                addRoundRect(RectF(left, h - tall, left + each, h + 10), 5f, 5f, Path.Direction.CW)
            }
            val today = i == 6
            c.drawPath(path, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(0f, h - tall, 0f, h,
                    if (today) look.today else 0xFF5E4653.toInt(),
                    if (today) 0xFFC9788C.toInt() else 0xFF38262F.toInt(), Shader.TileMode.CLAMP)
            })
        }
    }

    /** One row high: the number, the balance and Log. */
    private fun bar(c: Canvas, look: Look, d: WidgetData, w: Float, h: Float) {
        val pad = pad(WidgetStyle.BAR, w, h)
        val room = w - 2 * pad - 92 - 12
        val top = h / 2 - 22
        if (d.safe == null) return empty(c, look, d, pad, h / 2 - 2, room)
        text(c, LABEL, pad, top + 9, room, sans, 12f, look.muted)
        val end = amount(c, look, d, d.safe, pad, top + 40, room * 0.62f, 30f)
        val left = end + 16
        if (pad + room - left > 60) {
            c.drawLine(left - 8, top + 20, left - 8, top + 41, stroke(look.edge, 1f))
            text(c, d.account, left, top + 27, pad + room - left, sans, 11.5f, look.muted)
            text(c, plain(d, d.balance), left, top + 41, pad + room - left, sansMedium, 12.5f, look.text,
                rupees(d, d.balance))
        }
    }

    // ── Pieces ─────────────────────────────────────────────────────────

    /** "Daily balance ₹18,452.50" on one baseline, the amount stronger. */
    private fun pair(c: Canvas, look: Look, d: WidgetData, x: Float, y: Float, room: Float) {
        text(c, "${d.account} balance", x, y - 19, room, sans, 12.5f, look.muted)
        text(c, plain(d, d.balance), x, y - 1, room, sansMedium, 15f, look.text, rupees(d, d.balance))
    }

    private fun empty(c: Canvas, look: Look, d: WidgetData, x: Float, y: Float, room: Float) {
        // Two lines at most, broken at a space.
        val p = paint(sansMedium, 15f, look.text)
        val words = d.emptyText.split(' ')
        var line = ""
        var at = y
        for (word in words) {
            val next = if (line.isEmpty()) word else "$line $word"
            if (p.measureText(next) > room && line.isNotEmpty()) {
                c.drawText(line, x, at, p)
                at += 20
                line = word
            } else {
                line = next
            }
        }
        c.drawText(line, x, at, p)
    }

    /** The serif amount with a small ₹ and paise. Shrinks to fit. Returns where it ends. */
    private fun amount(c: Canvas, look: Look, d: WidgetData, paise: Long, x: Float, base: Float, room: Float, size: Float): Float {
        if (d.hidden) {
            val r = size * 0.115f
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = look.text }
            for (i in 0..3) c.drawCircle(x + r + i * r * 3.6f, base - size * 0.32f, r, p)
            return x + r * 12.8f
        }
        val sign = "₹"
        val whole = grouped(paise / 100)
        val part = "." + (paise % 100).toString().padStart(2, '0')
        var s = size
        fun width(at: Float) = paint(serif, at * 0.47f, 0).measureText(sign) + at * 0.07f +
            paint(serif, at, 0).measureText(whole) + paint(serif, at * 0.47f, 0).measureText(part)
        if (width(s) > room) s *= room / width(s)
        val small = paint(serif, s * 0.47f, look.muted)
        val large = paint(serif, s, look.text)
        var at = x
        c.drawText(sign, at, base, small)
        at += small.measureText(sign) + s * 0.07f
        c.drawText(whole, at, base, large)
        at += large.measureText(whole)
        c.drawText(part, at, base, small)
        return at + small.measureText(part)
    }

    private fun strip(c: Canvas, look: Look, d: WidgetData, area: RectF, letters: Boolean) {
        val bottom = if (letters) area.bottom - 15 else area.bottom
        val step = area.width() / 7
        val thick = minOf(if (letters) 11f else 7f, step * 0.62f)
        val most = maxOf(1L, d.week.max())
        d.week.forEachIndexed { i, spent ->
            val today = i == 6
            val x = if (letters) area.left + step * i + (step - thick) / 2 else area.left + (area.width() - thick) / 6 * i
            val share = if (d.hidden) 0.35f else spent.toFloat() / most
            val tall = maxOf(3f, (bottom - area.top) * share)
            c.drawRoundRect(RectF(x, bottom - tall, x + thick, bottom), 2.5f, 2.5f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { color = if (today) look.today else look.bar })
            if (letters) {
                val p = paint(if (today) sansMedium else sans, 10.5f, if (today) look.today else look.muted)
                c.drawText(d.days[i], x + (thick - p.measureText(d.days[i])) / 2, area.bottom - 1, p)
            }
        }
    }

    private fun button(c: Canvas, look: Look, b: Button, w: Float, h: Float, label: Boolean) {
        val r = RectF(w - b.right - b.width, h - b.bottom - b.height, w - b.right, h - b.bottom)
        val corner = if (label) 15f else b.height / 2
        c.drawRoundRect(r, corner, corner, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = look.button })
        val ink = stroke(look.onButton, 2.2f).apply { strokeCap = Paint.Cap.ROUND }
        val p = paint(sansMedium, 15f, look.onButton)
        val x = if (label) r.centerX() - (14 + 8 + p.measureText("Log")) / 2 + 7 else r.centerX()
        c.drawLine(x - 6.5f, r.centerY(), x + 6.5f, r.centerY(), ink)
        c.drawLine(x, r.centerY() - 6.5f, x, r.centerY() + 6.5f, ink)
        if (label) c.drawText("Log", x + 15, r.centerY() + 5.3f, p)
    }

    private fun text(c: Canvas, s: String, x: Float, y: Float, room: Float, face: Typeface, size: Float, colour: Int, short: String? = null) {
        val p = paint(face, size, colour)
        if (short != null && p.measureText(s) * 0.85f > room) {
            // An amount: whole rupees instead, as small as it takes, never cut off.
            p.textSize = size * minOf(1f, room / p.measureText(short) * 0.99f)
            return c.drawText(short, x, y, p)
        }
        val full = p.measureText(s)
        if (full > room) p.textSize = maxOf(size * 0.62f, size * room / full * 0.99f)
        if (p.measureText(s) <= room) return c.drawText(s, x, y, p)
        var end = s.length
        while (end > 1 && p.measureText(s.substring(0, end).trimEnd() + "…") > room) end--
        c.drawText(s.substring(0, end).trimEnd() + "…", x, y, p)
    }

    private fun plain(d: WidgetData, paise: Long) = if (d.hidden) "••••" else money(paise)

    private fun rupees(d: WidgetData, paise: Long) = plain(d, paise).substringBefore('.')

    private fun paint(face: Typeface, size: Float, colour: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = face
        textSize = size
        color = colour
        isSubpixelText = true
        fontFeatureSettings = "'lnum', 'tnum'"
    }

    private fun stroke(colour: Int, width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.style = Paint.Style.STROKE
        strokeWidth = width
        color = colour
    }

    private fun pad(style: WidgetStyle, w: Float, h: Float) =
        if (style == WidgetStyle.BAR) 20f else if (wide(w)) 20f else 16f

    companion object {
        const val LABEL = "Safe to spend today"

        fun wide(w: Float) = w >= 240

        fun money(paise: Long): String {
            val a = Math.abs(paise)
            return (if (paise < 0) "−₹" else "₹") + grouped(a / 100) + "." + (a % 100).toString().padStart(2, '0')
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
