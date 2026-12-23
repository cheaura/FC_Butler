package com.panenka.app.widget

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.graphics.Bitmap
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException
import java.util.UUID

// 넘겨 보는 위젯의 계정 그림을 홈 화면 앱에 파일로 건넨다 — 2026-12-23
//   묶음(StackView)은 그림을 통째로 넘기면 기억해 두는 용량(2MB)을 넘겨 비어 보인다.
//   그래서 그림을 파일로 저장하고 주소만 넘긴다. 주소에는 기기마다 다른 무작위 값이 들어가
//   그 주소를 받은 홈 화면 앱만 그림을 읽을 수 있다.

class WidgetImageProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val context = context ?: throw FileNotFoundException()
        val parts = uri.pathSegments
        if (parts.size != 3 || parts[0] != WidgetImages.secret(context)) throw FileNotFoundException()
        val file = File(WidgetImages.folder(context), parts[1])
        if (file.parentFile != WidgetImages.folder(context) || !file.isFile) throw FileNotFoundException()
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri): String = "image/png"
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}

object WidgetImages {
    private const val AUTHORITY = "com.panenka.app.widgetimage"
    private const val PREFS = "panenka_widget"
    private const val KEY_SECRET = "image_secret"

    fun folder(context: Context): File = File(context.cacheDir, "widget_images").apply { mkdirs() }

    fun secret(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.getString(KEY_SECRET, null)?.let { return it }
        val made = UUID.randomUUID().toString().replace("-", "")
        prefs.edit().putString(KEY_SECRET, made).commit()
        return made
    }

    /** 그림을 저장하고 홈 화면 앱에 넘길 주소를 돌려준다. 주소 끝의 숫자는 그림이 바뀔 때마다 달라진다(새로 읽게 하려고). */
    fun save(context: Context, name: String, bitmap: Bitmap): Uri {
        val file = File(folder(context), "$name.png")
        val temp = File(folder(context), "$name.tmp")
        temp.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        if (!temp.renameTo(file)) {
            file.delete()
            temp.renameTo(file)
        }
        return Uri.parse("content://$AUTHORITY/${secret(context)}/$name.png/${System.currentTimeMillis()}")
    }
}
