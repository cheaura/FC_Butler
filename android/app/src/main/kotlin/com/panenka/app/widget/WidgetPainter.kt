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
    private val appContext: Context = context.applicationContext
    private val picturePaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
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

    /** 등급 이름을 짧게: "챔피언스감독" → "챔피언스", "마스터1부감독" → "마스터1" */
    private fun shortTier(value: String): String = WidgetStore.shortTier(value)

    /** 보관해 둔 그림(등급 로고 · 팀컬러 그림)이 있는가 */
    private fun hasPicture(address: String): Boolean = WidgetPictures.bitmap(appContext, address) != null

    /**
     * 보관해 둔 그림을 왼쪽 끝 x, 세로 가운데 cy에 맞춰 sizeDp 크기 네모 안에 그린다.
     * 그렸으면 그 폭을, 아직 내려받지 못했으면 0을 돌려준다(그 자리는 그림 없이 그린다).
     */
    private fun picture(canvas: Canvas, address: String, x: Float, cy: Float, sizeDp: Float): Float {
        val bitmap = WidgetPictures.bitmap(appContext, address) ?: return 0f
        val box = sizeDp * u
        val scale = minOf(box / bitmap.width, box / bitmap.height)
        val bw = bitmap.width * scale
        val bh = bitmap.height * scale
        val left = x + (box - bw) / 2f
        canvas.drawBitmap(bitmap, null, RectF(left, cy - bh / 2f, left + bw, cy + bh / 2f), picturePaint)
        return box
    }

    /**
     * "감독명 · 등급" 한 줄. 자리가 모자라면 감독명 쪽만 줄이고 등급 이름은 끝까지 보여 준다.
     * logo(등급 로고 주소)의 그림이 있으면 등급 이름 앞에 로고를 그린다.
     */
    private fun nameTier(
        canvas: Canvas, name: String, tierName: String, x: Float, cy: Float, maxWidth: Float, sizeDp: Float, color: Int,
        logo: String = "", logoSize: Float = 17f,
    ) {
        if (tierName.isNotEmpty() && hasPicture(logo)) {
            val dotText = if (name.isEmpty()) "" else " · "
            val logoWidth = logoSize * u + 3f * u
            val tailWidth = measure(bold, sizeDp, dotText + tierName) + logoWidth
            set(bold, sizeDp, color)
            var cursor = x
            if (name.isNotEmpty()) cursor += write(canvas, name, cursor, cy, (maxWidth - tailWidth).coerceAtLeast(1f))
            if (dotText.isNotEmpty()) cursor += write(canvas, dotText, cursor, cy)
            picture(canvas, logo, cursor, cy, logoSize)
            write(canvas, tierName, cursor + logoWidth, cy)
            return
        }
        val tail = if (tierName.isEmpty()) "" else if (name.isEmpty()) tierName else " · $tierName"
        val tailWidth = measure(bold, sizeDp, tail)
        set(bold, sizeDp, color)
        val nameWidth = if (name.isEmpty()) 0f else write(canvas, name, x, cy, (maxWidth - tailWidth).coerceAtLeast(1f))
        if (tail.isNotEmpty()) write(canvas, tail, x + nameWidth, cy)
    }

    /** 작은 위젯의 등급 줄: 왼쪽에 등급 로고 · 등급 이름, 오른쪽 끝에 팀컬러 그림 (둘을 붙이면 그림 두 개가 나란히 놓여 헷갈린다) */
    private fun smallTierRow(canvas: Canvas, tierName: String, logo: String, crest: String, left: Float, right: Float, cy: Float, color: Int) {
        val crestWidth = picture(canvas, crest, right - 20f * u, cy, 20f)
        val logoWidth = picture(canvas, logo, left, cy, 20f)
        val x = left + if (logoWidth > 0f) logoWidth + 4f * u else 0f
        val room = right - x - if (crestWidth > 0f) crestWidth + 4f * u else 0f
        writeFit(canvas, tierName, x, cy, room, medium, 12f, color)
    }

    /** 큰 숫자와 작은 단위("2,775" + "점")를 밑줄을 맞춰 쓴다. x는 정렬 기준점(왼쪽 정렬이면 왼쪽 끝, 오른쪽 정렬이면 오른쪽 끝). 쓴 폭을 돌려준다. */
    private fun numberUnit(
        canvas: Canvas, number: String, unit: String, x: Float, cy: Float, sizeDp: Float, unitSize: Float, unitColor: Int,
        alignRight: Boolean = false,
    ): Float {
        val gap = 2f * u
        val unitWidth = if (unit.isEmpty()) 0f else measure(bold, unitSize, unit) + gap
        val numberWidth = measure(numFace, sizeDp, number)
        val left = if (alignRight) x - numberWidth - unitWidth else x
        set(numFace, sizeDp, white)
        val metrics = text.fontMetrics
        val baseline = cy - (metrics.ascent + metrics.descent) / 2f
        canvas.drawText(number, left, baseline, text)
        if (unit.isNotEmpty()) {
            set(bold, unitSize, unitColor)
            canvas.drawText(unit, left + numberWidth + gap, baseline, text)
        }
        return numberWidth + unitWidth
    }

    /**
     * 랭킹 점수와 순위를 **같은 글자 크기**로 한 줄에 쓴다: "2,775점        4,208위".
     * 폭(right - left)에 들어가는 가장 큰 크기(maxSize부터 1씩 줄여 minSize까지)를 쓰고 숫자는 자르지 않는다.
     * spread가 참이면 순위를 오른쪽 끝에 붙이고, 거짓이면 점수 옆에 gap만큼 띄워 쓴다. 쓴 폭(순위 끝까지)을 돌려준다.
     */
    private fun scoreRankPair(
        canvas: Canvas, score: String, rank: String, left: Float, right: Float, cy: Float, maxSize: Float, minSize: Float,
        unitSize: Float, unitColor: Int, spread: Boolean = true, gapDp: Float = 8f,
    ): Float {
        val scoreText = score.ifEmpty { "-" }
        val scoreUnit = if (score.isEmpty()) "" else "점"
        val units = measure(bold, unitSize, scoreUnit) + measure(bold, unitSize, "위") + 4f * u
        var size = maxSize
        while (size > minSize && measure(numFace, size, scoreText) + measure(numFace, size, rank) + units + gapDp * u > right - left) size -= 1f
        val scoreWidth = numberUnit(canvas, scoreText, scoreUnit, left, cy, size, unitSize, unitColor)
        return if (spread) {
            numberUnit(canvas, rank, "위", right, cy, size, unitSize, unitColor, alignRight = true)
            right - left
        } else {
            scoreWidth + gapDp * u + numberUnit(canvas, rank, "위", left + scoreWidth + gapDp * u, cy, size, unitSize, unitColor)
        }
    }

    /** 직전 한 경기 증감을 숫자 아래(작은·가로 위젯) 또는 옆(큰 위젯)에 붙인다. */
    private fun changedRankings(
        canvas: Canvas, account: WidgetAccount, left: Float, right: Float, cy: Float, ink: Int,
        maxSize: Float, unitSize: Float, belowY: Float? = null,
    ) {
        // 화살표는 글꼴에 없는 경우가 있어 직접 그린다. 실제 변동 없는 0에는 화살표가 없다.
        class Cell(val value: String, val unit: String, val delta: Int?) {
            val change = delta?.let { String.format(java.util.Locale.KOREA, "%,d", kotlin.math.abs(it.toLong())) }.orEmpty()
            var valueWidth = 0f
            var changeWidth = 0f
            var width = 0f
        }
        val score = Cell(account.score.ifEmpty { "-" }, if (account.score.isEmpty()) "" else "점", account.changes.score)
        val cells = mutableListOf(score)
        if (account.rank.isNotEmpty()) cells.add(Cell(account.rank.removeSuffix("위"), "위", account.changes.rank))
        val room = right - left
        val gap = if (cells.size > 1) 7f * u else 0f
        var scale = 1f
        var badgeScale: Float
        val badge = if (belowY == null) 14f else 13f
        // 숫자와 단위, 증감까지 함께 실측해 점수·순위를 항상 같은 배율로 맞춘다.
        while (true) {
            // 별도 줄에서 여유가 있는 증감은 긴 순위 때문에 일찍 작아지지 않게 한다.
            badgeScale = if (belowY == null) scale else minOf(1f, scale * 1.6f)
            var used = gap
            for (cell in cells) {
                cell.valueWidth = measure(numFace, maxSize * scale, cell.value)
                if (cell.unit.isNotEmpty()) cell.valueWidth += 2f * u + measure(bold, unitSize * scale, cell.unit)
                if (cell.delta != null) {
                    val padding = if (cell.delta == 0) 6f else 14f
                    cell.changeWidth = measure(numFace, badge * badgeScale, cell.change) + padding * u * badgeScale
                }
                cell.width = when {
                    belowY != null -> maxOf(cell.valueWidth, cell.changeWidth)
                    cell.delta != null -> cell.valueWidth + 4f * u + cell.changeWidth
                    else -> cell.valueWidth
                }
                used += cell.width
            }
            if (used <= room || scale < 0.1f) break
            scale *= minOf(0.97f, room / used)
        }
        for (cell in cells) {
            val x = if (cell === score) left else right - cell.width
            val numberX = if (belowY == null) x else x + (cell.width - cell.valueWidth) / 2f
            numberUnit(canvas, cell.value, cell.unit, numberX, cy, maxSize * scale, unitSize * scale, ink)
            val delta = cell.delta ?: continue
            val center = belowY ?: cy
            val tagX = if (belowY == null) x + cell.width - cell.changeWidth else x + (cell.width - cell.changeWidth) / 2f
            val color = if (delta > 0) c("#74FFB2") else if (delta < 0) c("#FFABA7") else c("#D1D1DB")
            val step = badgeScale * u
            val halfHeight = badge * 0.57f * step
            fill.color = alpha(Color.BLACK, 0.32f)
            canvas.drawRoundRect(RectF(tagX, center - halfHeight, tagX + cell.changeWidth, center + halfHeight), 4f * step, 4f * step, fill)
            var cursor = tagX + 3f * step
            if (delta != 0) {
                val dy = (if (delta > 0) 2.5f else -2.5f) * step
                fill.color = color
                canvas.drawPath(Path().apply {
                    moveTo(cursor, center + dy)
                    lineTo(cursor + 3f * step, center - dy)
                    lineTo(cursor + 6f * step, center + dy)
                    close()
                }, fill)
                cursor += 8f * step
            }
            set(numFace, badge * badgeScale, color)
            write(canvas, cell.change, cursor, center)
        }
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

    /** 양 팀의 그림과 감독명을 각 점수 위에 가운데 맞춰 그린다. */
    private fun scoreRow(
        canvas: Canvas, left: Float, right: Float, cy: Float, match: WidgetMatch, nameSize: Float, scoreSize: Float, myCrest: String = "",
    ) {
        val width = right - left
        val cxL = left + width * 0.25f
        val cxR = left + width * 0.75f
        val nameY = cy - scoreSize * u * 0.5f
        val scoreY = cy + nameSize * u * 0.62f
        val room = width * 0.44f
        fun side(name: String, crest: String, center: Float) {
            val crestSize = nameSize + 3f
            if (name.isEmpty()) {
                picture(canvas, crest, center - crestSize * u / 2f, nameY, crestSize)
                return
            }
            val crestWidth = if (hasPicture(crest)) (crestSize + 4f) * u else 0f
            val maxWidth = (room - crestWidth).coerceAtLeast(1f)
            var size = nameSize
            while (size > nameSize * 0.7f && measure(bold, size, name) > maxWidth) size -= 0.5f
            set(bold, size, white)
            // 말줄임을 한 뒤의 실제 폭을 써야 긴 이름도 점수 중앙에 놓인다.
            val shown = TextUtils.ellipsize(name, text, maxWidth, TextUtils.TruncateAt.END).toString()
            val startX = center - (crestWidth + text.measureText(shown)) / 2f
            if (crestWidth > 0f) picture(canvas, crest, startX, nameY, crestSize)
            write(canvas, shown, startX + crestWidth, nameY)
        }
        side(match.myName, myCrest, cxL)
        side(match.oppName, match.oppCrest, cxR)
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
            match.clock.isEmpty() -> if (match.phase.isEmpty()) "경기 중" else "경기 중 · ${match.phase}"
            match.phase.isNotEmpty() -> "경기 중 · ${match.phase} ${match.minute.toInt()}분"
            else -> "경기 중 · ${match.minute.toInt()}분"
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
        val changing = account.changes.visible
        val topY = (if (changing) 17f else 22f) * u
        set(medium, 11f, ink, Paint.Align.RIGHT)
        val stateWidth = write(canvas, account.shortState, w - pad, topY)
        lamp(canvas, w - pad - stateWidth - 9f * u, topY, account, colors)
        set(bold, 12f, ink)
        write(canvas, account.name, pad, topY, w - pad * 2 - stateWidth - 22f * u)
        // 아래: 전적 → 그 아랫줄에 승률 → 갱신 시각 · 새로고침 (전적·승률은 제 줄을 따로 써서 길어도 빠지지 않는다)
        val bottomY = h - (if (changing) 15f else 21f) * u
        val showRate = account.total > 0
        val recordY = bottomY - ((if (showRate) 41f else 25f) - (if (changing) 7f else 0f)) * u
        // 가운데: 등급(점수 위) → 랭킹 점수와 순위(같은 크기, 한 줄). 순위가 없는 등급은 점수만 크게.
        val rank = account.rank.removeSuffix("위")
        val scoreY = if (changing) (topY + recordY) / 2f + 4f * u else smallScoreY(topY, recordY, rank.isEmpty())
        val soloSize = if (showRate) 40f else 46f
        smallTierRow(
            canvas, shortTier(account.tierText), account.tierLogo, account.crest, pad, w - pad,
            scoreY - (if (changing) 27f else if (rank.isEmpty()) soloSize * 0.5f + 8f else 26f) * u, ink,
        )
        if (changing) {
            changedRankings(canvas, account, pad, w - pad, scoreY, ink, if (rank.isEmpty()) 32f else 29f, 11f, scoreY + 21f * u)
        } else if (rank.isEmpty()) {
            val scoreText = account.score.ifEmpty { "-" }
            var size = soloSize
            while (size > 28f && measure(numFace, size, scoreText) + 20f * u > w - pad * 2) size -= 1f
            numberUnit(canvas, scoreText, if (account.score.isEmpty()) "" else "점", pad, scoreY, size, 13f, ink)
        } else {
            scoreRankPair(canvas, account.score, rank, pad, w - pad, scoreY, 32f, 16f, 12f, ink)
        }
        var recordSize = 12f
        while (recordSize > 8f && measureRecord(recordSize, account) > w - pad * 2) recordSize -= 0.5f
        record(canvas, pad, recordY, recordSize, account, ink)
        if (showRate) rateLine(canvas, pad, recordY + 16f * u, "${account.winRate}%", ink)
        val buttonCx = w - 23f * u
        refreshButton(canvas, buttonCx, bottomY, 22f, ink, snap.refreshing)
        set(regular, 10f, ink)
        write(canvas, timeLabel(snap, false), pad, bottomY, buttonCx - 16f * u - pad)
    }

    /** 작은 위젯에서 점수 줄의 세로 위치: 이름 줄과 전적 줄 사이 한가운데에 '등급 + 점수' 묶음을 둔다 */
    private fun smallScoreY(topY: Float, recordY: Float, scoreOnly: Boolean): Float =
        (topY + 10f * u + recordY - 9f * u) / 2f + (if (scoreOnly) 11f else 9f) * u

    /** "승률 36%" 한 줄 (전적 아랫줄) */
    private fun rateLine(canvas: Canvas, x: Float, cy: Float, rate: String, labelColor: Int) {
        set(regular, 12f, labelColor)
        val labelWidth = write(canvas, "승률 ", x, cy)
        set(bold, 12f, white)
        write(canvas, rate, x + labelWidth, cy)
    }

    private fun measureRecord(sizeDp: Float, account: WidgetAccount): Float =
        measure(bold, sizeDp, "${account.wins}${account.draws}${account.losses}") + measure(regular, sizeDp, "승 무 패")

    // ───────────────────────────────────────────── 가로 위젯

    private fun strip(canvas: Canvas, w: Float, height: Float, account: WidgetAccount, colors: IntArray) {
        band(canvas, RectF(0f, 0f, w, height), colors)
        val cy = height / 2f
        val ink = colors[3]
        // 오른쪽 묶음: 팀컬러 그림 · 감독명 · 등급 로고 · 등급 · 점수 · 순위.
        // 경기 중에는 감독명과 팀컬러 그림이 바로 아래 점수 줄에 나오므로 여기서는 등급 · 점수 · 순위만 쓴다.
        val waiting = account.match == null
        val hasLogo = hasPicture(account.tierLogo)
        val hasCrest = waiting && hasPicture(account.crest)
        val label = stripLabel(account)
        val labelLeft = 27f * u
        val right = w - 14f * u
        val gap = 4f * u
        val scoreText = if (account.score.isNotEmpty()) "${account.score}점" else ""
        fun tail(withTier: Boolean): String {
            val joined = listOf(if (withTier) shortTier(account.tierText) else "", scoreText, account.rank).filter { it.isNotEmpty() }.joinToString(" · ")
            // 로고가 없을 때는 감독명과 뒤 글자 사이에 가운뎃점을 넣는다
            return if (waiting && !hasLogo && joined.isNotEmpty()) "· $joined" else joined
        }
        fun fixedWidth(size: Float, withTier: Boolean): Float =
            measure(bold, size, tail(withTier)) + (if (hasLogo) 18f * u + gap + 2f * u else 0f) + (if (hasCrest) 16f * u + gap else 0f) + (if (waiting) gap else 0f)
        val room = right - labelLeft - measure(bold, 12f, label) - 10f * u   // 오른쪽 묶음이 쓸 수 있는 폭
        // 넘치면 글자를 조금씩 줄여 본다 → 그래도 넘치면 등급 글자만 빼고(로고는 남는다) → 끝으로 이름을 줄인다
        val tries = ArrayList<Pair<Float, Boolean>>()
        for (size in listOf(12f, 11.5f, 11f, 10.5f, 10f)) tries.add(size to true)
        if (hasLogo) for (size in listOf(12f, 11f, 10f)) tries.add(size to false)
        val nameOf = { size: Float -> if (waiting) measure(bold, size, account.name) else 0f }
        val picked = tries.firstOrNull { fixedWidth(it.first, it.second) + nameOf(it.first) <= room }
            ?: (10f to (waiting && !hasLogo))
        val size = picked.first
        val tailText = tail(picked.second)
        set(bold, size, ink, Paint.Align.RIGHT)
        var cursor = right - write(canvas, tailText, right, cy)
        if (hasLogo) {
            cursor -= 18f * u + gap
            picture(canvas, account.tierLogo, cursor, cy, 18f)
            cursor -= 2f * u
        }
        if (waiting) {
            cursor -= gap
            val nameRoom = (room - fixedWidth(size, picked.second)).coerceAtLeast(20f * u)
            set(bold, size, ink, Paint.Align.RIGHT)
            cursor -= write(canvas, account.name, cursor, cy, nameRoom)
            if (hasCrest) {
                cursor -= 16f * u + gap
                picture(canvas, account.crest, cursor, cy, 16f)
            }
        }
        lamp(canvas, 17.5f * u, cy, account, colors)
        set(bold, 12f, ink)
        write(canvas, label, labelLeft, cy, (cursor - 10f * u - labelLeft).coerceAtLeast(1f))
    }

    /** 가로 위젯은 왼쪽에 상태와 등급, 오른쪽에 랭킹과 직전 경기 증감을 두 줄로 쓴다. */
    private fun changedStrip(canvas: Canvas, w: Float, height: Float, account: WidgetAccount, colors: IntArray) {
        band(canvas, RectF(0f, 0f, w, height), colors)
        val ink = colors[3]
        val scoreX = w - (if (account.rank.isEmpty()) 96f else 176f) * u
        val left = 24f * u
        val end = scoreX - 10f * u
        val waiting = account.match == null
        val cy = if (waiting) 16f * u else height / 2f
        lamp(canvas, 15f * u, cy, account, colors)
        val label = stripLabel(account).removePrefix("경기 중 · ")
        val statusW = writeFit(canvas, label, left, cy, 52f * u, bold, 11f, ink)
        var tierX = left + statusW + 8f * u
        val logo = picture(canvas, account.tierLogo, tierX, cy, 16f)
        if (logo > 0f) tierX += logo + 3f * u
        writeFit(canvas, shortTier(account.tierText), tierX, cy, end - tierX, bold, 12f, ink)
        if (waiting) {
            val nameY = height - 16f * u
            val crest = picture(canvas, account.crest, 12f * u, nameY, 16f)
            val nameX = if (crest > 0f) 32f * u else 12f * u
            writeFit(canvas, account.name, nameX, nameY, end - nameX, bold, 12f, ink)
        }
        changedRankings(canvas, account, scoreX, w - 14f * u, 16f * u, ink, 21f, 11f, height - 15f * u)
    }

    private fun drawMedium(canvas: Canvas, w: Float, h: Float, snap: WidgetSnapshot, account: WidgetAccount) {
        val colors = tier(account)
        canvas.drawColor(base)
        val changing = account.changes.visible
        val stripH = (if (changing) 54f else 36f) * u
        if (changing) changedStrip(canvas, w, stripH, account, colors) else strip(canvas, w, stripH, account, colors)
        val footTop = h - 38f * u
        val cy = (stripH + footTop) / 2f
        val match = account.match
        if (match != null) scoreRow(canvas, 18f * u, w - 18f * u, cy, match, 13f, if (changing) 36f else 50f, account.crest)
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
        val changing = account.changes.visible
        val headH = (if (changing) 70f else 64f) * u
        band(canvas, RectF(0f, 0f, w, headH), colors)
        set(bold, 11f, ink, Paint.Align.RIGHT)
        val labelWidth = write(canvas, stripLabel(account), w - 16f * u, 22f * u, w * 0.5f)
        lamp(canvas, w - 16f * u - labelWidth - 9f * u, 22f * u, account, colors)
        // 순위도 랭킹 점수와 같은 글자 크기
        if (changing) {
            changedRankings(canvas, account, 16f * u, w - 16f * u, 47f * u, ink, 30f, 12f)
        } else if (account.rank.isNotEmpty()) {
            numberUnit(canvas, account.rank.removeSuffix("위"), "위", w - 16f * u, 43f * u, 30f, 12f, ink, alignRight = true)
        }
        // 경기 중에는 감독명과 팀컬러 그림이 아래 점수 줄에 나오므로 여기서는 등급만 쓴다(등급이 없으면 감독명을 그대로 둔다)
        val showName = account.match == null || account.tierText.isEmpty()
        var nameX = 16f * u
        if (showName) {
            val crestWidth = picture(canvas, account.crest, nameX, 19f * u, 15f)
            if (crestWidth > 0f) nameX += crestWidth + 4f * u
        }
        nameTier(
            canvas, if (showName) account.name else "", shortTier(account.tierText), nameX, 19f * u,
            w - 16f * u - nameX - labelWidth - 24f * u, 12f, ink, account.tierLogo,
        )
        if (!changing) numberUnit(canvas, account.score.ifEmpty { "-" }, if (account.score.isEmpty()) "" else "점", 16f * u, 43f * u, 30f, 12f, ink)
        // 몸통: 남는 세로 공간을 네 덩어리에 고르게 나눈다
        val bodyTop = headH
        val bodyBottom = h - 38f * u
        val unit = (bodyBottom - bodyTop) / 252f   // 몸통 기준 높이 252dp(=354-64-38)의 1dp가 몇 픽셀인지
        val match = account.match
        val rowCy = bodyTop + 44f * unit
        if (match != null) {
            scoreRow(canvas, 18f * u, w - 18f * u, rowCy, match, 13f, 42f, account.crest)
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
        // 아래: 시즌 전적 → 그 아랫줄에 승률 → 랭킹 기준 시각 · 새로고침
        val bottomY = h - 21f * u
        val showRecord = m.wins.isNotEmpty()
        val showRate = m.winRate.isNotEmpty()
        val recordY = bottomY - (if (showRecord && showRate) 41f else 25f) * u
        // 가운데: 등급(점수 위) → 랭킹 점수와 순위(같은 크기, 한 줄). 순위가 없으면 점수만 크게.
        val scoreY = smallScoreY(topY, recordY, m.rank.isEmpty())
        val soloSize = if (showRecord && showRate) 40f else 46f
        smallTierRow(
            canvas, shortTier(m.tierText), m.tierLogo, m.crest, pad, w - pad,
            scoreY - (if (m.rank.isEmpty()) soloSize * 0.5f + 8f else 26f) * u, ink,
        )
        if (m.rank.isEmpty()) {
            val scoreText = m.score.ifEmpty { "-" }
            var size = soloSize
            while (size > 28f && measure(numFace, size, scoreText) + 20f * u > w - pad * 2) size -= 1f
            numberUnit(canvas, scoreText, if (m.score.isEmpty()) "" else "점", pad, scoreY, size, 13f, ink)
        } else {
            scoreRankPair(canvas, m.score, m.rank, pad, w - pad, scoreY, 32f, 16f, 12f, ink)
        }
        if (showRecord) {
            val parts = listOf(m.wins to "승 ", m.draws to "무 ", m.losses to "패")
            var size = 12f
            while (size > 8f && parts.sumOf { (measure(bold, size, it.first) + measure(regular, size, it.second)).toDouble() } > w - pad * 2) size -= 0.5f
            var x = pad
            for ((number, label) in parts) {
                set(bold, size, white)
                x += write(canvas, number, x, recordY)
                set(regular, size, ink)
                x += write(canvas, label, x, recordY)
            }
        }
        if (showRate) rateLine(canvas, pad, bottomY - 25f * u, m.winRate, ink)
        val buttonCx = w - 23f * u
        refreshButton(canvas, buttonCx, bottomY, 22f, ink, snap.refreshing)
        set(regular, 10f, ink)
        write(canvas, managerTime(snap, m, false), pad, bottomY, buttonCx - 16f * u - pad)
    }

    /** 맨 위 띠: 왼쪽 감독명 · 등급, 오른쪽 모드 (매크로용과 달리 켜짐 표시 점이 없다) */
    private fun managerStrip(canvas: Canvas, w: Float, height: Float, m: WidgetManager, colors: IntArray) {
        band(canvas, RectF(0f, 0f, w, height), colors)
        val cy = height / 2f
        set(medium, 12f, colors[3], Paint.Align.RIGHT)
        val modeWidth = write(canvas, m.modeLabel, w - 14f * u, cy)
        set(bold, 12f, colors[3])
        var nameX = 14f * u
        val crestWidth = picture(canvas, m.crest, nameX, cy, 16f)
        if (crestWidth > 0f) nameX += crestWidth + 5f * u
        nameTier(canvas, m.name, shortTier(m.tierText), nameX, cy, w - 14f * u - nameX - modeWidth - 8f * u, 12f, colors[3], m.tierLogo, 18f)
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
        if (m.rank.isEmpty()) {
            val scoreText = m.score.ifEmpty { "-" }
            var size = 44f
            while (size > 26f && measure(numFace, size, scoreText) + 20f * u > limit) size -= 1f
            numberUnit(canvas, scoreText, if (m.score.isEmpty()) "" else "점", left, cy, size, 13f, white)
        } else {
            // 랭킹 점수와 순위를 같은 크기로 나란히
            scoreRankPair(canvas, m.score, m.rank, left, left + limit, cy, 40f, 20f, 13f, white, spread = false, gapDp = 12f)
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
        val rightWidth = write(canvas, m.modeLabel, w - 16f * u, 21f * u)
        // 순위도 랭킹 점수와 같은 글자 크기
        if (m.rank.isNotEmpty()) numberUnit(canvas, m.rank, "위", w - 16f * u, 43f * u, 30f, 12f, ink, alignRight = true)
        var nameX = 16f * u
        val crestWidth = picture(canvas, m.crest, nameX, 19f * u, 15f)
        if (crestWidth > 0f) nameX += crestWidth + 4f * u
        nameTier(canvas, m.name, shortTier(m.tierText), nameX, 19f * u, w - 16f * u - nameX - rightWidth - 10f * u, 12f, ink, m.tierLogo)
        numberUnit(canvas, m.score.ifEmpty { "-" }, if (m.score.isEmpty()) "" else "점", 16f * u, 43f * u, 30f, 12f, ink)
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
