package com.panenka.app

import com.panenka.app.widget.WidgetUpdater
import io.flutter.embedding.android.FlutterActivity

class MainActivity: FlutterActivity() {
    // 앱을 나갈 때 홈 화면 위젯을 새 값으로 맞춘다 (로그인·로그아웃도 이때 반영된다)
    override fun onPause() {
        super.onPause()
        try {
            WidgetUpdater.requestRefresh(applicationContext)
        } catch (e: Exception) {
        }
    }
}
