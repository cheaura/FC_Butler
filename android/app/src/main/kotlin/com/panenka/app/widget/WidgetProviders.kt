package com.panenka.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.RemoteViews
import com.panenka.app.MainActivity
import com.panenka.app.R
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.concurrent.thread

// 홈 화면 위젯 세 가지 (작은 · 가로 · 큰) — 2026-12-23
//   그림은 WidgetPainter가 그리고, 여기서는 위젯에 올리기 · 새로고침 · 누름 처리를 맡는다.
//   계정(매크로) · 지정한 감독(감독명 랭킹)이 하나면 그림 한 장, 여럿이면 위아래로 밀어 넘기는 묶음(StackView)으로 올린다.

class SmallWidgetProvider : PanenkaWidgetProvider()
class MediumWidgetProvider : PanenkaWidgetProvider()
class LargeWidgetProvider : PanenkaWidgetProvider()

abstract class PanenkaWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        // 주기 갱신(30분) · 위젯을 처음 놓았을 때: 저장해 둔 값으로 먼저 그리고 새 값을 받아 온다
        WidgetUpdater.renderAll(context)
        refreshInBackground(context, byUser = false, position = -1)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        // 크기를 바꿨을 때 새 크기로 다시 그린다. 끌어서 크기를 바꾸는 동안에는 중간 크기가 여러 번 오고
        // 마지막 크기가 늦게 반영되는 일이 있어, 잠깐 뒤에 한 번 더 그린다.
        WidgetUpdater.renderAll(context)
        val app = context.applicationContext
        val pending = goAsync()
        thread {
            try {
                Thread.sleep(700)
                WidgetUpdater.renderAll(app)
            } catch (e: Exception) {
            } finally {
                pending.finish()
            }
        }
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        for (id in ids) WidgetUpdater.forgetStack(context, id)
        super.onDeleted(context, ids)
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            // 위젯의 새로고침 자리를 눌렀을 때만 안내 띠를 보인다(앱이 시킨 갱신 · 주기 갱신에는 보이지 않는다)
            WidgetUpdater.ACTION_REFRESH ->
                refreshInBackground(context, intent.getBooleanExtra(WidgetUpdater.EXTRA_USER, false), -1)
            WidgetUpdater.ACTION_ITEM -> {
                // 넘겨 보는 위젯의 한 장을 눌렀을 때: 새로고침 자리면 새로고침, 아니면 앱 열기
                if (intent.getBooleanExtra(WidgetUpdater.EXTRA_REFRESH, false)) {
                    refreshInBackground(context, true, intent.getIntExtra(WidgetUpdater.EXTRA_POSITION, -1))
                } else {
                    try {
                        context.startActivity(WidgetUpdater.openAppIntent(context))
                    } catch (e: Exception) {
                        // 화면 밖에서 앱을 열 수 없는 기기 — 아무 일도 하지 않는다
                    }
                }
            }
            else -> super.onReceive(context, intent)
        }
    }

    /**
     * 새 값을 받아 다시 그린다.
     * byUser: 위젯의 새로고침 자리를 눌러서 온 것 — 눌렀다는 반응이 보이도록 안내 띠를 띄운다
     *   ("받는 중…" → "21:40:07 확인" 또는 "받지 못했습니다"). 전에는 값이 그대로이거나 받지 못하면 화면이 전혀 안 바뀌어
     *   눌러도 안 되는 것처럼 보였다(2026-12-24 실측).
     * position: 넘겨 보는 위젯에서 누른 장의 번호(모르면 -1) — 묶음이 새로 만들어져도 보던 장으로 되돌린다.
     */
    private fun refreshInBackground(context: Context, byUser: Boolean, position: Int) {
        val app = context.applicationContext
        val pending = goAsync()
        val startedAt = System.currentTimeMillis()
        thread {
            var received = false
            try {
                WidgetStore.setRefreshing(app, true)
                WidgetUpdater.renderAll(app)
                if (byUser) WidgetUpdater.showNote(app, "받는 중…")
                received = WidgetStore.fetch(app)
            } catch (e: Exception) {
                // 받아 오지 못해도 예전 값을 그대로 보여 준다
            } finally {
                WidgetStore.setRefreshing(app, false)
                var rebuilt = false
                try {
                    rebuilt = WidgetUpdater.renderAll(app)
                } catch (e: Exception) {
                }
                if (byUser) {
                    try {
                        val note = if (received) SimpleDateFormat("HH:mm:ss", Locale.KOREA).format(Date()) + " 확인" else "받지 못했습니다"
                        WidgetUpdater.showNote(app, note)
                        // 묶음이 새로 만들어졌으면 장이 다 채워진 뒤에 보던 장으로 되돌린다
                        if (rebuilt && position > 0) {
                            Thread.sleep(1200)
                            WidgetUpdater.showPage(app, position)
                        }
                        // 안내 띠는 잠깐 뒤에 거둔다. 위젯에 주어진 시간(약 10초) 안에서만 기다린다
                        val left = 8500L - (System.currentTimeMillis() - startedAt)
                        if (left > 300L) Thread.sleep(minOf(2500L, left))
                        WidgetUpdater.showNote(app, null)
                    } catch (e: Exception) {
                    }
                }
                pending.finish()
            }
        }
    }
}

object WidgetUpdater {
    const val ACTION_REFRESH = "com.panenka.app.widget.REFRESH"
    const val ACTION_ITEM = "com.panenka.app.widget.ITEM"
    const val EXTRA_REFRESH = "refresh"
    const val EXTRA_USER = "by_user"          // 위젯의 새로고침 자리를 눌러서 온 갱신
    const val EXTRA_POSITION = "position"     // 넘겨 보는 위젯에서 누른 장의 번호
    const val EXTRA_KIND = "kind"
    private const val EXTRA_SIGNATURE = "signature"
    private const val STACK_PREFS = "panenka_widget_stack"   // 위젯마다 묶음에 올린 내용의 표시
    private const val MAX_PIXELS = 1_400_000   // 그림 한 장의 최대 픽셀 수 (위젯에 넘길 수 있는 크기 한도 대비)

    private val providers = listOf(
        SmallWidgetProvider::class.java to WidgetKind.SMALL,
        MediumWidgetProvider::class.java to WidgetKind.MEDIUM,
        LargeWidgetProvider::class.java to WidgetKind.LARGE,
    )

    fun hasWidgets(context: Context): Boolean {
        val manager = AppWidgetManager.getInstance(context)
        return providers.any { manager.getAppWidgetIds(ComponentName(context, it.first)).isNotEmpty() }
    }

    /** 앱에서 부른다: 놓인 위젯이 있으면 새 값을 받아 다시 그린다 */
    fun requestRefresh(context: Context) {
        if (!hasWidgets(context)) return
        context.sendBroadcast(Intent(context, MediumWidgetProvider::class.java).setAction(ACTION_REFRESH))
    }

    fun openAppIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    private fun immutable(): Int = if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0
    private fun mutable(): Int = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0

    /** 위젯 크기(dp)를 그림 크기(픽셀)로 — 너무 크면 줄인다. 돌려주는 값: 폭, 높이, 1dp의 픽셀 수 */
    fun bitmapSize(context: Context, manager: AppWidgetManager, id: Int, kind: WidgetKind): Triple<Int, Int, Float> {
        val options = manager.getAppWidgetOptions(id)
        var wDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0).toFloat()
        var hDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0).toFloat()
        if (wDp < 40f || hDp < 40f) {
            wDp = kind.baseW; hDp = kind.baseH
        }
        var density = context.resources.displayMetrics.density
        val pixels = wDp * hDp * density * density
        if (pixels > MAX_PIXELS) density *= Math.sqrt((MAX_PIXELS / pixels).toDouble()).toFloat()
        return Triple((wDp * density).toInt(), (hDp * density).toInt(), density)
    }

    /** 크기에 맞는 그림 종류: 놓은 위젯 종류와 상관없이 지금 크기로 고른다 (늘리거나 줄였을 때 대비) */
    fun kindFor(widthPx: Int, heightPx: Int, density: Float, fallback: WidgetKind): WidgetKind {
        val wDp = widthPx / density
        val hDp = heightPx / density
        return when {
            wDp < 220f -> WidgetKind.SMALL
            hDp < 250f -> WidgetKind.MEDIUM
            wDp >= 220f && hDp >= 250f -> WidgetKind.LARGE
            else -> fallback
        }
    }

    /** 놓인 위젯마다 지금 올라가 있는 틀: 그림 한 장 / 묶음 / 묶음(두 번째 틀) */
    private fun currentLayout(context: Context, id: Int): Int {
        val store = context.getSharedPreferences(STACK_PREFS, Context.MODE_PRIVATE)
        return when {
            !store.contains("sig_$id") -> R.layout.widget_single
            store.getBoolean("second_$id", false) -> R.layout.widget_stack_b
            else -> R.layout.widget_stack
        }
    }

    private fun eachWidget(context: Context, action: (AppWidgetManager, Int) -> Unit) {
        val manager = AppWidgetManager.getInstance(context)
        for ((provider, _) in providers) {
            for (id in manager.getAppWidgetIds(ComponentName(context, provider))) {
                try {
                    action(manager, id)
                } catch (e: Exception) {
                }
            }
        }
    }

    /**
     * 안내 띠를 보이거나(text) 거둔다(null). 위젯을 다시 올리지 않고 그 글자만 바꾼다 —
     * 묶음을 건드리지 않으므로 보던 장이 그대로 남는다.
     */
    fun showNote(context: Context, text: String?) {
        eachWidget(context) { manager, id ->
            val views = RemoteViews(context.packageName, currentLayout(context, id))
            if (text == null) {
                views.setViewVisibility(R.id.widget_note, android.view.View.GONE)
            } else {
                views.setTextViewText(R.id.widget_note, text)
                views.setViewVisibility(R.id.widget_note, android.view.View.VISIBLE)
            }
            manager.partiallyUpdateAppWidget(id, views)
        }
    }

    /** 넘겨 보는 위젯을 position번째 장으로 넘긴다(묶음으로 올라가 있는 위젯만) */
    fun showPage(context: Context, position: Int) {
        eachWidget(context) { manager, id ->
            val layout = currentLayout(context, id)
            if (layout != R.layout.widget_single) {
                val views = RemoteViews(context.packageName, layout)
                views.setDisplayedChild(R.id.widget_stack, position)
                manager.partiallyUpdateAppWidget(id, views)
            }
        }
    }

    /** 놓인 위젯을 전부 다시 그린다. 돌려주는 값: 넘겨 보는 묶음을 새로 만든 위젯이 있었는지 */
    @Synchronized
    fun renderAll(context: Context): Boolean {
        var rebuilt = false
        val manager = AppWidgetManager.getInstance(context)
        val snap = WidgetStore.load(context)
        val painter = WidgetPainter(context)
        for ((provider, kind) in providers) {
            val component = ComponentName(context, provider)
            for (id in manager.getAppWidgetIds(component)) {
                try {
                    if (snap.accounts.size >= 2 || snap.managers.size >= 2) {
                        // 묶음은 내용이 바뀌었을 때만 새로 올린다. 이미 올린 묶음에 "내용이 바뀌었다"는 신호를 보내거나
                        // 같은 틀에 새 묶음을 끼우면, 넘겨 본 뒤에는 홈 화면 앱이 장을 다시 채우지 못해 위젯이 비어 버린다
                        // (에뮬레이터 실측 2026-12-24). 그래서 바뀔 때마다 똑같이 생긴 두 틀을 번갈아 올려 묶음을 통째로
                        // 새로 만들게 하고(맨 앞 장부터 다시 보인다), 바뀐 것이 없으면 손대지 않아 보던 장이 그대로 남는다.
                        val (w, h, _) = bitmapSize(context, manager, id, kind)
                        val signature = stackSignature(context, snap, w, h)
                        val store = context.getSharedPreferences(STACK_PREFS, Context.MODE_PRIVATE)
                        if (store.getString("sig_$id", null) != signature) {
                            val second = !store.getBoolean("second_$id", false)
                            manager.updateAppWidget(id, stackViews(context, provider, id, kind, signature, second))
                            store.edit().putString("sig_$id", signature).putBoolean("second_$id", second).commit()
                            rebuilt = true
                        }
                    } else {
                        forgetStack(context, id)
                        val (w, h, density) = bitmapSize(context, manager, id, kind)
                        val views = RemoteViews(context.packageName, R.layout.widget_single)
                        val drawKind = kindFor(w, h, density, kind)
                        views.setImageViewBitmap(R.id.widget_image, painter.paint(drawKind, w, h, density, snap, snap.accounts.firstOrNull()))
                        views.setOnClickPendingIntent(
                            R.id.widget_root,
                            PendingIntent.getActivity(context, 0, openAppIntent(context), PendingIntent.FLAG_UPDATE_CURRENT or immutable()),
                        )
                        views.setOnClickPendingIntent(
                            R.id.widget_refresh,
                            PendingIntent.getBroadcast(
                                context, 1, Intent(context, provider).setAction(ACTION_REFRESH).putExtra(EXTRA_USER, true),
                                PendingIntent.FLAG_UPDATE_CURRENT or immutable(),
                            ),
                        )
                        manager.updateAppWidget(id, views)
                    }
                } catch (e: Exception) {
                    // 한 위젯이 실패해도 나머지는 계속 그린다
                }
            }
        }
        return rebuilt
    }

    /** 묶음에 올린 내용의 표시: 이 값이 같으면 다시 올리지 않는다. 기기를 다시 켰거나 앱을 새로 깔면 값이 달라져 다시 올린다. */
    private fun stackSignature(context: Context, snap: WidgetSnapshot, widthPx: Int, heightPx: Int): String {
        val boot = try {
            android.provider.Settings.Global.getInt(context.contentResolver, "boot_count", 0)
        } catch (e: Exception) {
            0
        }
        val installed = try {
            context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
        } catch (e: Exception) {
            0L
        }
        // 주소는 같아도 뒤늦게 그림을 받으면 이름만 있던 묶음을 한 번 다시 그린다.
        val ready = snap.pictureAddresses.joinToString("") { if (WidgetPictures.bitmap(context, it) != null) "1" else "0" }
        // 새로고침 중 표시는 묶음에 그리지 않는다 (그 표시만 바뀌어도 묶음을 갈아 끼우면 보던 장이 맨 앞으로 돌아간다)
        return "$boot|$installed|$widthPx|$heightPx|${snap.copy(refreshing = false).hashCode()}|$ready"
    }

    /** 묶음으로 올린 기록을 지운다 (그림 한 장으로 바뀌었거나 위젯을 뗐을 때) */
    fun forgetStack(context: Context, id: Int) {
        val store = context.getSharedPreferences(STACK_PREFS, Context.MODE_PRIVATE)
        if (store.contains("sig_$id")) store.edit().remove("sig_$id").remove("second_$id").apply()
    }

    private fun stackViews(
        context: Context, provider: Class<out PanenkaWidgetProvider>, id: Int, kind: WidgetKind, signature: String, second: Boolean,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, if (second) R.layout.widget_stack_b else R.layout.widget_stack)
        val service = Intent(context, WidgetStackService::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            .putExtra(EXTRA_KIND, kind.name)
            .putExtra(EXTRA_SIGNATURE, signature)
        // 위젯마다, 그리고 내용이 바뀔 때마다 다른 주소 — 서로 섞이지 않고, 예전 묶음이 기억해 둔 그림을 다시 쓰지 않는다
        service.data = Uri.parse(service.toUri(Intent.URI_INTENT_SCHEME))
        @Suppress("DEPRECATION")
        views.setRemoteAdapter(R.id.widget_stack, service)
        views.setPendingIntentTemplate(
            R.id.widget_stack,
            PendingIntent.getBroadcast(
                context, 2, Intent(context, provider).setAction(ACTION_ITEM),
                PendingIntent.FLAG_UPDATE_CURRENT or mutable(),
            ),
        )
        return views
    }
}
