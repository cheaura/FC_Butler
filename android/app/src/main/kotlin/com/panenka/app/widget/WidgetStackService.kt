package com.panenka.app.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.panenka.app.R

// 계정이 여럿일 때: 위젯 안에서 위아래로 밀어 넘기는 계정 묶음 (주 계정이 맨 앞) — 2026-12-23
// 매크로 계정이 아니고 지정한 감독이 여럿일 때도 같은 묶음을 쓴다 (지정한 순서) — 2026-12-24

class WidgetStackService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val kind = try {
            WidgetKind.valueOf(intent.getStringExtra(WidgetUpdater.EXTRA_KIND) ?: "MEDIUM")
        } catch (e: Exception) {
            WidgetKind.MEDIUM
        }
        return WidgetStackFactory(applicationContext, id, kind)
    }
}

class WidgetStackFactory(private val context: Context, private val widgetId: Int, private val kind: WidgetKind) :
    RemoteViewsService.RemoteViewsFactory {
    private var snap: WidgetSnapshot = WidgetSnapshot(emptyList(), "", false, false)
    private val painter = WidgetPainter(context)

    override fun onCreate() {}

    override fun onDataSetChanged() {
        // 새로고침 중 표시는 묶음에 그리지 않는다 (WidgetUpdater.stackSignature 참고)
        snap = WidgetStore.load(context).copy(refreshing = false)
    }

    override fun onDestroy() {}

    override fun getCount(): Int = if (snap.managers.isNotEmpty()) snap.managers.size else snap.accounts.size

    override fun getViewAt(position: Int): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_stack_item)
        val account = snap.accounts.getOrNull(position)
        val manager = AppWidgetManager.getInstance(context)
        val (w, h, density) = WidgetUpdater.bitmapSize(context, manager, widgetId, kind)
        val drawKind = WidgetUpdater.kindFor(w, h, density, kind)
        // 그림은 파일로 저장해 주소만 넘긴다 (통째로 넘기면 묶음이 기억하는 용량을 넘겨 비어 보인다)
        val bitmap = painter.paint(drawKind, w, h, density, snap, account, snap.managers.getOrNull(position))
        views.setImageViewUri(R.id.item_image, WidgetImages.save(context, "stack_${widgetId}_$position", bitmap))
        bitmap.recycle()
        views.setOnClickFillInIntent(R.id.item_root, Intent().putExtra(WidgetUpdater.EXTRA_REFRESH, false))
        // 누른 장의 번호도 함께 넘긴다 — 새 값으로 묶음이 다시 만들어져도 보던 장으로 되돌리는 데 쓴다
        views.setOnClickFillInIntent(
            R.id.item_refresh,
            Intent().putExtra(WidgetUpdater.EXTRA_REFRESH, true).putExtra(WidgetUpdater.EXTRA_POSITION, position),
        )
        return views
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long = position.toLong()

    override fun hasStableIds(): Boolean = true
}
