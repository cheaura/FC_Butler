package com.panenka.app.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Build
import android.text.TextPaint
import android.text.TextUtils

// 홈 화면 위젯 그림 (2026-12-23)
//   위젯 한 장을 통째로 그림 한 장으로 그린다 — 매크로 미니모드와 같은 색 체계
//   (어두운 바탕 + 등급 색 빗금 판 + 등급 강조색). 크기는 dp 기준 치수에 배율을 곱해 맞춘다.

enum class WidgetKind(val baseW: Float, val baseH: Float) {
    SMALL(158f, 158f), MEDIUM(338f, 158f), LARGE(338f, 354f)
}

class WidgetPainter(context: Context) {
    private val base = Color.parseColor("#131217")
    private val mute = Color.parseColor("#A6A3B0")
    private val lose = Color.parseColor("#E0706F")
    private val white = Color.WHITE

    // 등급 색: 판 위 · 가운데 · 아래 · 글자색 · 강조색
    private val tiers = mapOf(
        "슈퍼챔피언스" to intArrayOf(c("#1C1812"), c("#16130F"), c("#0C0C0B"), c("#F5E5AD"), c("#E9C766")),
        "챔피언스" to intArrayOf(c("#54295B"), c("#472250"), c("#31173C"), c("#F2DEF0"), c("#DE93EC")),
        "마스터" to intArrayOf(c("#127040"), c("#0E5E35"), c("#093D21"), c("#8CF0B4"), c("#63E59D")),
        "월드클래스" to intArrayOf(c("#38296E"), c("#2E225F"), c("#1E1745"), c("#D8D2F5"), c("#AC9FFF")),
        "프로" to intArrayOf(c("#86571A"), c("#714815"), c("#4A2E0C"), c("#F7DB80"), c("#F6BC52")),
        "챌린저" to intArrayOf(c("#1E736D"), c("#19605B"), c("#123F3B"), c("#C9F5EA"), c("#55DCCD")),
        "기타" to intArrayOf(c("#243C3D"), c("#1E3334"), c("#142425"), c("#FCFCF7"), c("#9AD8D2")),
    )

    // 감독명 랭킹에서 등급 색이 없을 때(랭킹 밖 · 찾을 수 없음 · 지정 안 함) 쓰는 무채색 판
    private val plain = intArrayOf(c("#3A3A44"), c("#30303A"), c("#202028"), c("#E6E4EC"), c("#C9C6D2"))

    private val numFace: Typeface = try {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/BarlowCondensed-SemiBold.ttf")
    } catch (e: Exception) {
        Typeface.DEFAULT_BOLD
    }
    private val bold: Typeface = Typeface.DEFAULT_BOLD
    private val medium: Typeface =
        if (Build.VERSION.SDK_INT >= 28) Typeface.create(Typeface.DEFAULT, 500, false) else Typeface.DEFAULT
    private val regular: Typeface = Typeface.DEFAULT

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val text = TextPaint(Paint.ANTI_ALIAS_FLAG)
    private var u = 1f   // 1dp가 몇 픽셀인지 (배율 포함)

    private fun c(hex: String): Int = Color.parseColor(hex)
    private fun alpha(color: Int, a: Float): Int = Color.argb((a * 255).toInt(), Color.red(color), Color.green(color), Color.blue(color))

    /** 위젯 한 장을 그린다. widthPx·heightPx는 그림 크기, density는 1dp의 픽셀 수. */
    /** manager: 그릴 감독 — 넘겨 보는 묶음에서는 그 장의 감독을 준다 (안 주면 맨 앞 감독, 매크로 계정이면 null) */
    fun paint(
        kind: WidgetKind, widthPx: Int, heightPx: Int, density: Float, snap: WidgetSnapshot, account: WidgetAccount?,
        manager: WidgetManager? = snap.manager,
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(widthPx.coerceAtLeast(8), heightPx.coerceAtLeast(8), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val w = bitmap.width.toFloat()
        val h = bitmap.height.toFloat()
        // 기준 치수 대비 배율 (가로·세로 중 작은 쪽) — 글자와 간격을 이 배율로 키우거나 줄인다
        u = minOf(w / kind.baseW, h / kind.baseH)
        val radius = 22f * u
        val clip = Path().apply { addRoundRect(RectF(0f, 0f, w, h), radius, radius, Path.Direction.CW) }
        canvas.save()
        canvas.clipPath(clip)
        when {
            manager != null -> drawManager(canvas, kind, w, h, snap, manager)
            account == null -> drawNotice(canvas, w, h, snap)
            kind == WidgetKind.SMALL -> drawSmall(canvas, w, h, snap, account)
            kind == WidgetKind.MEDIUM -> drawMedium(canvas, w, h, snap, account)
            else -> drawLarge(canvas, w, h, snap, account)
        }
        canvas.restore()
        // 가장자리 가는 선
        line.pathEffect = null
        line.strokeWidth = 1f * u
        line.color = alpha(white, 0.12f)
        canvas.drawRoundRect(RectF(0.5f * u, 0.5f * u, w - 0.5f * u, h - 0.5f * u), radius, radius, line)
        return bitmap
    }

    // ───────────────────────────────────────────── 공통 조각

    private fun tier(account: WidgetAccount?): IntArray = tiers[account?.tierKey ?: "기타"] ?: tiers.getValue("기타")

    /** 등급 색 판: 세로 그라데이션 + 오른쪽 위로 올라가는 빗금 */
    private fun band(canvas: Canvas, rect: RectF, colors: IntArray) {
        fill.color = Color.BLACK   // 앞서 쓴 반투명 값이 남아 있으면 판이 비쳐 보인다 — 불투명으로 되돌린다
        fill.shader = LinearGradient(0f, rect.top, 0f, rect.bottom, intArrayOf(colors[0], colors[1], colors[2]), floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP)
        canvas.drawRect(rect, fill)
        fill.shader = null
        canvas.save()
        canvas.clipRect(rect)
        line.pathEffect = null
        line.color = alpha(white, 0.05f)
        line.strokeWidth = 5.7f * u
        val step = 16f * u
        var x = rect.left - rect.height() - step
        while (x < rect.right + step) {
            canvas.drawLine(x, rect.bottom + 2f * u, x + rect.height() + 4f * u, rect.top - 2f * u, line)
            x += step
        }
        canvas.restore()
    }

    private fun set(face: Typeface, sizeDp: Float, color: Int, align: Paint.Align = Paint.Align.LEFT) {
        text.typeface = face
        text.textSize = sizeDp * u
        text.color = color
        text.textAlign = align
    }

    /** 세로 가운데가 cy에 오게 글자를 쓴다. 지금 정렬 기준으로 쓴 글자의 폭을 돌려준다. */
    private fun write(canvas: Canvas, value: String, x: Float, cy: Float, maxWidth: Float = Float.MAX_VALUE): Float {
        val shown = if (maxWidth < Float.MAX_VALUE) TextUtils.ellipsize(value, text, maxWidth.coerceAtLeast(1f), TextUtils.TruncateAt.END).toString() else value
        val metrics = text.fontMetrics
        canvas.drawText(shown, x, cy - (metrics.ascent + metrics.descent) / 2f, text)
        return text.measureText(shown)
    }

    private fun measure(face: Typeface, sizeDp: Float, value: String): Float {
        text.typeface = face
        text.textSize = sizeDp * u
        return text.measureText(value)
    }

    private fun dot(canvas: Canvas, cx: Float, cy: Float, sizeDp: Float, color: Int, hollow: Boolean = false, hollowFill: Int = Color.TRANSPARENT) {
        val r = sizeDp * u / 2f
        if (hollow) {
            if (hollowFill != Color.TRANSPARENT) {
                fill.color = hollowFill
                canvas.drawCircle(cx, cy, r, fill)
            }
            line.pathEffect = null
            line.strokeWidth = 2f * u
            line.color = color
            canvas.drawCircle(cx, cy, r - 1f * u, line)
        } else {
            fill.color = color
            canvas.drawCircle(cx, cy, r, fill)
        }
    }

    /** 새로고침 버튼(동그란 화살표). 받아 오는 중이면 점 세 개. */
    private fun refreshButton(canvas: Canvas, cx: Float, cy: Float, sizeDp: Float, color: Int, busy: Boolean) {
        val r = sizeDp * u / 2f
        fill.color = alpha(white, 0.14f)
        canvas.drawCircle(cx, cy, r, fill)
        if (busy) {
            for (i in -1..1) dot(canvas, cx + i * r * 0.42f, cy, sizeDp * 0.13f, color)
            return
        }
        val k = sizeDp * 0.54f * u / 24f   // 24칸 기준 그림을 버튼 크기에 맞춘다
        line.pathEffect = null
        line.color = color
        line.strokeWidth = 2.6f * k
        line.strokeCap = Paint.Cap.ROUND
        line.strokeJoin = Paint.Join.ROUND
        val ox = cx - 12f * k
        val oy = cy - 12f * k
        val arc = RectF(ox + 4f * k, oy + 4f * k, ox + 20f * k, oy + 20f * k)
        canvas.drawArc(arc, -7f, -310f, false, line)
        val head = Path().apply {
            moveTo(ox + 20f * k, oy + 4f * k)
            lineTo(ox + 20f * k, oy + 11f * k)
            lineTo(ox + 13f * k, oy + 11f * k)
        }
        canvas.drawPath(head, line)
        line.strokeCap = Paint.Cap.BUTT
        line.strokeJoin = Paint.Join.MITER
    }

    private fun timeLabel(snap: WidgetSnapshot, withSuffix: Boolean): String = when {
        snap.refreshing -> "받는 중"
        snap.fetchedAt.isEmpty() -> ""
        withSuffix -> "${snap.fetchedAt} 기준"
        else -> snap.fetchedAt
    }

    /** "12승 3무 5패" — 숫자는 굵고 밝게. x에서 시작해 쓴 뒤의 x를 돌려준다. */
    private fun record(canvas: Canvas, x: Float, cy: Float, sizeDp: Float, account: WidgetAccount, labelColor: Int): Float {
        var cursor = x
        val parts = listOf(account.wins.toString() to "승 ", account.draws.toString() to "무 ", account.losses.toString() to "패")
        for ((number, label) in parts) {
            set(bold, sizeDp, white)
            cursor += write(canvas, number, cursor, cy)
            set(regular, sizeDp, labelColor)
            cursor += write(canvas, label, cursor, cy)
        }
        return cursor
    }

    /** 감독명 아래 큰 점수 두 개와 가운데 점 두 개 */
    private fun scoreRow(canvas: Canvas, left: Float, right: Float, cy: Float, match: WidgetMatch, nameSize: Float, scoreSize: Float) {
        val width = right - left
        val cxL = left + width * 0.25f
        val cxR = left + width * 0.75f
        val nameY = cy - scoreSize * u * 0.5f
        val scoreY = cy + nameSize * u * 0.62f
        set(bold, nameSize, white, Paint.Align.CENTER)
        write(canvas, match.myName, cxL, nameY, width * 0.44f)
        write(canvas, match.oppName, cxR, nameY, width * 0.44f)
        set(numFace, scoreSize, white, Paint.Align.CENTER)
        write(canvas, match.myScore.toString(), cxL, scoreY)
        write(canvas, match.oppScore.toString(), cxR, scoreY)
        val cx = left + width / 2f
        dot(canvas, cx, scoreY - 6f * u, 5f, alpha(white, 0.45f))
        dot(canvas, cx, scoreY + 6f * u, 5f, alpha(white, 0.45f))
    }

    /** 경기 중이 아닐 때: 제목 · 설명, 오른쪽에 직전 경기 */
    private fun stateBlock(canvas: Canvas, left: Float, right: Float, cy: Float, account: WidgetAccount, accent: Int) {
        var textRight = right
        account.lastMatch?.let { last ->
            set(regular, 11f, mute, Paint.Align.RIGHT)
            write(canvas, "직전 경기", right, cy - 15f * u)
            set(bold, 13f, if (last.result == "패") lose else if (last.result == "승") accent else mute, Paint.Align.RIGHT)
            val resultWidth = write(canvas, last.result, right, cy + 9f * u)
            set(numFace, 30f, white, Paint.Align.RIGHT)
            val scoreWidth = write(canvas, last.score.replace(" ", "").replace(":", " : "), right - resultWidth - 6f * u, cy + 7f * u)
            textRight = right - maxOf(resultWidth + scoreWidth + 6f * u, measure(regular, 11f, "직전 경기")) - 12f * u
        }
        val hasSub = account.stateSub.isNotEmpty()
        set(bold, 21f, if (account.running && account.online) accent else white)
        write(canvas, account.stateTitle, left, if (hasSub) cy - 10f * u else cy, textRight - left)
        if (hasSub) {
            set(regular, 12f, mute)
            write(canvas, account.stateSub, left, cy + 14f * u, textRight - left)
        }
    }

    /** 맨 아래 줄: 왼쪽 전적 · 승률, 오른쪽 갱신 시각과 새로고침 버튼 */
    private fun foot(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, account: WidgetAccount?, showRecord: Boolean) {
        val cy = h - 20f * u
        val buttonCx = w - 22f * u
        refreshButton(canvas, buttonCx, cy, 24f, white, snap.refreshing)
        set(regular, 11f, mute, Paint.Align.RIGHT)
        val timeWidth = write(canvas, timeLabel(snap, true), buttonCx - 19f * u, cy)
        if (showRecord && account != null) {
            val limit = buttonCx - 19f * u - timeWidth - 8f * u
            set(regular, 11f, mute)
            var x = 14f * u
            x += write(canvas, "전적 ", x, cy)
            x = record(canvas, x, cy, 11f, account, mute)
            if (account.total > 0) {
                val rate = " · 승률 ${account.winRate}%"
                if (x + measure(regular, 11f, rate) <= limit) {
                    set(regular, 11f, mute)
                    write(canvas, rate, x, cy)
                }
            }
        }
    }

    /** 0~120분 경기 흐름 줄: 내 골(채운 점) · 상대 골(빈 점) · 지금 위치 */
    private fun flow(canvas: Canvas, left: Float, right: Float, cy: Float, match: WidgetMatch, accent: Int) {
        val px = { minute: Float -> left + (right - left) * minute.coerceIn(0f, 120f) / 120f }
        line.strokeWidth = 2f * u
        line.color = alpha(white, 0.24f)
        line.pathEffect = null
        canvas.drawLine(left, cy, px(90f), cy, line)
        line.pathEffect = DashPathEffect(floatArrayOf(4f * u, 4f * u), 0f)
        canvas.drawLine(px(90f), cy, right, cy, line)
        line.pathEffect = null
        line.strokeWidth = 1f * u
        line.color = alpha(white, 0.35f)
        for (tick in listOf(45f, 90f)) canvas.drawLine(px(tick), cy - 4f * u, px(tick), cy + 4f * u, line)
        val now = match.minute.coerceIn(0f, 120f)
        if (now > 0f) {
            line.strokeWidth = 3f * u
            line.color = accent
            canvas.drawLine(left, cy, px(now), cy, line)
        }
        for (minute in match.oppGoalMinutes) dot(canvas, px(minute), cy, 10f, c("#E9E7EE"), hollow = true, hollowFill = base)
        for (minute in match.myGoalMinutes) dot(canvas, px(minute), cy, 10f, accent)
        if (now > 0f) {
            line.strokeWidth = 2f * u
            line.color = white
            canvas.drawLine(px(now), cy - 7f * u, px(now), cy + 7f * u, line)
        }
        for ((minute, align) in listOf(0f to Paint.Align.LEFT, 45f to Paint.Align.CENTER, 90f to Paint.Align.CENTER, 120f to Paint.Align.RIGHT)) {
            set(regular, 10f, mute, align)
            write(canvas, minute.toInt().toString(), px(minute), cy + 16f * u)
        }
    }

    /** 띠에 쓰는 상태 글자 (예: 경기 중 · 후반 71분) */
    private fun stripLabel(account: WidgetAccount): String {
        val match = account.match ?: return account.shortState
        return when {
            match.phase == "승부차기" -> "경기 중 · 승부차기"
            match.phase.isNotEmpty() -> "경기 중 · ${match.phase} ${match.minute.toInt()}분"
            match.clock.isNotEmpty() -> "경기 중 · ${match.minute.toInt()}분"
            else -> "경기 중"
        }
    }

    private fun lamp(canvas: Canvas, cx: Float, cy: Float, account: WidgetAccount, colors: IntArray) {
        if (account.online && account.running) dot(canvas, cx, cy, 7f, colors[4]) else dot(canvas, cx, cy, 7f, colors[3], hollow = true)
    }

    // ───────────────────────────────────────────── 작은 위젯

    private fun drawSmall(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, account: WidgetAccount) {
        val colors = tier(account)
        val ink = colors[3]
        band(canvas, RectF(0f, 0f, w, h), colors)
        val pad = 14f * u
        // 위: 계정 이름 · 상태
        val topY = 22f * u
        set(medium, 11f, ink, Paint.Align.RIGHT)
        val stateWidth = write(canvas, account.shortState, w - pad, topY)
        lamp(canvas, w - pad - stateWidth - 9f * u, topY, account, colors)
        set(bold, 12f, ink)
        write(canvas, account.name, pad, topY, w - pad * 2 - stateWidth - 22f * u)
        // 가운데: 랭킹 점수 · 등급과 순위
        val scoreY = h * 0.47f
        if (account.score.isNotEmpty()) {
            set(numFace, 46f, white)
            val scoreWidth = write(canvas, account.score, pad, scoreY, w - pad * 2 - 16f * u)
            set(bold, 13f, ink)
            write(canvas, "점", pad + scoreWidth + 3f * u, scoreY + 10f * u)
        } else {
            set(numFace, 46f, white)
            write(canvas, "-", pad, scoreY)
        }
        val info = listOf(account.tierText, account.rank).filter { it.isNotEmpty() }.joinToString(" · ")
        set(medium, 12f, ink)
        write(canvas, info, pad, scoreY + 32f * u, w - pad * 2)
        // 아래: 전적 · 갱신 시각 · 새로고침
        val bottomY = h - 21f * u
        val buttonCx = w - 23f * u
        refreshButton(canvas, buttonCx, bottomY, 22f, ink, snap.refreshing)
        set(regular, 10f, ink, Paint.Align.RIGHT)
        val timeWidth = write(canvas, timeLabel(snap, false), buttonCx - 16f * u, bottomY)
        val limit = buttonCx - 16f * u - timeWidth - 4f * u
        if (pad + measureRecord(12f, account) <= limit) record(canvas, pad, bottomY, 12f, account, ink)
        else record(canvas, pad, bottomY, 10.5f, account, ink)
    }

    private fun measureRecord(sizeDp: Float, account: WidgetAccount): Float =
        measure(bold, sizeDp, "${account.wins}${account.draws}${account.losses}") + measure(regular, sizeDp, "승 무 패")

    // ───────────────────────────────────────────── 가로 위젯

    private fun strip(canvas: Canvas, w: Float, height: Float, account: WidgetAccount, colors: IntArray) {
        band(canvas, RectF(0f, 0f, w, height), colors)
        val cy = height / 2f
        // 오른쪽: 계정 이름 · 랭킹 점수 — 자리가 모자라면 이름만 줄이고 점수는 끝까지 보여 준다
        val scoreText = if (account.score.isNotEmpty()) " · ${account.score}점" else ""
        set(bold, 12f, colors[3], Paint.Align.RIGHT)
        val scoreWidth = write(canvas, scoreText, w - 14f * u, cy)
        val nameWidth = write(canvas, account.name, w - 14f * u - scoreWidth, cy, w * 0.5f - scoreWidth)
        val rightWidth = scoreWidth + nameWidth
        lamp(canvas, 17.5f * u, cy, account, colors)
        set(bold, 12f, colors[3])
        write(canvas, stripLabel(account), 27f * u, cy, w - 27f * u - 14f * u - rightWidth - 10f * u)
    }

    private fun drawMedium(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, account: WidgetAccount) {
        val colors = tier(account)
        canvas.drawColor(base)
        val stripH = 36f * u
        strip(canvas, w, stripH, account, colors)
        val footTop = h - 38f * u
        val cy = (stripH + footTop) / 2f
        val match = account.match
        if (match != null) scoreRow(canvas, 18f * u, w - 18f * u, cy, match, 13f, 50f)
        else stateBlock(canvas, 16f * u, w - 16f * u, cy, account, colors[4])
        foot(canvas, w, h, snap, account, true)
    }

    // ───────────────────────────────────────────── 큰 위젯

    private fun drawLarge(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, account: WidgetAccount) {
        val colors = tier(account)
        val ink = colors[3]
        val accent = colors[4]
        canvas.drawColor(base)
        // 등급 판: 계정 이름 · 등급 / 랭킹 점수 / 상태 / 순위
        val headH = 64f * u
        band(canvas, RectF(0f, 0f, w, headH), colors)
        set(bold, 11f, ink, Paint.Align.RIGHT)
        val labelWidth = write(canvas, stripLabel(account), w - 16f * u, 22f * u, w * 0.5f)
        lamp(canvas, w - 16f * u - labelWidth - 9f * u, 22f * u, account, colors)
        if (account.rank.isNotEmpty()) {
            set(medium, 12f, ink, Paint.Align.RIGHT)
            write(canvas, account.rank, w - 16f * u, 43f * u)
        }
        val title = listOf(account.name, account.tierText).filter { it.isNotEmpty() }.joinToString(" · ")
        set(bold, 12f, ink)
        write(canvas, title, 16f * u, 19f * u, w - 32f * u - labelWidth - 24f * u)
        set(numFace, 30f, white)
        val scoreWidth = write(canvas, account.score.ifEmpty { "-" }, 16f * u, 43f * u)
        if (account.score.isNotEmpty()) {
            set(bold, 12f, ink)
            write(canvas, "점", 16f * u + scoreWidth + 3f * u, 47f * u)
        }
        // 몸통: 남는 세로 공간을 네 덩어리에 고르게 나눈다
        val bodyTop = headH
        val bodyBottom = h - 38f * u
        val unit = (bodyBottom - bodyTop) / 252f   // 몸통 기준 높이 252dp(=354-64-38)의 1dp가 몇 픽셀인지
        val match = account.match
        val rowCy = bodyTop + 44f * unit
        if (match != null) {
            scoreRow(canvas, 18f * u, w - 18f * u, rowCy, match, 13f, 42f)
            flow(canvas, 20f * u, w - 20f * u, bodyTop + 100f * unit, match, accent)
        } else {
            stateBlock(canvas, 16f * u, w - 16f * u, bodyTop + 62f * unit, account, accent)
        }
        // 전적 칸 네 개
        val tileTop = bodyTop + 128f * unit
        val tileH = 56f * u
        val gap = 8f * u
        val tileW = (w - 28f * u - gap * 3) / 4f
        val tiles = listOf(
            Triple(account.wins.toString(), "승", accent), Triple(account.draws.toString(), "무", white),
            Triple(account.losses.toString(), "패", lose), Triple(if (account.total > 0) "${account.winRate}%" else "-", "승률", white),
        )
        for ((index, tile) in tiles.withIndex()) {
            val left = 14f * u + index * (tileW + gap)
            fill.color = alpha(white, 0.06f)
            canvas.drawRoundRect(RectF(left, tileTop, left + tileW, tileTop + tileH), 12f * u, 12f * u, fill)
            set(numFace, 26f, tile.third, Paint.Align.CENTER)
            write(canvas, tile.first, left + tileW / 2f, tileTop + 21f * u, tileW - 6f * u)
            set(regular, 11f, mute, Paint.Align.CENTER)
            write(canvas, tile.second, left + tileW / 2f, tileTop + 43f * u)
        }
        // 최근 20경기
        val recentTop = bodyTop + 200f * unit
        set(regular, 11f, mute)
        write(canvas, "최근 ${account.recent.size}경기", 16f * u, recentTop + 6f * u)
        val rw = account.recent.count { it == 'W' }
        val rd = account.recent.count { it == 'D' }
        val rl = account.recent.count { it == 'L' }
        var x = w - 16f * u
        for ((number, label, color) in listOf(Triple(rl, "패", lose), Triple(rd, "무 ", white), Triple(rw, "승 ", accent))) {
            set(regular, 11f, mute, Paint.Align.RIGHT)
            x -= write(canvas, label, x, recentTop + 6f * u)
            set(bold, 11f, color, Paint.Align.RIGHT)
            x -= write(canvas, number.toString(), x, recentTop + 6f * u)
        }
        val dotsY = recentTop + 28f * u
        val span = w - 32f * u
        val stepX = if (account.recent.size > 1) minOf(16f * u, (span - 10f * u) / (account.recent.size - 1)) else 0f
        for ((index, result) in account.recent.withIndex()) {
            val cx = 16f * u + 5f * u + index * stepX
            when (result) {
                'W' -> dot(canvas, cx, dotsY, 10f, accent)
                'L' -> dot(canvas, cx, dotsY, 10f, lose)
                else -> dot(canvas, cx, dotsY, 10f, c("#B9B6C2"), hollow = true)
            }
        }
        foot(canvas, w, h, snap, account, false)
    }

    // ───────────────────────────────────────────── 계정이 없을 때 (로그인 풀림 · 아직 받지 못함)

    private fun drawNotice(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot) {
        val small = w < 200f * u
        val title = when {
            snap.needLogin -> if (small) "로그인 필요" else "로그인이 필요합니다"
            snap.refreshing -> "받는 중"
            else -> if (small) "값 없음" else "아직 받은 값이 없습니다"
        }
        val sub = if (snap.needLogin) "앱을 열어 다시 로그인해 주세요" else "새로고침을 눌러 주세요"
        noticeCard(
            canvas, w, h, snap, tiers.getValue("기타"), true, if (snap.needLogin) "연결 안 됨" else "Panenka", "",
            title, sub, timeLabel(snap, true),
        )
    }

    /** 안내 화면 공통 틀: 위 띠 · 제목 · 설명 · 새로고침. 글자가 길면 조금 줄여서 쓴다. */
    private fun noticeCard(
        canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, colors: IntArray, withDot: Boolean,
        stripLeft: String, stripRight: String, title: String, sub: String, time: String,
    ) {
        canvas.drawColor(base)
        val small = w < 200f * u
        val stripH = (if (small) 30f else 36f) * u
        band(canvas, RectF(0f, 0f, w, stripH), colors)
        var rightWidth = 0f
        if (stripRight.isNotEmpty()) {
            set(medium, 12f, colors[3], Paint.Align.RIGHT)
            rightWidth = write(canvas, stripRight, w - 14f * u, stripH / 2f) + 8f * u
        }
        val textLeft = if (withDot) 27f * u else 14f * u
        if (withDot) dot(canvas, 17.5f * u, stripH / 2f, 7f, colors[3], hollow = true)
        set(bold, 12f, colors[3])
        write(canvas, stripLeft, textLeft, stripH / 2f, w - textLeft - 14f * u - rightWidth)
        val cy = (stripH + h - 38f * u) / 2f
        val hasSub = sub.isNotEmpty()
        writeFit(canvas, title, 16f * u, if (hasSub) cy - 10f * u else cy, w - 32f * u, bold, if (small) 16f else 21f, white)
        if (hasSub) writeFit(canvas, sub, 16f * u, cy + 14f * u, w - 32f * u, regular, if (small) 10.5f else 12f, mute)
        val buttonCy = h - 20f * u
        refreshButton(canvas, w - 22f * u, buttonCy, 24f, white, snap.refreshing)
        if (!small && time.isNotEmpty()) {
            set(regular, 11f, mute, Paint.Align.RIGHT)
            write(canvas, time, w - 41f * u, buttonCy)
        }
    }

    /** 폭에 맞게 글자 크기를 줄여(원래의 72%까지) 쓴다. 그래도 넘치면 끝을 줄인다. 쓴 폭을 돌려준다. */
    private fun writeFit(
        canvas: Canvas, value: String, x: Float, cy: Float, maxWidth: Float, face: Typeface, sizeDp: Float, color: Int,
        align: Paint.Align = Paint.Align.LEFT,
    ): Float {
        var size = sizeDp
        while (size > sizeDp * 0.72f && measure(face, size, value) > maxWidth) size -= 0.5f
        set(face, size, color, align)
        return write(canvas, value, x, cy, maxWidth)
    }

    // ───────────────────────────────────────────── 감독명 랭킹 (매크로 계정이 아닐 때 · 넥슨 랭킹 값)

    private fun managerColors(m: WidgetManager): IntArray =
        if (m.state == ManagerState.RANKED && m.tierKey != "기타") tiers.getValue(m.tierKey) else plain

    /** 넥슨 랭킹 기준 시각 (랭킹은 한 시간 단위로 바뀐다) */
    private fun managerTime(snap: WidgetSnapshot, m: WidgetManager, withSuffix: Boolean): String = when {
        snap.refreshing -> "받는 중"
        m.asOf.isEmpty() -> ""
        withSuffix -> "${m.asOf} 랭킹 기준"
        else -> m.asOf
    }

    /** 상위 % 글자 — 앱 검색 화면과 같은 값이 보이도록 소수 둘째 자리까지 두고 끝의 0만 뗀다 (0.85, 8.2, 44) */
    private fun pctText(pct: Float): String =
        String.format(java.util.Locale.US, "%.2f", pct).trimEnd('0').trimEnd('.')

    private fun drawManager(canvas: Canvas, kind: WidgetKind, w: Float, h: Float, snap: WidgetSnapshot, m: WidgetManager) {
        when {
            m.state != ManagerState.RANKED -> drawManagerNotice(canvas, w, h, snap, m)
            kind == WidgetKind.SMALL -> drawManagerSmall(canvas, w, h, snap, m)
            kind == WidgetKind.MEDIUM -> drawManagerMedium(canvas, w, h, snap, m)
            else -> drawManagerLarge(canvas, w, h, snap, m)
        }
    }

    /** 랭킹 값이 없을 때: 랭킹 밖 · 찾을 수 없음 · 감독을 지정하지 않음 · 아직 받지 못함 */
    private fun drawManagerNotice(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, m: WidgetManager) {
        val small = w < 200f * u
        val title: String
        val sub: String
        when (m.state) {
            ManagerState.OUT -> {
                title = "랭킹 1만 위 밖"
                sub = when {
                    m.bestTier.isEmpty() -> ""
                    small -> "최고 등급 ${m.bestTier.substringBefore(" · ")}"
                    else -> "최고 등급 ${m.bestTier}"
                }
            }
            ManagerState.NOT_FOUND -> {
                title = if (small) "찾을 수 없음" else "감독명을 찾을 수 없습니다"
                sub = if (small) "앱에서 다시 검색" else "이름이 바뀌었다면 앱에서 다시 검색해 주세요"
            }
            ManagerState.EMPTY -> {
                title = if (small) "감독 지정 필요" else "감독을 지정해 주세요"
                sub = if (small) "앱 검색 화면에서 지정" else "앱에서 감독명을 검색해 지정하면 랭킹이 나옵니다"
            }
            else -> {
                title = if (snap.refreshing) "받는 중" else if (small) "값 없음" else "아직 받은 값이 없습니다"
                sub = "새로고침을 눌러 주세요"
            }
        }
        noticeCard(
            canvas, w, h, snap, plain, false, m.name.ifEmpty { "Panenka" }, m.modeLabel, title, sub,
            if (m.state == ManagerState.OUT || snap.refreshing) managerTime(snap, m, true) else "",
        )
    }

    private fun drawManagerSmall(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, m: WidgetManager) {
        val colors = managerColors(m)
        val ink = colors[3]
        band(canvas, RectF(0f, 0f, w, h), colors)
        val pad = 14f * u
        // 위: 감독명 · 모드
        val topY = 22f * u
        set(medium, 11f, ink, Paint.Align.RIGHT)
        val modeWidth = write(canvas, m.modeLabel, w - pad, topY)
        set(bold, 12f, ink)
        write(canvas, m.name, pad, topY, w - pad * 2 - modeWidth - 8f * u)
        // 가운데: 랭킹 점수 · 등급과 순위
        val scoreY = h * 0.47f
        set(numFace, 46f, white)
        val scoreWidth = write(canvas, m.score.ifEmpty { "-" }, pad, scoreY, w - pad * 2 - 16f * u)
        if (m.score.isNotEmpty()) {
            set(bold, 13f, ink)
            write(canvas, "점", pad + scoreWidth + 3f * u, scoreY + 10f * u)
        }
        val info = listOf(m.tierText, if (m.rank.isNotEmpty()) "${m.rank}위" else "").filter { it.isNotEmpty() }.joinToString(" · ")
        writeFit(canvas, info, pad, scoreY + 32f * u, w - pad * 2, medium, 12f, ink)
        // 아래: 승률 · 랭킹 기준 시각 · 새로고침
        val bottomY = h - 21f * u
        val buttonCx = w - 23f * u
        refreshButton(canvas, buttonCx, bottomY, 22f, ink, snap.refreshing)
        set(regular, 10f, ink, Paint.Align.RIGHT)
        val timeWidth = write(canvas, managerTime(snap, m, false), buttonCx - 16f * u, bottomY)
        if (m.winRate.isNotEmpty()) {
            set(regular, 12f, ink)
            val labelWidth = write(canvas, "승률 ", pad, bottomY)
            set(bold, 12f, white)
            write(canvas, m.winRate, pad + labelWidth, bottomY, buttonCx - 16f * u - timeWidth - 4f * u - pad - labelWidth)
        }
    }

    /** 맨 위 띠: 왼쪽 감독명 · 등급, 오른쪽 모드 (매크로용과 달리 켜짐 표시 점이 없다) */
    private fun managerStrip(canvas: Canvas, w: Float, height: Float, m: WidgetManager, colors: IntArray) {
        band(canvas, RectF(0f, 0f, w, height), colors)
        val cy = height / 2f
        set(medium, 12f, colors[3], Paint.Align.RIGHT)
        val modeWidth = write(canvas, m.modeLabel, w - 14f * u, cy)
        set(bold, 12f, colors[3])
        val title = listOf(m.name, m.tierText).filter { it.isNotEmpty() }.joinToString(" · ")
        write(canvas, title, 14f * u, cy, w - 28f * u - modeWidth - 8f * u)
    }

    /** 맨 아래 줄: 왼쪽 시즌 전적, 오른쪽 랭킹 기준 시각과 새로고침 버튼 */
    private fun managerFoot(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, m: WidgetManager, showRecord: Boolean) {
        val cy = h - 20f * u
        val buttonCx = w - 22f * u
        refreshButton(canvas, buttonCx, cy, 24f, white, snap.refreshing)
        set(regular, 11f, mute, Paint.Align.RIGHT)
        val timeWidth = write(canvas, managerTime(snap, m, true), buttonCx - 19f * u, cy)
        if (!showRecord || m.wins.isEmpty()) return
        val limit = buttonCx - 19f * u - timeWidth - 8f * u - 14f * u
        val parts = listOf(m.wins to "승 ", m.draws to "무 ", m.losses to "패")
        var size = 11f
        while (size > 8.5f && parts.sumOf { (measure(bold, size, it.first) + measure(regular, size, it.second)).toDouble() } > limit) size -= 0.5f
        var x = 14f * u
        for ((number, label) in parts) {
            set(bold, size, white)
            x += write(canvas, number, x, cy)
            set(regular, size, mute)
            x += write(canvas, label, x, cy)
        }
    }

    private fun drawManagerMedium(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, m: WidgetManager) {
        val colors = managerColors(m)
        val accent = colors[4]
        canvas.drawColor(base)
        val stripH = 36f * u
        managerStrip(canvas, w, stripH, m, colors)
        val cy = (stripH + h - 38f * u) / 2f
        // 오른쪽: 시즌 승률 · 랭커 가운데 상위 몇 %
        val right = w - 16f * u
        var rightWidth = 0f
        if (m.winRate.isNotEmpty()) {
            val top = m.topPct
            val shift = if (top != null) 0f else 10f * u   // 상위 %가 없으면 두 줄을 가운데로 내린다
            set(regular, 11f, mute, Paint.Align.RIGHT)
            rightWidth = write(canvas, "시즌 승률", right, cy - 25f * u + shift)
            set(numFace, 32f, white, Paint.Align.RIGHT)
            rightWidth = maxOf(rightWidth, write(canvas, m.winRate, right, cy - 2f * u + shift))
            if (top != null) {
                set(bold, 12f, accent, Paint.Align.RIGHT)
                rightWidth = maxOf(rightWidth, write(canvas, "상위 ${pctText(top)}%", right, cy + 24f * u))
            }
        }
        // 왼쪽: 랭킹 점수 · 순위
        val left = 16f * u
        val limit = right - rightWidth - 12f * u - left
        val hasRank = m.rank.isNotEmpty()
        val scoreY = if (hasRank) cy - 9f * u else cy
        set(numFace, 44f, white)
        val scoreWidth = write(canvas, m.score.ifEmpty { "-" }, left, scoreY, limit - 16f * u)
        if (m.score.isNotEmpty()) {
            set(bold, 13f, white)
            write(canvas, "점", left + scoreWidth + 3f * u, scoreY + 10f * u)
        }
        if (hasRank) {
            set(medium, 13f, accent)
            write(canvas, "${m.rank}위", left, cy + 24f * u, limit)
        }
        managerFoot(canvas, w, h, snap, m, true)
    }

    private fun drawManagerLarge(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, m: WidgetManager) {
        val colors = managerColors(m)
        val ink = colors[3]
        val accent = colors[4]
        canvas.drawColor(base)
        // 등급 판: 감독명 · 등급 / 랭킹 점수 / 모드 / 순위
        val headH = 64f * u
        band(canvas, RectF(0f, 0f, w, headH), colors)
        set(medium, 11f, ink, Paint.Align.RIGHT)
        var rightWidth = write(canvas, m.modeLabel, w - 16f * u, 21f * u)
        if (m.rank.isNotEmpty()) {
            set(bold, 12f, ink, Paint.Align.RIGHT)
            val unitWidth = write(canvas, "위", w - 16f * u, 45f * u)
            set(numFace, 20f, white, Paint.Align.RIGHT)
            val numberWidth = write(canvas, m.rank, w - 16f * u - unitWidth - 1f * u, 43.5f * u)
            rightWidth = maxOf(rightWidth, unitWidth + numberWidth + 1f * u)
        }
        val title = listOf(m.name, m.tierText).filter { it.isNotEmpty() }.joinToString(" · ")
        set(bold, 12f, ink)
        write(canvas, title, 16f * u, 19f * u, w - 32f * u - rightWidth - 10f * u)
        set(numFace, 30f, white)
        val scoreWidth = write(canvas, m.score.ifEmpty { "-" }, 16f * u, 43f * u)
        if (m.score.isNotEmpty()) {
            set(bold, 12f, ink)
            write(canvas, "점", 16f * u + scoreWidth + 3f * u, 47f * u)
        }
        // 몸통: 시즌 전적 칸 · 승률 상위 % 막대 · 정보 줄 — 남는 세로 공간을 덩어리 사이에 고르게 나눈다
        val rows = listOf("구단 가치" to m.price, "팀 컬러" to m.teamColor, "포메이션" to m.formation, "최고 등급" to m.bestTier)
            .filter { it.second.isNotEmpty() }
        val blocks = ArrayList<Pair<Float, (Float) -> Unit>>()
        blocks.add(56f * u to { top: Float -> seasonTiles(canvas, w, top, m, accent) })
        m.topPct?.let { pct -> blocks.add(30f * u to { top: Float -> topBar(canvas, 16f * u, w - 16f * u, top, pct, m.pool, accent) }) }
        if (rows.isNotEmpty()) {
            val rowsH = rows.size * 15f * u + (rows.size - 1) * 9f * u
            blocks.add(rowsH to { top: Float ->
                for ((index, row) in rows.withIndex()) infoRow(canvas, 16f * u, w - 16f * u, top + 7.5f * u + index * 24f * u, row.first, row.second)
            })
        }
        val bodyTop = headH + 8f * u
        val bodyBottom = h - 38f * u - 4f * u
        val free = (bodyBottom - bodyTop - blocks.sumOf { it.first.toDouble() }.toFloat()).coerceAtLeast(0f)
        val gap = free / (blocks.size * 2)
        var y = bodyTop
        for ((height, draw) in blocks) {
            y += gap
            draw(y)
            y += height + gap
        }
        managerFoot(canvas, w, h, snap, m, false)
    }

    /** 시즌 전적 칸 네 개: 승 · 무 · 패 · 승률 */
    private fun seasonTiles(canvas: Canvas, w: Float, top: Float, m: WidgetManager, accent: Int) {
        val tileH = 56f * u
        val gap = 8f * u
        val tileW = (w - 28f * u - gap * 3) / 4f
        val tiles = listOf(
            Triple(m.wins.ifEmpty { "-" }, "시즌 승", accent), Triple(m.draws.ifEmpty { "-" }, "무", white),
            Triple(m.losses.ifEmpty { "-" }, "패", lose), Triple(m.winRate.ifEmpty { "-" }, "승률", white),
        )
        for ((index, tile) in tiles.withIndex()) {
            val left = 14f * u + index * (tileW + gap)
            fill.color = alpha(white, 0.06f)
            canvas.drawRoundRect(RectF(left, top, left + tileW, top + tileH), 12f * u, 12f * u, fill)
            writeFit(canvas, tile.first, left + tileW / 2f, top + 21f * u, tileW - 8f * u, numFace, 26f, tile.third, Paint.Align.CENTER)
            set(regular, 11f, mute, Paint.Align.CENTER)
            write(canvas, tile.second, left + tileW / 2f, top + 43f * u)
        }
    }

    /** 승률 상위 % 막대 — 랭커 가운데 어디쯤인지 (오른쪽 끝이 1등) */
    private fun topBar(canvas: Canvas, left: Float, right: Float, top: Float, pct: Float, pool: Int, accent: Int) {
        val label = if (pool > 0 && pool != 10000) "랭커 ${java.text.NumberFormat.getIntegerInstance(java.util.Locale.KOREA).format(pool)}명 가운데 승률" else "랭커 1만 명 가운데 승률"
        set(bold, 13f, accent, Paint.Align.RIGHT)
        val pctWidth = write(canvas, "상위 ${pctText(pct)}%", right, top + 7.5f * u)
        set(regular, 11f, mute)
        write(canvas, label, left, top + 8f * u, right - left - pctWidth - 8f * u)
        val barTop = top + 21f * u
        val barBottom = barTop + 6f * u
        fill.color = alpha(white, 0.14f)
        canvas.drawRoundRect(RectF(left, barTop, right, barBottom), 3f * u, 3f * u, fill)
        val pos = (left + (right - left) * (100f - pct).coerceIn(0f, 100f) / 100f).coerceIn(left + 5f * u, right - 5f * u)
        fill.color = alpha(accent, 0.55f)
        canvas.drawRoundRect(RectF(left, barTop, pos, barBottom), 3f * u, 3f * u, fill)
        fill.color = white
        canvas.drawRoundRect(RectF(pos - 5f * u, barTop - 3f * u, pos + 5f * u, barBottom + 3f * u), 3f * u, 3f * u, fill)
    }

    private fun infoRow(canvas: Canvas, left: Float, right: Float, cy: Float, label: String, value: String) {
        set(regular, 12f, mute)
        val labelWidth = write(canvas, label, left, cy)
        set(medium, 12f, white, Paint.Align.RIGHT)
        write(canvas, value, right, cy, right - left - labelWidth - 10f * u)
    }
}
