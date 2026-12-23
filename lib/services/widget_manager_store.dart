import 'dart:convert';
import 'dart:io' show Platform;
import 'package:shared_preferences/shared_preferences.dart';

/// 홈 화면 위젯에 보일 감독 (2026-12-24).
///
/// 매크로 계정이 아닐 때(로그인하지 않았거나 앱에서 가입한 계정) 위젯은 여기서 지정한 감독의
/// 넥슨 랭킹을 보여 준다. 최대 3명까지 지정할 수 있고, 맨 앞 감독이 위젯에 먼저 나온다.
/// 지정하지 않았으면 앱에서 가입한 계정의 아이디(= 감독명)가 나온다.
/// 위젯은 이 값을 기기 저장소에서 직접 읽는다 —
/// 안드로이드: FlutterSharedPreferences의 `flutter.widget_manager_v1`,
/// 아이폰: AppDelegate가 앱 그룹 저장소로 복사한 `widget_manager`.
/// 저장 모양: `[{"name": "...", "mode": "manager"}, ...]`
class WidgetManagerStore {
  static const _key = 'widget_manager_v1';

  /// 지정할 수 있는 감독 수 (사용자 결정 2026-12-24)
  static const int maxCount = 3;

  /// 지정한 감독 목록 [{name, mode}] — 지정한 순서. 없으면 빈 목록.
  static Future<List<Map<String, String>>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return _parse(prefs.getString(_key));
    } catch (e) {
      print('[WidgetManagerStore] 읽기 실패: $e');
      return [];
    }
  }

  static List<Map<String, String>> _parse(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    final decoded = json.decode(raw);
    // 한 명만 저장하던 모양({name, mode})도 읽는다
    final items = decoded is List ? decoded : [decoded];
    final out = <Map<String, String>>[];
    for (final item in items) {
      if (item is! Map) continue;
      final name = (item['name'] ?? '').toString().trim();
      final mode = (item['mode'] ?? 'manager').toString();
      if (name.isEmpty) continue;
      if (out.any((e) => e['name'] == name && e['mode'] == mode)) continue;
      out.add({'name': name, 'mode': mode});
      if (out.length >= maxCount) break;
    }
    return out;
  }

  static Future<void> _save(List<Map<String, String>> list) async {
    final prefs = await SharedPreferences.getInstance();
    if (list.isEmpty) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, json.encode(list));
    }
  }

  /// 감독을 목록 끝에 더한다. 돌려주는 값: 바뀐 목록 — 이미 [maxCount]명이면 더하지 않고 null.
  static Future<List<Map<String, String>>?> add(String name, String mode) async {
    final list = await load();
    if (list.any((e) => e['name'] == name && e['mode'] == mode)) return list;
    if (list.length >= maxCount) return null;
    list.add({'name': name, 'mode': mode});
    await _save(list);
    return list;
  }

  /// 감독을 목록에서 뺀다. 돌려주는 값: 바뀐 목록.
  static Future<List<Map<String, String>>> remove(String name, String mode) async {
    final list = await load();
    list.removeWhere((e) => e['name'] == name && e['mode'] == mode);
    await _save(list);
    return list;
  }

  /// 이 기기에서 홈 화면 위젯을 쓸 수 있는지 — 안드로이드는 전부, 아이폰은 iOS 17부터.
  static bool get widgetSupported {
    try {
      if (Platform.isAndroid) return true;
      if (!Platform.isIOS) return false;
      final m = RegExp(r'(\d+)').firstMatch(Platform.operatingSystemVersion);
      return m != null && (int.tryParse(m.group(1) ?? '') ?? 0) >= 17;
    } catch (e) {
      return false;
    }
  }
}
