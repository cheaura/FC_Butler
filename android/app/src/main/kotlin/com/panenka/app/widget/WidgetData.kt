package com.panenka.app.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import android.util.LruCache
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.net.URLEncoder
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.concurrent.thread

// 홈 화면 위젯이 쓰는 값 (2026-12-23)
//   서버 상태 조회(/api/user/dashboard/status?lite=1)를 위젯이 직접 불러 와 기기에 저장해 두고,
//   그 값을 계정별 화면 값(WidgetAccount)으로 바꿔 그린다. 앱이 꺼져 있어도 새로고침이 된다.
//
// 매크로 계정이 아닐 때 (2026-12-24)
//   매크로 상태는 매크로 계정에만 있다. 로그인하지 않았거나 앱에서 가입한 계정이면
//   감독명 조회(/api/user/lookup/manager, 로그인 없이 됨)로 넥슨 랭킹 값을 받아 감독명 랭킹(WidgetManager)을 그린다.
//   보여 줄 감독은 앱 검색 화면에서 지정한 감독(최대 3명 — 여럿이면 위젯 안에서 위아래로 넘겨 본다),
//   지정하지 않았으면 앱에서 가입한 계정의 아이디(= 감독명)다.

/** 경기 중일 때의 값 */
data class WidgetMatch(
    val phase: String,
    val clock: String,
    val minute: Float,
    val myName: String,
    val oppName: String,
    val myScore: Int,
    val oppScore: Int,
    val myGoalMinutes: List<Float>,
    val oppGoalMinutes: List<Float>,
    val myCrest: String = "",     // 없으면 이 계정에 보관해 둔 그림을 쓴다.
    val oppCrest: String = "",    // 이번 상대의 팀컬러 그림. 지난 경기나 다른 계정에서 가져오지 않는다.
)

/** 직전 경기 한 줄 (예: 3 : 1 승) */
data class WidgetLastMatch(val score: String, val result: String)

/** 직전 경기에서 확인한 증감. 비교할 수 없는 항목은 비워 둔다. */
data class WidgetChanges(val score: Int? = null, val rank: Int? = null) {
    val visible: Boolean get() = score != null || rank != null

    // 계정 넘김 위젯은 화면 값의 해시로 중복 갱신을 거른다. 기본 Int? 해시는 null과 0이 같아 구별해 준다.
    override fun hashCode(): Int = "$score/$rank".hashCode()
}

/** 계정 하나의 화면 값 */
data class WidgetAccount(
    val name: String,
    val tierKey: String,
    val tierText: String,
    val score: String,          // 쉼표가 들어간 랭킹 점수 (없으면 빈 글자)
    val rank: String,           // "2,775위" (순위가 없는 등급은 빈 글자)
    val online: Boolean,
    val running: Boolean,       // 지금 돌고 있는지 (점 표시)
    val match: WidgetMatch?,    // 경기 중이면 값이 있다
    val stateTitle: String,     // 경기 중이 아닐 때의 제목 (매칭 대기 중 · 일시정지 · 꺼져 있음 …)
    val stateSub: String,
    val lastMatch: WidgetLastMatch?,
    val wins: Int,
    val draws: Int,
    val losses: Int,
    val recent: List<Char>,     // 최근 20경기: 'W' 'D' 'L' (오래된 것부터)
    val tierLogo: String = "",  // 등급 로고 그림 주소 (없으면 빈 글자 — 글자만 그린다)
    val crest: String = "",     // 팀컬러 그림 주소 (넥슨 랭킹 1만 위 안일 때만 있다)
    val changes: WidgetChanges = WidgetChanges(),
) {
    val total: Int get() = wins + draws + losses
    val winRate: Int get() = if (total > 0) Math.round(wins * 100f / total) else 0

    /** 띠·작은 위젯에 쓰는 짧은 상태 글자 */
    val shortState: String
        get() = when {
            !online -> "꺼짐"
            match != null -> "경기 중"
            stateTitle == "일시정지" -> "일시정지"
            running -> "실행 중"
            else -> "대기"
        }
}

/** 감독명 랭킹이 어떤 상태인지 */
enum class ManagerState {
    RANKED,      // 랭킹 안 — 값이 다 있다
    OUT,         // 랭킹 1만 위 밖 (감독은 있음)
    NOT_FOUND,   // 그런 감독명이 없음
    EMPTY,       // 보여 줄 감독을 아직 지정하지 않음
    PENDING,     // 지정했지만 아직 값을 받지 못함
}

/** 감독명 랭킹의 화면 값 (매크로 계정이 아닐 때) */
data class WidgetManager(
    val name: String,
    val modeLabel: String,      // 감독모드 · 1vs1 · 2vs2
    val state: ManagerState,
    val tierKey: String = "기타",
    val tierText: String = "",
    val score: String = "",     // 쉼표가 들어간 랭킹 점수
    val rank: String = "",      // "3,215" ('위'는 그릴 때 붙인다)
    val winRate: String = "",   // "48.8%"
    val topPct: Float? = null,  // 랭커 가운데 승률 상위 몇 %인지 (없으면 null)
    val pool: Int = 0,          // 그 비율을 낸 랭커 수
    val wins: String = "",      // 시즌 전적 (쉼표가 들어간 글자)
    val draws: String = "",
    val losses: String = "",
    val price: String = "",     // 구단 가치
    val teamColor: String = "",
    val formation: String = "",
    val bestTier: String = "",  // 최고 등급 "슈퍼 챔피언스 · 2026-12-08"
    val asOf: String = "",      // 넥슨 랭킹 기준 시각 "22시"
    val tierLogo: String = "",  // 등급 로고 그림 주소
    val crest: String = "",     // 팀컬러 그림 주소 (랭킹 1만 위 안일 때만 있다)
)

/** 위젯 전체가 쓰는 값 */
data class WidgetSnapshot(
    val accounts: List<WidgetAccount>,
    val fetchedAt: String,      // "21:40" (받은 적이 없으면 빈 글자)
    val needLogin: Boolean,
    val refreshing: Boolean,
    val managers: List<WidgetManager> = emptyList(),   // 값이 있으면 매크로 계정이 아니다 — 감독명 랭킹을 그린다 (지정한 순서)
) {
    /** 맨 앞 감독 (매크로 계정이면 null) */
    val manager: WidgetManager? get() = managers.firstOrNull()

    /** 이 화면 값이 쓰는 그림 주소들 (등급 로고 · 팀컬러 그림) */
    val pictureAddresses: List<String>
        get() = (accounts.flatMap { listOf(it.tierLogo, it.crest, it.match?.oppCrest.orEmpty()) } +
            managers.flatMap { listOf(it.tierLogo, it.crest) }).filter { it.isNotEmpty() }.distinct()
}

/**
 * 위젯에 그리는 그림(등급 로고 · 팀컬러 그림) 보관함 (2026-12-24).
 * 값을 받을 때 미리 내려받아 파일로 두고, 그릴 때는 파일만 읽는다.
 */
object WidgetPictures {
    // 매 경기 상대가 바뀌어도 자주 쓰는 그림만 메모리에 남긴다.
    private val memory = object : LruCache<String, Bitmap>(4 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.byteCount
    }
    private val pending = HashMap<String, Thread>()

    private fun file(context: Context, address: String): File? {
        if (address.isEmpty()) return null
        val dir = File(context.filesDir, "widget_images")
        if (!dir.exists()) dir.mkdirs()
        // 주소의 글자·숫자만 남겨 파일 이름으로 쓴다
        return File(dir, address.map { if (it.isLetterOrDigit()) it else '_' }.joinToString("").takeLast(120))
    }

    /** 넥슨의 그림 주소만 https로 통일한다. 오류 문구·빈 값은 이름만 표시한다. */
    fun secure(value: String?): String {
        val address = value?.trim().orEmpty()
        if (address.isEmpty() || address.length > 2048) return ""
        val uri = runCatching { URI(if (address.startsWith("//")) "https:$address" else address) }.getOrNull() ?: return ""
        if (!uri.scheme.equals("https", true) && !uri.scheme.equals("http", true)) return ""
        val host = uri.host?.lowercase(Locale.ROOT) ?: return ""
        if (uri.userInfo != null || (uri.port != -1 && uri.port != 443) || uri.path.isNullOrBlank() || uri.path == "/") return ""
        if (host != "nexon.com" && !host.endsWith(".nexon.com") &&
            !host.endsWith(".nexon.co.kr") && !host.endsWith(".nexoncdn.co.kr")) return ""
        return "https://$host${uri.rawPath}" + (uri.rawQuery?.let { "?$it" } ?: "")
    }

    /** 보관해 둔 그림. 아직 내려받지 못했으면 null — 그 자리는 그림 없이 그린다. */
    fun bitmap(context: Context, address: String): Bitmap? {
        if (address.isEmpty()) return null
        memory.get(address)?.let { return it }
        val target = file(context, address) ?: return null
        if (!target.exists()) return null
        val decoded = try {
            BitmapFactory.decodeFile(target.path)
        } catch (e: Exception) {
            null
        } ?: return null
        memory.put(address, decoded)
        return decoded
    }

    /** 자동 갱신과 수동 새로고침이 겹쳐도 같은 그림은 한 번만 받는다. */
    fun fetch(context: Context, addresses: List<String>, waitMs: Long) {
        if (waitMs < 300L) return
        val deadline = System.currentTimeMillis() + waitMs
        val workers = addresses.distinct().filter { bitmap(context, it) == null }.map { address ->
            synchronized(pending) {
                pending.getOrPut(address) {
                    thread {
                        try {
                            if (download(context, address) && System.currentTimeMillis() >= deadline) {
                                // 첫 그림에 늦은 경우에도 현재 계정과 경기 값으로 다시 그린다.
                                WidgetUpdater.renderAll(context)
                            }
                        } catch (e: Exception) {
                            Log.w("PanenkaWidget", "그림을 받지 못했습니다: $e")
                        } finally {
                            synchronized(pending) { pending.remove(address) }
                        }
                    }
                }
            }
        }
        workers.forEach { it.join((deadline - System.currentTimeMillis()).coerceAtLeast(1L)) }
    }

    private fun download(context: Context, address: String): Boolean {
        if (!address.startsWith("https://") && !address.startsWith("http://10.0.2.2")) return false
        val target = file(context, address) ?: return false
        val connection = URL(address).openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 3000
            connection.readTimeout = 3000
            if (connection.responseCode != 200 || connection.contentLength > 400_000) return false
            // 길이를 알 수 없는 응답도 상한까지만 읽고, 지나치게 큰 그림은 펼치지 않는다.
            val bytes = ByteArray(400_001)
            var length = 0
            connection.inputStream.use { stream ->
                while (length < bytes.size) {
                    val n = stream.read(bytes, length, bytes.size - length)
                    if (n <= 0) break
                    length += n
                }
            }
            if (length !in 1..400_000) return false
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, length, bounds)
            if (bounds.outWidth !in 1..1024 || bounds.outHeight !in 1..1024) return false
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, length) ?: return false
            val temp = File(target.path + ".part")
            temp.outputStream().use { it.write(bytes, 0, length) }
            if (!temp.renameTo(target)) return false
            memory.put(address, bitmap)
            return true
        } finally {
            connection.disconnect()
        }
    }
}

object WidgetStore {
    private const val PREFS = "panenka_widget"
    private const val KEY_JSON = "status_json"
    private const val KEY_TIME = "fetched_at"
    private const val KEY_NEED_LOGIN = "need_login"
    private const val KEY_REFRESHING = "refreshing_until"
    private const val KEY_CRESTS = "crests_json"                   // 매크로 계정의 팀컬러 그림 주소 {"감독명": {"url": 주소, "until": 다시 물어볼 때}}
    private const val KEY_MANAGERS_JSON = "managers_json"          // 감독별 조회 값 {"모드|감독명": 응답 본문}
    private const val MAX_MANAGERS = 3                             // 지정할 수 있는 감독 수 (앱의 WidgetManagerStore.maxCount와 같게)
    private const val FLUTTER_PREFS = "FlutterSharedPreferences"   // 앱(shared_preferences)이 토큰을 두는 곳
    private const val BASE_URL = "https://api.panenka9.com"

    private val tierKeys = listOf("슈퍼챔피언스", "챔피언스", "마스터", "월드클래스", "프로", "챌린저")
    private val modeLabels = mapOf("manager" to "감독모드", "1vs1" to "1vs1", "2vs2" to "2vs2")

    // 넥슨 등급 그림 번호(ico_rank0~20) 순서의 등급 이름 — 앱의 lib/utils/tier_names.dart와 같은 표
    private val tierOrder = listOf(
        "슈퍼 챔피언스", "챔피언스", "슈퍼 챌린지", "챌린저1", "챌린저2", "챌린저3", "마스터1", "마스터2", "마스터3",
        "월드클래스1", "월드클래스2", "월드클래스3", "프로1", "프로2", "프로3", "세미프로1", "세미프로2", "세미프로3",
        "유망주1", "유망주2", "유망주3",
    )

    /** 등급 이름을 짧게: "챔피언스감독" → "챔피언스", "마스터1부감독" → "마스터1" */
    fun shortTier(value: String): String {
        var name = if (value.endsWith("감독") && value.length > 2) value.dropLast(2) else value
        if (name.length >= 2 && name.endsWith("부") && name[name.length - 2].isDigit()) name = name.dropLast(1)
        return name
    }

    /**
     * 등급 이름 → 넥슨 등급 로고 주소. 감독모드용은 'MANAGER' 띠가 있는 그림, 1vs1·2vs2용은 띠가 없는 그림(앱 전적 목록과 같은 규칙).
     * 표에 없는 이름(배치 경기 등)은 빈 글자.
     */
    fun tierLogoAddress(tierText: String, managerBand: Boolean): String {
        val clean = shortTier(tierText).replace(" ", "")
        if (clean.isEmpty()) return ""
        val index = tierOrder.indexOfFirst { it.replace(" ", "") == clean }
        if (index < 0) return ""
        return "https://ssl.nexon.com/s2/game/fo4/obt/rank/large/update_2026/ico_rank$index${if (managerBand) "_m" else ""}.png"
    }

    /** 위젯에 보여 줄 감독 */
    data class Target(val name: String, val mode: String) {
        val key: String get() = "$mode|$name"
    }

    fun tierKey(tierText: String): String {
        val clean = tierText.replace(" ", "")
        return tierKeys.firstOrNull { clean.contains(it) } ?: "기타"
    }

    private fun flutterPrefs(context: Context) = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)

    private fun token(context: Context): String? = flutterPrefs(context).getString("flutter.auth_token", null)

    /** 매크로 계정으로 로그인해 있는지. 아니면(로그인 안 함 · 앱에서 가입한 계정) 감독명 랭킹을 보여 준다. */
    fun isMacro(context: Context): Boolean =
        !token(context).isNullOrEmpty() && flutterPrefs(context).getString("flutter.account_type", null) != "public"

    /** 보여 줄 감독들: 앱에서 지정한 감독(최대 3명, 지정한 순서), 없으면 앱에서 가입한 계정의 아이디(= 감독명). 둘 다 없으면 빈 목록. */
    fun targets(context: Context): List<Target> {
        val prefs = flutterPrefs(context)
        val out = ArrayList<Target>()
        try {
            val picked = prefs.getString("flutter.widget_manager_v1", null)?.trim()
            if (!picked.isNullOrEmpty()) {
                // 목록([{name, mode}, …]) — 한 명만 저장하던 모양({name, mode})도 읽는다
                val items = if (picked.startsWith("[")) JSONArray(picked) else JSONArray().put(JSONObject(picked))
                for (i in 0 until items.length()) {
                    val item = items.optJSONObject(i) ?: continue
                    val name = item.optString("name", "").trim()
                    val mode = item.optString("mode", "manager").let { if (modeLabels.containsKey(it)) it else "manager" }
                    if (name.isEmpty() || out.any { it.name == name && it.mode == mode }) continue
                    out.add(Target(name, mode))
                    if (out.size >= MAX_MANAGERS) break
                }
            }
        } catch (e: Exception) {
            // 지정 값을 읽지 못하면 지정하지 않은 것으로 본다
            out.clear()
        }
        if (out.isEmpty()) {
            val username = prefs.getString("flutter.username", null)?.trim()
            if (!token(context).isNullOrEmpty() && !username.isNullOrEmpty()) out.add(Target(username, "manager"))
        }
        return out
    }

    /** 저장해 둔 감독별 조회 값 */
    private fun savedManagers(context: Context): JSONObject = try {
        JSONObject(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_MANAGERS_JSON, null) ?: "{}")
    } catch (e: Exception) {
        JSONObject()
    }

    /** 받는 중 표시. 끝 시각으로 적어 둬서, 받는 도중에 앱이 꺼져도 표시가 계속 남지 않는다. */
    fun setRefreshing(context: Context, on: Boolean) {
        val until = if (on) System.currentTimeMillis() + 15_000L else 0L
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putLong(KEY_REFRESHING, until).commit()
    }

    /** 서버 주소. 시험용 빌드(디버그)에서만 저장해 둔 다른 주소를 쓸 수 있다. */
    private fun baseUrl(context: Context): String {
        val debuggable = (context.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val override = if (debuggable) context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("debug_base_url", null) else null
        return if (override.isNullOrEmpty()) BASE_URL else override
    }

    /** 서버에서 지금 값을 받아 저장한다. 받았으면 true. (네트워크를 쓰므로 화면 스레드에서 부르지 말 것) */
    fun fetch(context: Context): Boolean {
        val startedAt = System.currentTimeMillis()
        val macro = isMacro(context)
        val got = if (macro) fetchStatus(context) else fetchManager(context)
        // 그림(등급 로고 · 팀컬러 그림)은 남은 시간 안에서만 받는다 — 위젯에 주어진 시간(약 10초)을 넘기지 않으려고
        try {
            if (macro) refreshCrests(context, 6500L - (System.currentTimeMillis() - startedAt))
            WidgetPictures.fetch(context, load(context).pictureAddresses, 7500L - (System.currentTimeMillis() - startedAt))
        } catch (e: Exception) {
            Log.w("PanenkaWidget", "그림을 준비하지 못했습니다: $e")
        }
        return got
    }

    private fun savedCrests(context: Context): JSONObject = try {
        JSONObject(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_CRESTS, null) ?: "{}")
    } catch (e: Exception) {
        JSONObject()
    }

    /**
     * 내 팀컬러는 경기 중 받은 값을 우선하고, 없는 계정만 감독명으로 조회한다.
     * 조회 한 번마다 서버가 넥슨 랭킹을 읽으므로 6시간에 한 번만 묻고, 받지 못했으면 30분 뒤에 다시 묻는다.
     */
    private fun refreshCrests(context: Context, waitMs: Long) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_NEED_LOGIN, false)) return
        val accounts = parseAccounts(prefs.getString(KEY_JSON, null)).filter { it.name.isNotEmpty() }
        val names = accounts.map { it.name }.distinct()
        val saved = savedCrests(context)
        val now = System.currentTimeMillis()
        var changed = false
        for (account in accounts) {
            val address = account.match?.myCrest.orEmpty()
            if (address.isEmpty()) continue
            val old = saved.optJSONObject(account.name)
            if (old != null && old.optString("url") == address && old.optLong("until", 0L) >= now) continue
            saved.put(account.name, JSONObject().put("url", address).put("until", now + 6 * 3600_000L))
            changed = true
        }
        val due = names.filter { waitMs >= 1500L && (saved.optJSONObject(it)?.optLong("until", 0L) ?: 0L) < now }.take(4)
        if (due.isEmpty() && !changed) return
        val token = token(context)
        val bodies = arrayOfNulls<String>(due.size)
        val workers = due.mapIndexed { i, name ->
            thread {
                try {
                    bodies[i] = fetchOneManager(context, Target(name, "manager"), token)
                } catch (e: Exception) {
                    Log.w("PanenkaWidget", "팀컬러 그림 주소를 받지 못했습니다: $e")
                }
            }
        }
        val deadline = now + waitMs
        workers.forEach { it.join((deadline - System.currentTimeMillis()).coerceAtLeast(1L)) }
        val merged = JSONObject()
        for (name in names) saved.optJSONObject(name)?.let { merged.put(name, it) }   // 지금 없는 계정 것은 버린다
        due.forEachIndexed { i, name ->
            val body = bodies[i]
            if (body != null) {
                // 랭킹 1만 위 밖이면 그림 주소가 없다 → 빈 글자로 적어 둔다
                val data = JSONObject(body).optJSONObject("data")
                val address = if (data == null || data.isNull("team_color_img")) "" else WidgetPictures.secure(data.optString("team_color_img", "").trim())
                merged.put(name, JSONObject().put("url", address).put("until", now + 6 * 3600_000L))
            } else {
                merged.put(name, JSONObject().put("url", saved.optJSONObject(name)?.optString("url", "") ?: "").put("until", now + 1800_000L))
            }
        }
        prefs.edit().putString(KEY_CRESTS, merged.toString()).commit()
    }

    /**
     * 서버에 한 번 묻는다. 돌려주는 값: (응답 코드, 본문) — 연결하지 못했으면 null.
     * 연결이 곧바로(1.5초 안에) 끊긴 경우에만 한 번 더 묻는다. 화면이 꺼져 있다 깨어난 직후에는 첫 연결이 끊기는 일이 있다.
     * 오래 기다리다 실패한 경우에는 다시 묻지 않는다 — 위젯에 주어진 시간(약 10초)을 넘기지 않으려고.
     */
    private fun httpGet(context: Context, path: String, token: String?, what: String): Pair<Int, String>? {
        for (attempt in 1..2) {
            val started = System.currentTimeMillis()
            var connection: HttpURLConnection? = null
            try {
                connection = URL(baseUrl(context) + path).openConnection() as HttpURLConnection
                connection.connectTimeout = 4000
                connection.readTimeout = 4500
                if (!token.isNullOrEmpty()) connection.setRequestProperty("Authorization", "Bearer $token")
                val code = connection.responseCode
                val body = if (code == 200) connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() } else ""
                return code to body
            } catch (e: Exception) {
                Log.w("PanenkaWidget", "$what 받지 못했습니다 (${attempt}번째): $e")
                if (attempt == 2 || System.currentTimeMillis() - started > 1500L) return null
            } finally {
                connection?.disconnect()
            }
        }
        return null
    }

    /**
     * 감독명 랭킹 받기 (매크로 계정이 아닐 때). 지정한 감독이 여럿이면 한꺼번에 묻는다(차례로 물으면 위젯에 주어진 시간을 넘긴다).
     * 받지 못한 감독은 예전 값을 그대로 두고, 지정에서 빠진 감독의 값은 버린다. 한 명이라도 받았으면 true.
     */
    private fun fetchManager(context: Context): Boolean {
        val targets = targets(context)
        if (targets.isEmpty()) return false
        val token = token(context)
        val bodies = arrayOfNulls<String>(targets.size)
        val workers = targets.mapIndexed { i, target ->
            thread {
                try {
                    bodies[i] = fetchOneManager(context, target, token)
                } catch (e: Exception) {
                    Log.w("PanenkaWidget", "감독명 랭킹을 받지 못했습니다: $e")
                }
            }
        }
        workers.forEach { it.join(9500L) }
        val old = savedManagers(context)
        val merged = JSONObject()
        var got = false
        targets.forEachIndexed { i, target ->
            val body = bodies[i]
            if (body != null) {
                merged.put(target.key, body)
                got = true
            } else if (old.has(target.key)) {
                merged.put(target.key, old.optString(target.key))
            }
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_MANAGERS_JSON, merged.toString()).commit()
        return got
    }

    /** 감독 한 명의 랭킹 응답 본문. 받지 못했으면 null. */
    private fun fetchOneManager(context: Context, target: Target, token: String?): String? {
        val query = "name=${URLEncoder.encode(target.name, "UTF-8")}&mode=${target.mode}"
        val (code, body) = httpGet(context, "/api/user/lookup/manager?$query", token, "감독명 랭킹을") ?: return null
        if (code != 200) {
            Log.w("PanenkaWidget", "감독명 랭킹 응답 코드 $code")
            return null   // 넥슨 쪽 응답 없음(502) 등 — 예전 값을 그대로 둔다
        }
        return try {
            if (JSONObject(body).optBoolean("success", false)) body else null
        } catch (e: Exception) {
            Log.w("PanenkaWidget", "감독명 랭킹 응답을 읽지 못했습니다: $e")
            null
        }
    }

    /** 매크로 상태 받기 (매크로 계정) */
    private fun fetchStatus(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val token = token(context)
        if (token.isNullOrEmpty()) {
            prefs.edit().putBoolean(KEY_NEED_LOGIN, true).commit()
            return false
        }
        val (code, body) = httpGet(context, "/api/user/dashboard/status?lite=1", token, "매크로 상태를") ?: return false
        if (code == 401) {
            prefs.edit().putBoolean(KEY_NEED_LOGIN, true).commit()
            return false
        }
        if (code != 200) return false
        try {
            if (!JSONObject(body).optBoolean("success", false)) return false
        } catch (e: Exception) {
            Log.w("PanenkaWidget", "매크로 상태 응답을 읽지 못했습니다: $e")
            return false
        }
        prefs.edit()
            .putString(KEY_JSON, body)
            .putString(KEY_TIME, SimpleDateFormat("HH:mm", Locale.KOREA).format(Date()))
            .putBoolean(KEY_NEED_LOGIN, false)
            .commit()
        return true
    }

    /** 저장해 둔 값을 화면 값으로 바꾼다 (주 계정이 맨 앞) */
    fun load(context: Context): WidgetSnapshot {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val refreshing = System.currentTimeMillis() < prefs.getLong(KEY_REFRESHING, 0L)
        if (!isMacro(context)) {
            val saved = savedManagers(context)
            val managers = targets(context).map { target ->
                try {
                    if (saved.has(target.key)) parseManager(saved.optString(target.key), target) else pendingManager(target)
                } catch (e: Exception) {
                    pendingManager(target)
                }
            }
            // 지정한 감독이 없으면 "감독을 지정해 주세요" 한 장
            return WidgetSnapshot(emptyList(), "", false, refreshing, managers.ifEmpty { listOf(WidgetManager("", "", ManagerState.EMPTY)) })
        }
        val needLogin = prefs.getBoolean(KEY_NEED_LOGIN, false) || token(context).isNullOrEmpty()
        val time = prefs.getString(KEY_TIME, "") ?: ""
        val crests = savedCrests(context)
        val accounts = try {
            parseAccounts(prefs.getString(KEY_JSON, null)).map { account ->
                val liveCrest = account.match?.myCrest.orEmpty()
                account.copy(crest = liveCrest.ifEmpty { WidgetPictures.secure(crests.optJSONObject(account.name)?.optString("url")) })
            }
        } catch (e: Exception) {
            emptyList()
        }
        return WidgetSnapshot(if (needLogin) emptyList() else accounts, time, needLogin, refreshing)
    }

    private fun pendingManager(target: Target): WidgetManager =
        WidgetManager(target.name, modeLabels[target.mode] ?: "", ManagerState.PENDING)

    /** 감독명 조회 응답을 화면 값으로 바꾼다 */
    fun parseManager(body: String?, target: Target): WidgetManager {
        if (body.isNullOrEmpty()) return pendingManager(target)
        val root = JSONObject(body)
        val modeLabel = modeLabels[target.mode] ?: ""
        val asOf = Regex("(\\d{1,2})시").find(root.optString("date_info", ""))?.let { "${it.groupValues[1].toInt()}시" } ?: ""
        // 최고 등급: 지금 보는 모드의 것 (2vs2는 넥슨이 주지 않는다)
        var bestTier = ""
        root.optJSONObject("max_division")?.optJSONObject(target.mode)?.let { best ->
            val tier = best.optString("tier", "")
            val date = best.optString("date", "")
            if (tier.isNotEmpty()) bestTier = if (date.isNotEmpty()) "$tier · $date" else tier
        }
        if (!root.optBoolean("found", false)) {
            val state = if (root.optBoolean("api_found", false)) ManagerState.OUT else ManagerState.NOT_FOUND
            return WidgetManager(target.name, modeLabel, state, bestTier = bestTier, asOf = asOf)
        }
        val d = root.optJSONObject("data") ?: JSONObject()
        fun text(key: String): String = if (d.isNull(key)) "" else d.optString(key, "").trim()
        // 등급 이름은 그림 번호에서 다시 구한다 (서버 글자는 옛 표 때문에 틀릴 때가 있다 — 앱과 같은 방식)
        val iconIndex = Regex("ico_rank(\\d+)").find(text("tier_icon").substringAfterLast('/'))?.groupValues?.get(1)?.toIntOrNull()
        val tierText = iconIndex?.let { tierOrder.getOrNull(it) } ?: text("tier").let { if (it == "티어 정보 없음") "" else it }
        val record = text("wdl").split("|").map { number(it) }
        val topPct = if (!d.isNull("win_rate_top_pct") && d.opt("win_rate_top_pct") is Number) d.optDouble("win_rate_top_pct").toFloat() else null
        return WidgetManager(
            name = target.name, modeLabel = modeLabel, state = ManagerState.RANKED,
            tierKey = tierKey(tierText), tierText = tierText,
            score = number(d.opt("score")), rank = number(d.opt("rank")),
            winRate = text("win_rate"), topPct = topPct, pool = d.optInt("win_rate_pool", 0),
            wins = record.getOrNull(0) ?: "", draws = record.getOrNull(1) ?: "", losses = record.getOrNull(2) ?: "",
            price = text("price"), teamColor = text("team_color"), formation = text("formation"),
            bestTier = bestTier, asOf = asOf,
            tierLogo = tierLogoAddress(tierText, target.mode == "manager"),
            crest = WidgetPictures.secure(text("team_color_img")),
        )
    }

    fun parseAccounts(body: String?): List<WidgetAccount> {
        if (body.isNullOrEmpty()) return emptyList()
        val list = JSONObject(body).optJSONArray("accounts") ?: return emptyList()
        val parsed = ArrayList<Pair<Boolean, WidgetAccount>>()
        for (i in 0 until list.length()) {
            val item = list.optJSONObject(i) ?: continue
            parsed.add(item.optBoolean("is_primary", false) to parseAccount(item))
        }
        return parsed.sortedByDescending { it.first }.map { it.second }
    }

    private fun number(value: Any?): String {
        val text = value?.toString()?.replace(",", "")?.trim() ?: return ""
        val n = text.toDoubleOrNull() ?: return ""
        return NumberFormat.getIntegerInstance(Locale.KOREA).format(Math.round(n))
    }

    private fun floats(array: JSONArray?): List<Float> {
        if (array == null) return emptyList()
        val out = ArrayList<Float>()
        for (i in 0 until array.length()) {
            val v = array.opt(i)
            if (v is Number) out.add(v.toFloat())
        }
        return out
    }

    private fun minuteOf(clock: String): Float {
        val parts = clock.split(":")
        return (parts[0].toIntOrNull() ?: 0) + (parts.getOrNull(1)?.toIntOrNull() ?: 0) / 60f
    }

    private fun parseAccount(a: JSONObject): WidgetAccount {
        val name = a.optString("username", "")
        val online = a.optString("status") == "online"
        // 배치 경기 진행 중에는 등급·랭킹 점수·순위가 아직 없다 → 등급 자리에 '배치 경기'라고 쓴다(매크로 미니모드와 같은 표기)
        val placement = online && a.optJSONObject("live_view")?.optBoolean("placement", false) == true
        val tierText = if (placement) "배치 경기" else a.optString("tier", "-").let { if (it == "-" || it == "null") "" else it }
        val mode = a.optString("mode", "")
        val view = if (online) a.optJSONObject("live_view") else null
        val ingameTime = if (a.isNull("ingame_time")) "" else a.optString("ingame_time", "")
        val clockPattern = Regex("^\\d{1,3}:[0-5]\\d$")
        val clockOk = clockPattern.matches(ingameTime)
        val isPenalty = ingameTime == "승부차기중"

        val record = a.optString("record", "0-0-0").split("-")
        val wins = record.getOrNull(0)?.toIntOrNull() ?: 0
        val draws = record.getOrNull(1)?.toIntOrNull() ?: 0
        val losses = record.getOrNull(2)?.toIntOrNull() ?: 0

        val recent = ArrayList<Char>()
        a.optJSONArray("recent_results")?.let { results ->
            for (i in 0 until results.length()) {
                val raw = results.opt(i)
                val text = if (raw is JSONObject) raw.optString("result") else raw?.toString() ?: ""
                when (text) {
                    "WIN" -> recent.add('W')
                    "DRAW" -> recent.add('D')
                    "LOSE" -> recent.add('L')
                }
            }
        }

        val rankRaw = a.optString("rank", "-")
        val rankNumber = number(rankRaw)
        val rank = if (!placement && view?.opt("show_rank") != false && rankNumber.isNotEmpty()) "${rankNumber}위" else ""

        // 현재 계정 값과 같은 경기의 종료 값이 일치하는 축만 쓴다. 누락·문자·소수는 0으로 바꾸지 않는다.
        fun change(axis: String): Int? {
            if (view == null || placement || (axis == "rank" && view.opt("show_rank") != true)) return null
            val current = a.optString(axis, "").trim()
            if (!Regex("""(?:\d+|\d{1,3}(?:,\d{3})+)""").matches(current)) return null
            val after = (view.opt("${axis}_after") as? Number)?.toString()?.toIntOrNull() ?: return null
            if (after <= 0 || current.replace(",", "").toIntOrNull() != after) return null
            return (view.opt("${axis}_delta") as? Number)?.toString()?.toIntOrNull()
        }

        var match: WidgetMatch? = null
        var title = ""
        var sub = ""
        var running = online && mode.isNotEmpty() && mode != "stopped" && mode != "정지"
        var lastMatch: WidgetLastMatch? = null

        fun intOf(key: String, fallback: Int): Int = if (!a.isNull(key) && a.opt(key) is Number) a.optInt(key) else fallback

        if (view != null) {
            // 직전 경기 줄 (상태 판의 줄 목록에서 찾는다)
            view.optJSONArray("rows")?.let { rows ->
                for (i in 0 until rows.length()) {
                    val row = rows.optJSONObject(i) ?: continue
                    if (row.optString("label").contains("직전") && row.optString("score").isNotEmpty()) {
                        lastMatch = WidgetLastMatch(row.optString("score"), row.optString("result"))
                    }
                }
            }
            if (view.optBoolean("in_match", false)) {
                var phase = (view.opt("phase") as? String).orEmpty()
                val oppName = (view.opt("opp_name") as? String)?.trim().orEmpty()
                val viewClock = (view.opt("clock") as? String).orEmpty()
                var clock = if (clockPattern.matches(viewClock)) viewClock else ""
                var minute = if (clock.isNotEmpty()) minuteOf(clock) else 0f
                if (isPenalty || phase == "승부차기") {
                    phase = "승부차기"; clock = ""; minute = 120f
                } else if (clockOk) {
                    clock = ingameTime; minute = minuteOf(ingameTime)
                }
                match = WidgetMatch(
                    phase, clock, minute,
                    (view.opt("my_name") as? String)?.trim().orEmpty().ifEmpty { name },
                    oppName,
                    intOf("ingame_my_score", view.optInt("my_score", 0)),
                    intOf("ingame_opp_score", view.optInt("opp_score", 0)),
                    floats(view.optJSONArray("my_goal_minutes")),
                    floats(view.optJSONArray("opp_goal_minutes")),
                    myCrest = WidgetPictures.secure(view.opt("my_icon") as? String),
                    oppCrest = WidgetPictures.secure(view.opt("opp_icon") as? String),
                )
                running = true
            } else {
                title = view.optString("title", "")
                sub = view.optString("sub", "")
                running = view.optString("dot") == "run"
            }
        } else if (online && (clockOk || isPenalty)) {
            // 옛 매크로: 시간·점수만 온다
            match = WidgetMatch(
                if (isPenalty) "승부차기" else "", if (isPenalty) "" else ingameTime,
                if (isPenalty) 120f else minuteOf(ingameTime), name, "",
                intOf("ingame_my_score", 0), intOf("ingame_opp_score", 0), emptyList(), emptyList(),
            )
            running = true
        } else if (online && ingameTime == "매칭대기중") {
            title = "매칭 대기 중"; running = true
        }

        if (!online) {
            title = "꺼져 있음"
            val ago = a.optString("time_ago", "")
            sub = if (ago.isNotEmpty() && ago != "알 수 없음") "마지막 활동 $ago" else ""
            running = false
        } else if (match == null && title.isEmpty()) {
            title = if (running) "실행 중" else "대기"
        }

        return WidgetAccount(
            name, tierKey(tierText), tierText, if (placement) "" else number(a.opt("score")), rank, online, running,
            match, title, sub, lastMatch, wins, draws, losses, recent.takeLast(20),
            tierLogo = tierLogoAddress(tierText, true),   // 매크로는 감독모드
            changes = WidgetChanges(change("score"), change("rank")),
        )
    }
}
