import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// 스쿼드 탭 '유저 스쿼드 불러오기'에서 최근에 불러온 감독명 (2026-12-13).
/// 검색 탭의 최근 검색(RecentSearchStore)과는 따로 둔다 — 저장 방식은 같다.
class UserSquadRecentStore {
  static const _key = 'user_squad_recent_v1';
  static const _max = 10;

  static Future<List<Map<String, dynamic>>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return [];
      return (json.decode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (e) {
      print('[UserSquadRecentStore] 로드 실패: $e');
      return [];
    }
  }

  static Future<void> _save(List<Map<String, dynamic>> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, json.encode(list));
    } catch (e) {
      print('[UserSquadRecentStore] 저장 실패: $e');
    }
  }

  /// 불러오기 성공 시 호출 — 같은 이름+모드는 맨 앞으로 옮긴다
  static Future<List<Map<String, dynamic>>> add(String name, String mode) async {
    final list = await load();
    list.removeWhere((r) => r['name'] == name && r['mode'] == mode);
    list.insert(0, {'name': name, 'mode': mode});
    final trimmed = list.length > _max ? list.sublist(0, _max) : list;
    await _save(trimmed);
    return trimmed;
  }

  static Future<List<Map<String, dynamic>>> remove(String name, String mode) async {
    final list = await load();
    list.removeWhere((r) => r['name'] == name && r['mode'] == mode);
    await _save(list);
    return list;
  }
}
