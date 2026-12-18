import 'dart:async';
import '../providers/theme_provider.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/positions.dart';
import '../services/api_service.dart';
import '../services/trait_store.dart';
import '../services/player_meta_store.dart';
import '../services/user_squad_recent_store.dart';
import '../services/ovr_formula.dart';
import '../utils/fc_format.dart';
import 'badges.dart';
import 'face_image.dart';
import 'foot_badge.dart';
import 'pill_tabs.dart';
import 'pitch_field.dart';
import 'player_field_card.dart';
import '../screens/training_calc_screen.dart';

/// 스쿼드 탭 — 스쿼드메이커 (2026-08-19 웹 대시보드 완전 동일화, 사용자 확정).
/// 웹 static/user/squad.js 기능 이식:
///   포메이션 직접 선택 · 적응도 1~5 · 선수명 검색 배치 · 강화 1~13 변경 ·
///   시즌 카드 변경 · 슬롯 제거/초기화 · 유저 스쿼드 불러오기(커스텀 흐름) ·
///   카드별 급여/시세/신규특성 · 팀컬러 로고/발동 스킬 · 저장/불러오기 · 이미지 공유
/// 서버: /api/user/squad/* (무인증 공개)
class SquadTab extends StatefulWidget {
  const SquadTab({Key? key}) : super(key: key);

  @override
  State<SquadTab> createState() => _SquadTabState();
}

/// 슬롯 하나 — 역할/포지션 + 배치된 선수(전체 메타) + 강화 단계
class _Slot {
  String role;
  int spPos;
  Map<String, dynamic>? player; // /players 메타 (spid·name·season·pay·eachOvr·eachPrice·face_url...)
  int grade;
  _Slot(this.role, this.spPos, {this.player, this.grade = 1});
}

class _SquadTabState extends State<SquadTab> with AutomaticKeepAliveClientMixin {
  // ── 랭커 스쿼드 조건 ──
  String _mode = 'manager';
  int _top = 1000;
  String _teamcolor = '';
  String _formationCond = '';
  bool _metaLoading = false;
  bool _generating = false;
  String? _error;
  Map<String, dynamic>? _meta; // teamcolors/formations/snap_date

  // ── 스쿼드 본체 (웹 state 이식) ──
  String _formation = '4-3-3'; // 팀컬러 계산 payload용 포메이션 문자열
  String? _customLabel; // 커스텀 포메이션 라벨 (랭커/유저 스쿼드) — null이면 표준
  String _customNotice = ''; // 유저 스쿼드 출처 안내 (서버 source_notice) — 커스텀 라벨이 있는 동안만 표시
  int _adap = 5;
  List<_Slot> _slots = [];
  Map<String, dynamic>? _tcCalc; // 팀컬러 계산 응답
  int _calcSeq = 0;
  Timer? _calcTimer;

  Map<String, List<dynamic>> _picksByPos = {};
  int _base = 0; // 조건 내 스쿼드 수 (사용률 % 분모)
  String _snapDate = '';
  final Map<int, Map<String, dynamic>> _fields = {}; // spid → player-fields
  bool _userLoading = false; // 유저 스쿼드 불러오는 중
  final GlobalKey _pitchKey = GlobalKey(); // 필드 캡처용 RepaintBoundary
  final GlobalKey _shareBtnKey = GlobalKey(); // '이미지' 버튼 — 공유 창 기준 위치(iOS)

  static const _topOptions = [200, 1000, 3000, 5000, 10000];
  static const _payLimit = 315; // 급여 상한 (초과 시에만 강조 — 2026-10-29 패치로 310→315)
  static const _storageKey = 'squad_saved_v1';

  @override
  bool get wantKeepAlive => true;

  Color get _accent => Theme.of(context).colorScheme.primary;
  Color get _subColor => Colors.grey.shade500;
  Color get _rose => PanenkaTokens.of(context).loseInk; // 색상 프리셋 패배색

  @override
  void initState() {
    super.initState();
    _buildSlots(_formation, keepPlayers: false);
    _loadMeta();
  }

  @override
  void dispose() {
    _calcTimer?.cancel();
    super.dispose();
  }

  // ── 슬롯/포메이션 (웹 buildSlots 이식) ──
  void _buildSlots(String formation, {required bool keepPlayers}) {
    final roles = kFormations[formation] ?? kFormations['4-3-3']!;
    final prev = keepPlayers ? _slots.where((s) => s.player != null).toList() : <_Slot>[];
    final used = <int>{};
    _slots = roles.map((role) {
      final slot = _Slot(role, kRoleSppos[role] ?? 25);
      // 포메이션 변경 시 같은 역할 → 같은 자리 유지
      for (var i = 0; i < prev.length; i++) {
        if (!used.contains(i) && prev[i].role == role) {
          slot.player = prev[i].player;
          slot.grade = prev[i].grade;
          used.add(i);
          break;
        }
      }
      return slot;
    }).toList();
    // 남은 선수는 빈 슬롯에 순서대로 (역할이 사라진 경우)
    for (var i = 0; i < prev.length; i++) {
      if (used.contains(i)) continue;
      final empty = _slots.where((s) => s.player == null).toList();
      if (empty.isEmpty) break;
      empty.first.player = prev[i].player;
      empty.first.grade = prev[i].grade;
      used.add(i);
    }
  }

  List<_Slot> get _filled => _slots.where((s) => s.player != null).toList();

  // ── 메타/가격/OVR 헬퍼 (웹과 동일 규칙) ──
  static num _parseBp(String? s) {
    final digits = (s ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }

  /// 강화단계별 시세: eachPrice = "0|1강|…|13강"
  num _priceAt(Map<String, dynamic> player, int grade) {
    final ep = player['eachPrice']?.toString() ?? '';
    if (ep.isEmpty) return 0;
    final parts = ep.split('|');
    if (grade >= parts.length) return 0;
    return _parseBp(parts[grade]);
  }

  /// 슬롯 포지션 기준 0강 OVR (eachOvr 기준 — 데이터센터 표기 OVR과 혼용 금지)
  int _eachOvrAt(Map<String, dynamic> player, int spPos) {
    final eo = player['eachOvr']?.toString() ?? '';
    if (eo.isEmpty) return 0;
    final vals = eo.split(',');
    if (spPos >= vals.length) return 0;
    return int.tryParse(vals[spPos].trim()) ?? 0;
  }

  // ── 특성 팀컬러 배정 (A안, 1.0.5): _assign = { spid(str) → tc_id } ──
  // 발동 = 후보 수 ≥ 기준 인원(서버 feature.active). 선수마다 발동 팀컬러 하나를 골라 그 효과만 받는다. 기본값 = 넥슨 배정.
  final Map<String, int> _assign = {};

  List<Map<String, dynamic>> get _activeFeatures => ((_tcCalc?['feature'] as Map?)?['active'] as List? ?? [])
      .whereType<Map>()
      .map((m) => Map<String, dynamic>.from(m))
      .toList();
  List<Map<String, dynamic>> get _inactiveFeatures => ((_tcCalc?['feature'] as Map?)?['inactive'] as List? ?? [])
      .whereType<Map>()
      .map((m) => Map<String, dynamic>.from(m))
      .toList();

  Map<String, dynamic>? _featureById(int? tid) {
    if (tid == null) return null;
    for (final f in _activeFeatures) {
      if ((f['tc_id'] as num).toInt() == tid) return f;
    }
    return null;
  }

  void _resetAssignToNexon() {
    _assign.clear();
    for (final f in _activeFeatures) {
      for (final sp in (f['selected'] as List? ?? [])) {
        _assign['$sp'] = (f['tc_id'] as num).toInt();
      }
    }
  }

  /// 팀컬러 효과의 포지션 가중치 이득(pt): Σ 효과값 × 가중치, '전체 능력치'는 +1 OVR = 100pt
  int _effectGain(Map<String, dynamic> f, String role) {
    final g = OvrFormula.groups[role.toLowerCase()];
    final w = g == null ? null : OvrFormula.weights[g];
    var pt = 0;
    for (final e in (f['effects'] as List? ?? [])) {
      if (e is! Map) continue;
      final stat = '${e['stat']}';
      final v = (e['value'] as num? ?? 0).toInt();
      if (stat == '전체 능력치') {
        pt += v * 100;
      } else if (w != null) {
        final key = w.keys
            .cast<String?>()
            .firstWhere((k) => k!.replaceAll(' ', '') == stat.replaceAll(' ', ''), orElse: () => null);
        if (key != null) pt += v * w[key]!;
      }
    }
    return pt;
  }

  void _recommendByPosition() {
    setState(() {
      _assign.clear();
      for (final s in _filled) {
        final spid = '${s.player!['spid']}';
        int? best;
        var bestPt = 0;
        for (final f in _activeFeatures) {
          if (!(f['candidates'] as List? ?? []).map((c) => '$c').contains(spid)) continue;
          final pt = _effectGain(f, s.role);
          if (pt > bestPt) {
            bestPt = pt;
            best = (f['tc_id'] as num).toInt();
          }
        }
        if (best != null) _assign[spid] = best;
      }
    });
  }

  void _assignAllTo(int tid) {
    final f = _featureById(tid);
    if (f == null) return;
    setState(() {
      for (final sp in (f['candidates'] as List? ?? [])) {
        _assign['$sp'] = tid;
      }
    });
  }

  // ── 팀컬러 (1.0.4, 2-A): 카드 시트 목록 · 검색/랭커픽 일치 표시·필터 ──
  /// 현재 스쿼드에서 발동 중인 팀컬러 id (SquadSetTeamColorInfo 응답 키 = tc_id)
  Set<String> _activeTcIds() {
    final out = <String>{};
    final tc = _tcCalc?['total_team_color'];
    if (tc is Map) {
      for (final sec in ['affiliation', 'enhance']) {
        final m = tc[sec];
        if (m is Map) out.addAll(m.keys.map((k) => '$k'));
      }
    }
    // 특성 팀컬러는 현재 배정 기준 (누군가 선택한 것만 발동 중으로 표시)
    out.addAll(_assign.values.map((v) => '$v'));
    return out;
  }

  /// 비교 기준: 발동 중인 팀컬러 → 없으면 배치된 카드들의 팀컬러 합집합
  Set<String> _squadTcIds() {
    final active = _activeTcIds();
    if (active.isNotEmpty) return active;
    final out = <String>{};
    for (final s in _filled) {
      final list = PlayerMetaStore.cached(s.player!['spid'] as num?)?['teamcolors'];
      if (list is List) {
        for (final t in list) {
          if (t is Map) out.add('${t['tc_id']}');
        }
      }
    }
    return out;
  }

  List<Map<String, dynamic>> _cardTcList(num? spid) {
    final list = PlayerMetaStore.cached(spid)?['teamcolors'];
    return list is List ? list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];
  }

  /// 카드의 팀컬러 중 내 스쿼드와 일치하는 것 (미조회면 null)
  List<Map<String, dynamic>>? _tcMatches(num? spid) {
    if (PlayerMetaStore.cached(spid) == null) return null;
    final mine = _squadTcIds();
    return _cardTcList(spid).where((t) => mine.contains('${t['tc_id']}')).toList();
  }

  bool _tcFilterOn = false;

  /// 목록 행 아래 일치 표시 ("● 대한민국 · 스퍼스 영혼의 콤비" / "○ 일치 없음")
  Widget _tcMatchLine(num? spid) {
    final m = _tcMatches(spid);
    if (m == null) return const SizedBox.shrink();
    final good = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    if (m.isEmpty) return Text('○ 일치 없음', style: TextStyle(fontSize: 10.5, color: _subColor));
    final names = m.take(3).map((t) => '${t['name']}').join(' · ');
    return Text('● $names${m.length > 3 ? ' 외 ${m.length - 3}' : ''}',
        style: TextStyle(fontSize: 10.5, color: good, fontWeight: FontWeight.w700),
        maxLines: 1,
        overflow: TextOverflow.ellipsis);
  }

  /// 선수 목록 행의 신규특성 아이콘 — 시즌 배지 바로 오른쪽 (검색·시즌 카드·랭커픽 공통, 2026-09-20 사용자 지정 위치).
  /// 신규특성은 시즌 카드(spid)마다 다르므로 카드 단위로 표시. 미조회·없음이면 아무것도 그리지 않는다.
  /// 특성 이름은 아이콘을 길게 누르면 표시. 아이콘 12→14px (2026-09-21 사용자 선택, 안쪽 여백·남색 바탕 유지).
  Widget _newTraitIcons(num? spid) {
    final traits = PlayerMetaStore.cachedNewTraits(spid);
    if (traits == null || traits.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in traits)
            Padding(
              padding: const EdgeInsets.only(right: 3),
              child: Tooltip(
                message: '신규특성: ${t['name'] ?? ''}',
                // 넥슨 특성 아이콘은 밝은색이라 필드 카드와 같은 남색 바탕 위에 올린다
                child: Container(
                  padding: const EdgeInsets.all(1.5),
                  decoration:
                      BoxDecoration(color: const Color(0xE61F3A5C), borderRadius: BorderRadius.circular(4)),
                  child: Image.network('${t['icon'] ?? ''}',
                      width: 14, height: 14, errorBuilder: (c, e, s) => const SizedBox(width: 14, height: 14)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 선수 목록 행의 양발 + 참여도 — 신규특성 아이콘 바로 오른쪽 (2026-09-28: 'L5 R4' 글자 → 발 모양, 오른쪽 참여도). 미조회면 표시 없음.
  Widget _footBadge(num? spid) =>
      FootBadge(foot: PlayerMetaStore.cachedFoot(spid), workrate: PlayerMetaStore.cachedWorkRate(spid));

  /// 편집 시트 머리 오른쪽 공백의 프로필 — A안(사용자 확정 2026-09-28): 제목 없는 3줄
  /// [국기 국적] / [엠블럼 소속팀] / [키 · 몸무게 · 체형]. 키·몸무게는 넥슨 검색 원본, 국적·소속팀·체형은 넥슨 선수 미리보기.
  /// 값은 player-bulk 캐시 우선, 없으면 슬롯 선수 dict에 실려 온 필드. 없는 줄은 생략, 전부 없으면 표시 없음.
  Widget _bodyStats(Map<String, dynamic> p) {
    final spid = p['spid'] as num?;
    final h = PlayerMetaStore.cachedHeight(spid) ?? num.tryParse('${p['height'] ?? ''}')?.toInt();
    final w = PlayerMetaStore.cachedWeight(spid) ?? num.tryParse('${p['weight'] ?? ''}')?.toInt();
    final nation = PlayerMetaStore.cachedNation(spid) ?? (p['nation'] is Map ? Map<String, dynamic>.from(p['nation']) : null);
    final team = PlayerMetaStore.cachedTeam(spid) ?? (p['team'] is Map ? Map<String, dynamic>.from(p['team']) : null);
    final body = PlayerMetaStore.cachedBodyType(spid) ?? p['body_type']?.toString();
    final subStyle = TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: _subColor);
    const valStyle = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800);

    // 아이콘 + 이름 한 줄 (국기 18×12 / 엠블럼 16×16). 이미지 실패 시 이름만.
    Widget iconLine(String? url, String name, double iw, double ih) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (url != null && url.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Image.network(url, width: iw, height: ih, fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => const SizedBox.shrink()),
              ),
              const SizedBox(width: 5),
            ],
            Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: valStyle)),
          ],
        );

    final lines = <Widget>[];
    final nationName = nation?['name']?.toString() ?? '';
    if (nationName.isNotEmpty) lines.add(iconLine(nation?['flag']?.toString(), nationName, 18, 12));
    final teamName = team?['name']?.toString() ?? '';
    if (teamName.isNotEmpty) lines.add(iconLine(team?['crest']?.toString(), teamName, 16, 16));
    final parts = <InlineSpan>[];
    void addPart(List<InlineSpan> spans) {
      if (parts.isNotEmpty) parts.add(TextSpan(text: ' · ', style: subStyle.copyWith(fontSize: 12)));
      parts.addAll(spans);
    }
    if (h != null) addPart([TextSpan(text: '$h', style: valStyle), TextSpan(text: 'cm', style: subStyle)]);
    if (w != null) addPart([TextSpan(text: '$w', style: valStyle), TextSpan(text: 'kg', style: subStyle)]);
    if (body != null && body.isNotEmpty) addPart([TextSpan(text: body, style: valStyle)]);
    if (parts.isNotEmpty) {
      lines.add(Text.rich(TextSpan(children: parts), maxLines: 1, overflow: TextOverflow.ellipsis));
    }
    if (lines.isEmpty) return const SizedBox.shrink();

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.42),
      child: Container(
        margin: const EdgeInsets.only(left: 8),
        padding: const EdgeInsets.only(left: 10),
        decoration: BoxDecoration(border: Border(left: BorderSide(color: _subColor.withOpacity(.35)))),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < lines.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              lines[i],
            ],
          ],
        ),
      ),
    );
  }

  /// 필터 토글 행 (검색·랭커픽 시트 공통)
  Widget _tcFilterRow(StateSetter setSheet) {
    return Row(
      children: [
        Switch(
          value: _tcFilterOn,
          onChanged: (v) => setSheet(() => setState(() => _tcFilterOn = v)),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text('내 스쿼드 팀컬러와 맞는 카드만', style: TextStyle(fontSize: 12, color: _tcFilterOn ? null : _subColor)),
        ),
      ],
    );
  }

  /// 카드 시트용 팀컬러 칩 목록 (국가 파랑 · 클럽 주황 · 특성 = 색상 프리셋 강조색 · 발동 중 초록)
  /// 범례는 색 이름 글자가 아니라 실제 칩 색 견본 점으로 그린다 — 프리셋에 따라 특성 색이 바뀌므로 (2026-09-11)
  Widget _tcChips(num? spid) {
    final list = _cardTcList(spid);
    if (list.isEmpty) return const SizedBox.shrink();
    final active = _activeTcIds();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final good = isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    // 팀컬러 종류 색은 전부 고정색 — 색상 프리셋과 무관 (2026-09-11).
    // 특성 색을 프리셋 강조색에 연동하면 딥그린·코랄 프리셋(주황)에서 클럽과, 스카이(하늘)에서 국가와,
    // 직접 만들기 초록 계열에서 '발동 중'과 겹쳐 구분이 불가능해지던 문제(사용자 지적).
    Color kindColor(String kind) {
      switch (kind) {
        case 'nation':
          return const Color(0xFF60A5FA); // 파랑
        case 'club':
          return const Color(0xFFF59E0B); // 주황
        default:
          return isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED); // 보라 (라이트는 진하게)
      }
    }

    final on = list.where((t) => active.contains('${t['tc_id']}')).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('팀컬러 ${list.length}개${on > 0 ? ' · 현재 스쿼드 발동 $on' : ''}',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _subColor)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final t in list)
              Builder(builder: (_) {
                final isOn = active.contains('${t['tc_id']}');
                final c = isOn ? good : kindColor('${t['kind']}');
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.withOpacity(isOn ? 1 : .6)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('${t['name']}',
                      style: TextStyle(fontSize: 10.5, color: c, fontWeight: isOn ? FontWeight.w700 : FontWeight.w500)),
                );
              }),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 10,
          runSpacing: 2,
          children: [
            _tcLegend(kindColor('nation'), '국가'),
            _tcLegend(kindColor('club'), '클럽'),
            _tcLegend(kindColor('trait'), '특성'),
            _tcLegend(good, '지금 발동 중'),
          ],
        ),
      ],
    );
  }

  /// 팀컬러 범례 1칸: 실제 칩 색 견본 점 + 이름 (색 이름 글자를 쓰지 않아 프리셋이 바뀌어도 어긋나지 않음)
  Widget _tcLegend(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 10, color: _subColor)),
      ],
    );
  }

  /// 최종 OVR = eachOvr[포지션] + 강화 + 적응도 + 팀컬러 '전체 능력치' 보너스
  /// (넥슨 스쿼드메이커 공식 실측과 동일 — B안: 기기 계산, 서버 ovr_by_spid는 폴백)
  int? _slotOvr(_Slot slot) {
    final p = slot.player;
    if (p == null) return null;
    final v = _ovrAt(p, slot.grade, slot.spPos);
    if (v != null) return v;
    final calcOvr = (_tcCalc?['ovr_by_spid'] as Map?)?['${p['spid']}'];
    return calcOvr is num ? calcOvr.toInt() : null;
  }

  /// 선수를 특정 포지션(spPos)에 놓았을 때의 OVR — 스왑 드래그 미리보기·슬롯 OVR 공용 (2026-09-07 분리).
  /// eachOvr 미확보면 null.
  int? _ovrAt(Map<String, dynamic> p, int grade, int spPos) {
    final spid = (p['spid'] as num).toInt();
    final base = _eachOvrAt(p, spPos);
    if (base == 0) return null;
    // 소속/강화 보너스 + 배정된 특성 팀컬러의 '전체 능력치' (서버 tc_base_bonus_by_spid가 없으면 구 tc_bonus_by_spid)
    final baseMap = _tcCalc?['tc_base_bonus_by_spid'] as Map?;
    num tcBonus;
    if (baseMap != null) {
      tcBonus = (baseMap['$spid'] as num?) ?? 0;
      final f = _featureById(_assign['$spid']);
      tcBonus += (f?['ovr_bonus'] as num?) ?? 0;
    } else {
      tcBonus = ((_tcCalc?['tc_bonus_by_spid'] as Map?)?['$spid'] as num?) ?? 0;
    }
    return base + (kGradeBonus[grade] ?? 0) + (kAdapBonus[_adap] ?? 0) + tcBonus.toInt();
  }

  /// 슬롯 선수의 팀컬러 '전체 능력치' 합 (소속/강화 + 배정된 특성) — 집훈 계산기 진입용
  /// 집훈 계산기 3칸 자동 채움: 넥슨 발동 결과(소속/강화 playerlist)와 특성 배정으로 {section: [tc_id, level]}
  Map<String, List<int>> _slotTcPreset(_Slot slot) {
    final out = <String, List<int>>{};
    final p = slot.player;
    if (p == null) return out;
    final spid = (p['spid'] as num?)?.toInt() ?? 0;
    final tc = _tcCalc?['total_team_color'];
    if (tc is Map) {
      for (final sec in const ['affiliation', 'enhance']) {
        final m = tc[sec];
        if (m is! Map) continue;
        for (final e in m.entries) {
          final v = e.value;
          if (v is! Map) continue;
          var pl = v['playerlist'];
          if (pl is String) {
            try {
              pl = json.decode(pl);
            } catch (_) {
              pl = null;
            }
          }
          final ids = (pl as List? ?? const []).map((x) => int.tryParse('$x') ?? 0);
          if (!ids.contains(spid)) continue;
          final tid = int.tryParse('${e.key}') ?? 0;
          final lv = (v['lv'] as num?)?.toInt() ?? int.tryParse('${v['lv'] ?? ''}') ?? 1;
          if (tid > 0) out[sec] = [tid, lv];
          break;
        }
      }
    }
    final feat = int.tryParse('${_assign['$spid'] ?? ''}') ?? 0;
    if (feat > 0) out['feature'] = [feat, 1];
    return out;
  }

  int _slotTcBonus(_Slot slot) {
    final p = slot.player;
    if (p == null) return 0;
    final spid = '${p['spid']}';
    final baseMap = _tcCalc?['tc_base_bonus_by_spid'] as Map?;
    if (baseMap == null) return ((_tcCalc?['tc_bonus_by_spid'] as Map?)?[spid] as num?)?.toInt() ?? 0;
    final f = _featureById(_assign[spid]);
    return ((baseMap[spid] as num?) ?? 0).toInt() + ((f?['ovr_bonus'] as num?) ?? 0).toInt();
  }

  /// 같은 선수의 시즌 카드들은 pid(선수 고유번호)가 동일 — spid 뒤 6자리
  static int _playerPid(Map<String, dynamic> p) {
    if (p['pid'] != null) return (p['pid'] as num).toInt();
    return (p['spid'] as num).toInt() % 1000000;
  }

  /// 성만 남기기 (필드 위 공간 절약 — "킬리안 음바페" → "음바페")
  static String _shortName(String? name) {
    final parts = (name ?? '').trim().split(' ');
    return parts.isEmpty ? '' : parts.last;
  }

  // ── 서버 조회 ──
  Future<void> _loadMeta() async {
    setState(() {
      _metaLoading = true;
      _error = null;
    });
    try {
      final response = await http
          .get(
            Uri.parse('${ApiService.baseUrl}/api/user/squad/ranker-meta'
                '?mode=$_mode&top=$_top'),
          )
          .timeout(const Duration(seconds: 20));
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          _meta = data;
          // 조건 목록이 바뀌면 기존 선택이 목록에 없을 수 있음 → 초기화
          final tcs = (data['teamcolors'] as List? ?? []).map((t) => t['name'] as String).toSet();
          if (_teamcolor.isNotEmpty && !tcs.contains(_teamcolor)) {
            _teamcolor = '';
          }
          final fms = (data['formations'] as List? ?? []).map((f) => f['name'] as String).toSet();
          if (_formationCond.isNotEmpty && !fms.contains(_formationCond)) {
            _formationCond = '';
          }
        });
      } else {
        setState(() => _error = data['message'] ?? '조건 목록을 불러오지 못했습니다.');
      }
    } catch (e) {
      setState(() => _error = '네트워크 오류가 발생했습니다.');
    } finally {
      if (mounted) setState(() => _metaLoading = false);
    }
  }

  /// 선수명 검색 (/players — 전체 메타)
  Future<List<Map<String, dynamic>>?> _searchPlayers(String name) async {
    try {
      final r = await http
          .get(
            Uri.parse('${ApiService.baseUrl}/api/user/squad/players'
                '?name=${Uri.encodeComponent(name)}'),
          )
          .timeout(const Duration(seconds: 25));
      final d = json.decode(r.body);
      if (d['success'] == true) {
        return (d['players'] as List? ?? []).map((p) => Map<String, dynamic>.from(p)).toList();
      }
    } catch (e) {
      print('[SquadTab] 선수 검색($name) 실패: $e');
    }
    return null;
  }

  /// 선수 필드(급여·eachOvr·시세·특성) 확보 후 같은 spid 슬롯에 병합
  /// — B안: PlayerMetaStore(기기 영구 캐시 → 서버 player-bulk 1회)
  Future<void> _ensureFields(int spid) => _ensureFieldsAll([spid]);

  /// 여러 카드를 한 번에 확보 (스쿼드 11명 → 서버 호출 1회)
  Future<void> _ensureFieldsAll(Iterable<int> spids) async {
    final ids = spids.toSet().toList();
    if (ids.isEmpty) return;
    await PlayerMetaStore.ensureAll(ids, freshPrice: true);
    var changed = false;
    for (final s in _slots) {
      final p = s.player;
      if (p == null) continue;
      final spid = (p['spid'] as num).toInt();
      if (!ids.contains(spid)) continue;
      final f = PlayerMetaStore.cached(spid);
      if (f == null) continue;
      _fields[spid] = f;
      if (_mergeMeta(p, f)) changed = true;
    }
    if (changed && mounted) setState(() {});
  }

  /// 서버 메타(each_ovr 형식)를 슬롯 선수 dict(eachOvr 형식)에 병합. 변경 시 true.
  static bool _mergeMeta(Map<String, dynamic> p, Map<String, dynamic> f) {
    var changed = false;
    void put(String key, dynamic v) {
      if (v == null) return;
      if (p[key] == null || (p[key]?.toString() ?? '').isEmpty) {
        p[key] = v;
        changed = true;
      }
    }

    put('pay', f['pay']);
    put('eachOvr', f['each_ovr']);
    put('face_url', f['face_url']);
    put('season', f['season_img']);
    put('position', f['position']);
    final price = PlayerMetaStore.cachedPrice(p['spid'] as num?) ?? f['each_price'];
    if (price != null && (price.toString()).isNotEmpty) {
      if (p['eachPrice']?.toString() != price.toString()) {
        p['eachPrice'] = price;
        changed = true;
      }
    }
    if (f['teamcolors'] is List) {
      p['teamcolors'] = f['teamcolors'];
    }
    return changed;
  }

  // ── 팀컬러 계산 (디바운스 + 순번 가드 — 웹 requestCalc 이식) ──
  void _scheduleCalc() {
    _calcTimer?.cancel();
    _calcTimer = Timer(const Duration(milliseconds: 700), _requestCalc);
  }

  Future<void> _requestCalc() async {
    final filled = _filled;
    setState(() => _tcCalc = null);
    if (filled.isEmpty) return;
    final seq = ++_calcSeq;
    try {
      final r = await http
          .post(
            Uri.parse('${ApiService.baseUrl}/api/user/squad/teamcolor'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'formation': _formation.isNotEmpty ? _formation : '4-1-2-3',
              'adap': _adap,
              'players': filled
                  .map((s) => {
                        'spid': (s.player!['spid'] as num).toInt(),
                        'grade': s.grade,
                        'role': s.role,
                        'sp_position': s.spPos,
                        // 서버 메타 캐시 미스 시 재검색용 (워커 분산 대응)
                        'player_name': s.player!['name'] ?? '',
                      })
                  .toList(),
            }),
          )
          .timeout(const Duration(seconds: 40));
      final d = json.decode(r.body);
      if (!mounted || seq != _calcSeq) return; // 이후 요청이 있으면 무시
      if (d['success'] == true) {
        setState(() {
          // 사용자가 바꿔둔 배정은 (그 팀컬러가 여전히 발동 중이고 그 선수가 후보면) 유지, 나머지만 넥슨 기본
          final prev = Map<String, int>.from(_assign);
          _tcCalc = Map<String, dynamic>.from(d);
          _resetAssignToNexon();
          prev.forEach((sp, tid) {
            final f = _featureById(tid);
            if (f != null && (f['candidates'] as List? ?? []).map((c) => '$c').contains(sp)) _assign[sp] = tid;
          });
        });
      }
    } catch (e) {
      print('[SquadTab] 팀컬러 계산 실패: $e');
    }
  }

  // ── 배치 ──
  bool _placePlayer(int idx, Map<String, dynamic> player, int grade) {
    final dup = _slots
        .asMap()
        .entries
        .any((e) => e.key != idx && e.value.player != null && '${e.value.player!['spid']}' == '${player['spid']}');
    if (dup) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('이미 배치된 선수입니다.')));
      return false;
    }
    setState(() {
      _slots[idx].player = Map<String, dynamic>.from(player);
      _slots[idx].grade = grade;
    });
    _ensureFields((player['spid'] as num).toInt());
    TraitStore.ensure(player['spid'] as num?);
    _scheduleCalc();
    return true;
  }

  /// 랭커픽 카드 배치 (부분 메타 → player-fields로 보강, 검증된 기존 방식 재사용)
  bool _placePick(int idx, Map<String, dynamic> pick) {
    final player = <String, dynamic>{
      'spid': pick['spid'],
      'name': pick['name'],
      'season': pick['season'],
      'face_url': pick['face_url'],
    };
    _mergeMeta(player, pick); // 동봉 메타(pay·each_ovr·특성)가 있으면 즉시 반영
    return _placePlayer(idx, player, (pick['grade'] as num? ?? 1).toInt());
  }

  // ── 랭커 스쿼드 생성 (기존 검증 로직 유지) ──
  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final response = await http
          .get(
            Uri.parse('${ApiService.baseUrl}/api/user/squad/ranker-squad'
                '?mode=$_mode&top=$_top'
                '&teamcolor=${Uri.encodeComponent(_teamcolor)}'
                '&formation=${Uri.encodeComponent(_formationCond)}'),
          )
          .timeout(const Duration(seconds: 30));
      final data = json.decode(response.body);
      if (response.statusCode != 200 || data['success'] != true) {
        setState(() => _error = data['message'] ?? '랭커 스쿼드 조회에 실패했습니다.');
        return;
      }
      final picksByPos = <String, List<dynamic>>{};
      (data['picks_by_position'] as Map<String, dynamic>? ?? {}).forEach((k, v) => picksByPos[k] = v as List<dynamic>);
      // B안: 동봉된 메타(마스터DB 보유분)를 기기 캐시에 반영
      await PlayerMetaStore.absorb(
          picksByPos.values.expand((l) => l).whereType<Map>().map((m) => Map<String, dynamic>.from(m)));

      // 실사용 포지션 상위 11자리 재구성 (웹 buildSlotsFromRankerPicks와 동일)
      final entries = picksByPos.entries.map((e) {
        int users = 0;
        for (final p in e.value) {
          users += (p['users'] as num? ?? 0).toInt();
        }
        return MapEntry(int.parse(e.key), users);
      }).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final positions = entries.take(11).map((e) => e.key).toList()..sort();
      if (positions.length < 11) {
        setState(() => _error = '조건에 맞는 데이터가 부족합니다. 조건을 넓혀보세요. (팀컬러/포메이션 전체 등)');
        return;
      }

      // 슬롯별 1순위 카드 배정 — spid 중복 방지 (웹 fillEmptyFromRanker와 동일)
      final used = <String>{};
      final slots = <_Slot>[];
      for (final pos in positions) {
        final slot = _Slot(kSpposRole[pos] ?? 'st', pos);
        for (final p in (picksByPos['$pos'] ?? [])) {
          final spid = '${p['spid']}';
          if (used.contains(spid)) continue;
          slot.player = {
            'spid': p['spid'],
            'name': p['name'],
            'season': p['season'],
            'face_url': p['face_url'],
          };
          _mergeMeta(slot.player!, Map<String, dynamic>.from(p));
          slot.grade = (p['grade'] as num? ?? 1).toInt();
          used.add(spid);
          break;
        }
        slots.add(slot);
      }

      setState(() {
        _slots = slots;
        _picksByPos = picksByPos;
        _base = (data['base'] as num? ?? 0).toInt();
        _snapDate = data['snap_date'] ?? '';
        _customLabel = '랭커 포메이션'
            '${_formationCond.isNotEmpty ? ' (${fmtFormation(_formationCond)})' : ''}';
        _customNotice = '';
        if (_formationCond.isNotEmpty) _formation = _formationCond;
        _tcCalc = null;
      });
      _enrichSlots();
    } catch (e) {
      setState(() => _error = '네트워크 오류가 발생했습니다.');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// 배치된 슬롯들의 급여·eachOvr·시세·특성 확보 (묶음 1회) 후 팀컬러 계산
  Future<void> _enrichSlots() async {
    setState(() => _pricesLoading = true);
    try {
      await _ensureFieldsAll(_filled.map((s) => (s.player!['spid'] as num).toInt()));
    } finally {
      if (mounted) setState(() => _pricesLoading = false);
    }
    _scheduleCalc();
  }

  // ── 시세 미확보·만료 표시와 재시도 (2026-09-07, 4안) ──
  bool _pricesLoading = false;

  /// 시세 없는 슬롯 spid 목록
  List<int> get _priceMissingSpids => [
        for (final s in _filled)
          if (_priceAt(s.player!, s.grade) == 0) (s.player!['spid'] as num).toInt()
      ];

  /// 배치 선수 시세 중 가장 오래된 기준 시각 (30분 넘은 것이 있으면 그 시각, 없으면 null)
  DateTime? get _oldestStalePriceAt {
    DateTime? oldest;
    for (final s in _filled) {
      final spid = s.player!['spid'] as num?;
      if (!PlayerMetaStore.priceStale(spid)) continue;
      final at = PlayerMetaStore.priceAt(spid);
      if (at == null) continue;
      if (oldest == null || at.isBefore(oldest)) oldest = at;
    }
    return oldest;
  }

  /// 시세 미확보 선수만 다시 요청 (spid 묶음이 달라 서버 5분 캐시를 비켜간다)
  Future<void> _retryPrices() async {
    final ids = _priceMissingSpids;
    if (ids.isEmpty || _pricesLoading) return;
    setState(() => _pricesLoading = true);
    try {
      await _ensureFieldsAll(ids);
    } finally {
      if (mounted) setState(() => _pricesLoading = false);
    }
    final still = _priceMissingSpids.length;
    if (mounted && still > 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text('$still명은 넥슨에서 시세를 받지 못했습니다. 잠시 후 다시 시도해주세요.'),
            duration: const Duration(seconds: 2)));
    }
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  // ── 유저 스쿼드 불러오기 → 커스텀 (웹 loadUserSquad 이식) ──
  Future<void> _loadUserSquad(String name, String mode) async {
    if (name.isEmpty || _userLoading) return;
    setState(() => _userLoading = true);
    try {
      final r = await http
          .get(
            Uri.parse('${ApiService.baseUrl}/api/user/squad/user-squad'
                '?name=${Uri.encodeComponent(name)}&mode=$mode'),
          )
          .timeout(const Duration(seconds: 40));
      final d = json.decode(r.body);
      if (d['success'] != true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(d['message'] ?? '스쿼드 조회에 실패했습니다.')));
        }
        return;
      }
      final rows = (d['players'] as List? ?? []).map((p) => Map<String, dynamic>.from(p)).toList();
      // 불러오기에 성공한 감독명만 최근 검색에 남긴다 (2026-12-13)
      await UserSquadRecentStore.add(name, mode);
      // 불러온 포지션 그대로 커스텀 슬롯 구성
      setState(() {
        _slots = rows.map((p) {
          final sp = (p['sp_position'] as num? ?? 25).toInt();
          return _Slot(kSpposRole[sp] ?? 'st', sp, grade: (p['grade'] as num? ?? 1).toInt());
        }).toList();
        _formation = d['formation5']?.toString() ?? '4-1-2-3';
        _customLabel = '$name의 스쿼드 (${fmtFormation(_formation)})';
        _customNotice = d['source_notice']?.toString() ?? '';
        _tcCalc = null;
      });
      // B안: 서버가 동봉한 메타(pay·each_ovr·특성)를 바로 사용 — 11회 검색 제거
      await PlayerMetaStore.absorb(rows);
      var missed = 0;
      for (var i = 0; i < rows.length && i < _slots.length; i++) {
        final pd = rows[i];
        if ((pd['each_ovr']?.toString() ?? '').isNotEmpty) {
          final player = <String, dynamic>{
            'spid': pd['spid'],
            'name': pd['name'],
          };
          _mergeMeta(player, pd);
          _slots[i].player = player;
          continue;
        }
        // 동봉 실패 카드만 기존 검색 폴백 (검증된 방식)
        final players = await _searchPlayers(pd['name']?.toString() ?? '');
        final found = (players ?? []).where((c) => '${c['spid']}' == '${pd['spid']}').toList();
        if (found.isNotEmpty) {
          _slots[i].player = found.first;
          TraitStore.ensure(found.first['spid'] as num?);
        } else {
          missed++;
        }
      }
      if (mounted) setState(() {});
      // 시세(30분)·누락 특성 보강
      _enrichSlots();
      if (missed > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$missed명은 선수 정보를 찾지 못해 비워뒀습니다.')));
      }
      _scheduleCalc();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('네트워크 오류가 발생했습니다.')));
      }
    } finally {
      if (mounted) setState(() => _userLoading = false);
    }
  }

  Future<void> _openUserSquadSheet() async {
    final nameCtrl = TextEditingController();
    var mode = 'manager';
    // 최근에 불러온 감독명 (2026-12-13) — 누르면 그 감독명·모드로 바로 불러온다
    var recent = await UserSquadRecentStore.load();
    if (!mounted) return;
    final mute = PanenkaTokens.of(context).mute;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => Padding(
          padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.of(context).viewInsets.bottom + 16),
          // 작은 화면에서 키보드가 올라와도 넘치지 않게 스크롤
          child: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('유저 스쿼드 불러오기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('감독명의 가장 최근 경기 선발 11명을 불러와 자유롭게 수정할 수 있습니다.', style: TextStyle(fontSize: 12, color: _subColor)),
              const SizedBox(height: 12),
              PillTabs(
                labels: const ['감독모드', '1vs1'],
                selectedIndex: mode == 'manager' ? 0 : 1,
                onSelected: (i) => setSheet(() => mode = i == 0 ? 'manager' : '1vs1'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(labelText: '감독명', border: OutlineInputBorder(), isDense: true),
                onSubmitted: (_) {
                  Navigator.pop(context);
                  _loadUserSquad(nameCtrl.text.trim(), mode);
                },
              ),
              // 최근 검색 — 입력칸 바로 아래 한 줄 (키보드가 올라와도 가려지지 않는 자리, 가로로 넘겨 본다)
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('최근 검색', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _subColor)),
                const SizedBox(height: 4),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recent.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, i) {
                      final r = recent[i];
                      final rName = r['name'].toString();
                      final rMode = r['mode']?.toString() ?? 'manager';
                      return InputChip(
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(Icons.history, size: 15, color: mute),
                        label: Text('$rName · ${rMode == '1vs1' ? '1vs1' : '감독모드'}',
                            style: const TextStyle(fontSize: 12)),
                        deleteIcon: Icon(Icons.close, size: 16, color: mute),
                        onPressed: () {
                          Navigator.pop(context);
                          _loadUserSquad(rName, rMode);
                        },
                        onDeleted: () async {
                          final list = await UserSquadRecentStore.remove(rName, rMode);
                          setSheet(() => recent = list);
                        },
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _loadUserSquad(nameCtrl.text.trim(), mode);
                  },
                  icon: const Icon(Icons.download, size: 18),
                  label: const Text('불러오기'),
                ),
              ),
            ],
          )),
        ),
      ),
    );
  }

  // ── 슬롯 상호작용: 빈 슬롯 → 검색 시트 / 배치 슬롯 → 편집 시트 ──
  void _onSlotTap(int idx) {
    if (_slots[idx].player == null) {
      _openSearchSheet(idx);
    } else {
      _openEditSheet(idx);
    }
  }

  // ── 선수 자리 바꾸기 — 길게 눌러 끌기 (넥슨 스쿼드메이커 규칙 이식, 2026-09-07) ──
  // 규칙(넥슨 번들 실측): GK 카드는 잠금(끌 수 없고 그 자리에 놓을 수도 없음), 선수가 있는 자리에 놓으면 두 선수 교체,
  // 빈 자리에 놓으면 이동. 포지션은 자리 것을 따르고 OVR은 그 포지션 기준으로 재계산.
  int? _dragFrom; // 끌고 있는 슬롯 (놓을 수 있는 자리 강조용)

  bool _isGkSlot(int idx) => _slots[idx].role == 'gk';

  void _swapSlots(int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= _slots.length || to >= _slots.length) return;
    if (_isGkSlot(from) || _isGkSlot(to)) return;
    final a = _slots[from];
    final b = _slots[to];
    if (a.player == null) return;
    setState(() {
      final movedPlayer = a.player;
      final movedGrade = a.grade;
      a.player = b.player;
      a.grade = b.player == null ? 1 : b.grade;
      b.player = movedPlayer;
      b.grade = movedGrade;
      _tcCalc = null;
      _dragFrom = null;
    });
    HapticFeedback.mediumImpact();
    _scheduleCalc();
    final moved = _shortName(b.player!['name']?.toString());
    final other = a.player == null ? null : _shortName(a.player!['name']?.toString());
    final msg = other != null
        ? '$moved와 $other 위치 교체'
        : '$moved 위치 이동 (${a.role.toUpperCase()} → ${b.role.toUpperCase()})';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1400)));
  }

  /// 필드 슬롯 = 드롭 대상 + (선수가 있고 GK가 아니면) 길게 눌러 끌기 원본
  Widget _draggableSlot(int idx, double cardW) {
    final slot = _slots[idx];
    final locked = _isGkSlot(idx);
    final card = _slotCard(idx, cardW);
    final target = DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != idx && !locked && !_isGkSlot(d.data),
      onAcceptWithDetails: (d) => _swapSlots(d.data, idx),
      builder: (ctx, candidates, rejected) {
        final from = candidates.isNotEmpty ? candidates.first : null;
        final hovering = from != null;
        final droppable = _dragFrom != null && _dragFrom != idx && !locked;
        String? preview;
        if (hovering) {
          // 넥슨식 전후 미리보기: 끌고 온 선수가 이 자리에서 갖는 OVR
          final fs = _slots[from];
          final fp = fs.player;
          if (fp != null) {
            final before = _slotOvr(fs);
            final after = _ovrAt(fp, fs.grade, slot.spPos);
            preview = '${fs.role.toUpperCase()} ${before ?? '-'} → ${slot.role.toUpperCase()} ${after ?? '-'}';
          }
        }
        return AnimatedScale(
          scale: hovering ? 1.08 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                decoration: hovering
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [BoxShadow(color: _accent.withOpacity(.9), blurRadius: 14, spreadRadius: 1)])
                    : (droppable
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: const [BoxShadow(color: Color(0x66FFFFFF), blurRadius: 8)])
                        : null),
                child: card,
              ),
              if (preview != null)
                Positioned(
                  top: -18,
                  left: -30,
                  right: -30,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xE6141026),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _accent.withOpacity(.8)),
                      ),
                      child: Text(preview,
                          maxLines: 1,
                          style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (slot.player == null || locked) return target; // 빈 자리·GK는 끌 수 없음
    return LongPressDraggable<int>(
      data: idx,
      delay: const Duration(milliseconds: 250),
      hapticFeedbackOnStart: true,
      onDragStarted: () => setState(() => _dragFrom = idx),
      onDragEnd: (_) => setState(() => _dragFrom = null),
      onDraggableCanceled: (_, __) => setState(() => _dragFrom = null),
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(
          opacity: .92,
          child: Transform.scale(scale: 1.1, child: SizedBox(width: cardW, child: _slotCard(idx, cardW))),
        ),
      ),
      childWhenDragging: Opacity(opacity: .35, child: target),
      child: target,
    );
  }

  // ── 팀컬러 멤버 추천 (웹 squad.js computeTcReco/tcRecoPanel 이식 — B안, 2026-09-07) ──
  // 규칙(08-30 확정): 제외·중복은 pid(인물) 기준, 인물별 대표 카드 1장, 그 자리 0강 eachOvr 상위 3,
  // 미발동=비후보 슬롯만 / 발동=전체 슬롯, 손해 자리는 접기, 누르면 즉시 배치(슬롯 강화 유지).
  final Map<int, Map<String, dynamic>> _tcMembersCache = {}; // tc_id → {members, tc}

  static int _pidOf(Map<String, dynamic> p) {
    final pid = p['pid'];
    if (pid is num && pid > 0) return pid.toInt();
    return ((p['spid'] as num?)?.toInt() ?? 0) % 1000000;
  }

  Future<Map<String, dynamic>> _loadTcMembers(int tid) async {
    final hit = _tcMembersCache[tid];
    if (hit != null) return hit;
    final r = await http
        .get(Uri.parse('${ApiService.baseUrl}/api/user/squad/tc-members?tc_id=$tid'))
        .timeout(const Duration(seconds: 25));
    final d = json.decode(r.body);
    if (d['success'] != true) throw Exception(d['message'] ?? '멤버 조회에 실패했습니다.');
    final res = <String, dynamic>{
      'members': (d['members'] as List? ?? []).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList(),
      'tc': Map<String, dynamic>.from(d['tc'] as Map? ?? {}),
    };
    _tcMembersCache[tid] = res;
    return res;
  }

  Map<String, List<_TcRecoEntry>> _computeTcReco(
      Map<String, dynamic> f, List<Map<String, dynamic>> members, bool isActive) {
    final candSet = (f['candidates'] as List? ?? []).map((c) => '$c').toSet();
    final squadPids = _filled.map((s) => _pidOf(s.player!)).toSet();
    final empty = <_TcRecoEntry>[];
    final gain = <_TcRecoEntry>[];
    final loss = <_TcRecoEntry>[];
    for (var idx = 0; idx < _slots.length; idx++) {
      final slot = _slots[idx];
      final p = slot.player;
      if (p != null && !isActive && candSet.contains('${p['spid']}')) continue;
      final cur = p == null ? 0 : _eachOvrAt(p, slot.spPos);
      final byPid = <int, _TcRecoPick>{};
      for (final m in members) {
        final pid = _pidOf(m);
        if (squadPids.contains(pid)) continue;
        final o = _eachOvrAt({'eachOvr': m['each_ovr']}, slot.spPos);
        if (o <= 0) continue;
        final prev = byPid[pid];
        if (prev == null || o > prev.ovr) byPid[pid] = _TcRecoPick(m, o);
      }
      if (byPid.isEmpty) continue;
      final recs = byPid.values.toList()..sort((a, b) => b.ovr - a.ovr);
      final top = recs.take(3).toList();
      final e = _TcRecoEntry(idx: idx, slot: slot, cur: cur, recs: top, best: top.first.ovr - cur);
      if (p == null) {
        empty.add(e);
      } else if (e.best > 0) {
        gain.add(e);
      } else {
        loss.add(e);
      }
    }
    gain.sort((a, b) => b.best - a.best);
    loss.sort((a, b) => b.best - a.best);
    return {'empty': empty, 'gain': gain, 'loss': loss};
  }

  /// 추천 멤버 배치 — 서버 메타(each_ovr…)를 슬롯 선수 형식(eachOvr…)으로 옮겨 기존 _placePlayer 재사용 (슬롯 강화 유지)
  bool _placeRecoMember(int idx, Map<String, dynamic> m) {
    final player = <String, dynamic>{
      'spid': m['spid'],
      'pid': m['pid'],
      'name': m['name'],
      'pay': m['pay'],
      'eachOvr': m['each_ovr'],
      'face_url': m['face_url'],
      'season': m['season_img'],
      'seasonImgBig': m['season_img_big'],
      'position': m['position'],
      if (m['each_price'] != null && '${m['each_price']}'.isNotEmpty) 'eachPrice': m['each_price'],
    };
    return _placePlayer(idx, player, _slots[idx].grade);
  }

  Future<void> _openTcRecoSheet(Map<String, dynamic> f, {required bool isActive}) async {
    final tid = (f['tc_id'] as num).toInt();
    final future = _loadTcMembers(tid);
    final good = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.95,
        builder: (ctx, controller) => FutureBuilder<Map<String, dynamic>>(
          future: future,
          builder: (ctx, snap) {
            final cands = (f['candidates'] as List? ?? []).length;
            final data = snap.data;
            final threshold = (f['threshold'] as num?)?.toInt() ?? (data?['tc']?['threshold'] as num?)?.toInt() ?? 8;
            final lack = threshold - cands;
            final effList = ((f['effects'] as List?) ?? (data?['tc']?['effects'] as List?) ?? [])
                .whereType<Map>()
                .map((e) => '${e['stat']} +${e['value']}')
                .join(' · ');
            final children = <Widget>[
              Row(
                children: [
                  Expanded(
                    child: Text('${f['name']}',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _accent)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: (isActive || lack <= 0 ? good : _rose).withOpacity(.16),
                        borderRadius: BorderRadius.circular(999)),
                    child: Text(
                        isActive || lack <= 0 ? '발동 · 후보 $cands/$threshold' : '후보 $cands/$threshold — $lack명 부족',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isActive || lack <= 0 ? good : _rose)),
                  ),
                ],
              ),
              if (effList.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(effList, style: TextStyle(fontSize: 11.5, color: _subColor)),
                ),
              const SizedBox(height: 10),
            ];
            if (snap.hasError) {
              children.add(Text('멤버를 불러오지 못했습니다. ${snap.error}', style: TextStyle(fontSize: 12, color: _rose)));
            } else if (data == null) {
              children.add(const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: CircularProgressIndicator())));
            } else {
              final members = (data['members'] as List).cast<Map<String, dynamic>>();
              final r = _computeTcReco(f, members, isActive);
              final empty = r['empty']!;
              final gain = r['gain']!;
              final loss = r['loss']!;
              if (empty.isEmpty && gain.isEmpty && loss.isEmpty) {
                children.add(Text('추천할 수 있는 멤버 데이터가 없습니다.', style: TextStyle(fontSize: 12, color: _subColor)));
              } else {
                if (empty.isNotEmpty || gain.isNotEmpty) {
                  children.add(Text('같은 선수는 한 자리에만 배치됩니다. 선수를 누르면 그 자리에 바로 배치돼요.',
                      style: TextStyle(fontSize: 11, color: _subColor)));
                  children.add(const SizedBox(height: 6));
                  for (final e in [...empty, ...gain]) {
                    children.add(_tcRecoSlotRow(ctx, e, good));
                  }
                } else {
                  children.add(Text('교체해서 OVR 이득을 보는 자리가 없습니다. 아래 손해 자리에서 고르거나 조건을 바꿔보세요.',
                      style: TextStyle(fontSize: 11, color: _subColor)));
                }
                if (loss.isNotEmpty) {
                  children.add(Theme(
                    data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      dense: true,
                      title: Text('손해 자리 ${loss.length}개 보기 (교체 시 OVR 하락)',
                          style: TextStyle(fontSize: 11.5, color: _subColor)),
                      children: [for (final e in loss) _tcRecoSlotRow(ctx, e, good)],
                    ),
                  ));
                }
              }
            }
            return ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: children,
            );
          },
        ),
      ),
    );
  }

  /// 추천 시트의 슬롯 한 줄: 포지션 배지 · 현재 선수/OVR · 최대 증감 · 추천 3명(누르면 배치)
  Widget _tcRecoSlotRow(BuildContext sheetCtx, _TcRecoEntry e, Color good) {
    final slot = e.slot;
    final cur = slot.player;
    final chips = <Widget>[];
    for (final r in e.recs) {
      final m = r.m;
      final d = r.ovr - e.cur;
      chips.add(InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          if (_placeRecoMember(e.idx, m)) {
            Navigator.of(sheetCtx).pop();
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(
                  content: Text('${_shortName('${m['name']}')} → ${slot.role.toUpperCase()} 배치'),
                  duration: const Duration(milliseconds: 1400)));
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            border: Border.all(color: _subColor.withOpacity(.45)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SeasonBadge(spid: m['spid'] as num?, height: 12, fallbackText: '${m['season_img'] ?? ''}'),
              const SizedBox(width: 5),
              Text(_shortName('${m['name'] ?? m['spid']}'),
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              const SizedBox(width: 5),
              Text('${r.ovr}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              if (cur != null) ...[
                const SizedBox(width: 3),
                Text(d > 0 ? '+$d' : '$d',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: d > 0 ? good : _rose)),
              ],
              if (m['pay'] != null) ...[
                const SizedBox(width: 5),
                Text('급여 ${m['pay']}', style: TextStyle(fontSize: 10, color: _subColor)),
              ],
            ],
          ),
        ),
      ));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(color: posColor(slot.spPos), borderRadius: BorderRadius.circular(4)),
                child: Text(slot.role.toUpperCase(),
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: cur == null
                    ? Text('빈 자리', style: TextStyle(fontSize: 12, color: _subColor))
                    : Text('${_shortName(cur['name']?.toString())}  OVR ${e.cur}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              Text(
                cur == null ? '채우기' : (e.best > 0 ? '최대 +${e.best}' : '최대 ${e.best}'),
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w800, color: cur == null || e.best > 0 ? good : _rose),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
        ],
      ),
    );
  }

  /// 랭커픽 후보 (정확 포지션 → 같은 계열 폴백, 웹 picksForSlot 이식)
  List<Map<String, dynamic>> _picksForSlot(_Slot slot) {
    final codes = kRoleFallback[slot.role] ?? [slot.role.toUpperCase()];
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final code in codes) {
      final sp = kRoleSppos[code.toLowerCase()];
      if (sp == null) continue;
      for (final p in (_picksByPos['$sp'] ?? [])) {
        if (seen.add('${p['spid']}')) {
          out.add(Map<String, dynamic>.from(p));
        }
      }
    }
    return out;
  }

  void _openSearchSheet(int idx) {
    final slot = _slots[idx];
    final searchCtrl = TextEditingController();
    var pane = 0; // 0=검색, 1=이 자리 랭커픽
    List<Map<String, dynamic>>? results;
    var searching = false;
    Timer? debounce;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          Future<void> doSearch(String name) async {
            if (name.trim().length < 2) return;
            setSheet(() => searching = true);
            final r = await _searchPlayers(name.trim());
            if (searchCtrl.text.trim() != name.trim()) return; // 입력 변경 무시
            setSheet(() {
              searching = false;
              results = r ?? [];
            });
            // 팀컬러 일치 표시·필터용 메타를 묶음 1회로 확보 (1.0.4)
            final ids = (r ?? []).map((c) => c['spid'] as num?).whereType<num>().toList();
            if (ids.isNotEmpty) {
              PlayerMetaStore.ensureAll(ids).then((_) {
                if (context.mounted) setSheet(() {});
              });
            }
          }

          List<Map<String, dynamic>> applyTcFilter(List<Map<String, dynamic>> list) {
            if (!_tcFilterOn) return list;
            return list.where((c) {
              final m = _tcMatches(c['spid'] as num?);
              return m == null || m.isNotEmpty; // 미조회분은 우선 표시
            }).toList();
          }

          final picks = _picksForSlot(slot).take(15).toList();
          final pickIds = picks
              .map((c) => c['spid'] as num?)
              .whereType<num>()
              .where((id) => PlayerMetaStore.cached(id) == null)
              .toList();
          if (pickIds.isNotEmpty) {
            PlayerMetaStore.ensureAll(pickIds).then((_) {
              if (context.mounted) setSheet(() {});
            });
          }
          final usedSpids = _slots
              .asMap()
              .entries
              .where((e) => e.key != idx && e.value.player != null)
              .map((e) => '${e.value.player!['spid']}')
              .toSet();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.75,
            maxChildSize: 0.95,
            builder: (context, controller) => Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 14, bottom: MediaQuery.of(context).viewInsets.bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${slot.role.toUpperCase()} 자리 선수 선택',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  PillTabs(
                    labels: const ['선수 검색', '이 자리 랭커픽'],
                    selectedIndex: pane,
                    onSelected: (i) => setSheet(() => pane = i),
                  ),
                  const SizedBox(height: 10),
                  if (pane == 0) ...[
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                          hintText: '선수명 (게임 내 등록명, 이름 일부 가능)',
                          isDense: true,
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.search, size: 18)),
                      onChanged: (v) {
                        debounce?.cancel();
                        debounce = Timer(const Duration(milliseconds: 350), () => doSearch(v));
                      },
                    ),
                    _tcFilterRow(setSheet),
                    Expanded(
                      child: searching
                          ? const Center(child: CircularProgressIndicator())
                          : results == null
                              ? Center(child: Text('선수명을 입력하세요.', style: TextStyle(fontSize: 12.5, color: _subColor)))
                              : results!.isEmpty
                                  ? Center(
                                      child: Text('검색 결과가 없습니다.', style: TextStyle(fontSize: 12.5, color: _subColor)))
                                  : Builder(builder: (context) {
                                      final shown = applyTcFilter(results!);
                                      if (shown.isEmpty) {
                                        return Center(
                                            child: Text('내 스쿼드 팀컬러와 맞는 카드가 없습니다.',
                                                style: TextStyle(fontSize: 12.5, color: _subColor)));
                                      }
                                      return ListView.builder(
                                        controller: controller,
                                        itemCount: shown.length,
                                        itemBuilder: (context, i) {
                                          final p = shown[i];
                                          final dup = usedSpids.contains('${p['spid']}');
                                          return _playerResultRow(
                                            p,
                                            slot: slot,
                                            disabled: dup,
                                            trailing: Text('1강 ${formatBp(_priceAt(p, 1))}',
                                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                            onTap: () {
                                              if (_placePlayer(idx, p, 1)) {
                                                Navigator.pop(context);
                                              }
                                            },
                                          );
                                        },
                                      );
                                    }),
                    ),
                  ] else ...[
                    Text(
                        _picksByPos.isEmpty
                            ? '랭커픽 데이터가 없습니다. 먼저 "랭커 스쿼드 생성"으로 조건을 조회하세요.'
                            : '${_mode == 'manager' ? '감독모드' : '1vs1'} · 상위 $_top위'
                                '${_teamcolor.isNotEmpty ? ' · $_teamcolor' : ' · 전체 팀컬러'}'
                                '${_snapDate.isNotEmpty ? ' ($_snapDate 수집)' : ''}',
                        style: TextStyle(fontSize: 11, color: _subColor)),
                    _tcFilterRow(setSheet),
                    Expanded(
                      child: picks.isEmpty
                          ? Center(
                              child: Text('이 포지션(${slot.role.toUpperCase()})의 랭커 사용 데이터가 없습니다.',
                                  style: TextStyle(fontSize: 12.5, color: _subColor)))
                          : Builder(builder: (context) {
                              final shownPicks = applyTcFilter(picks);
                              if (shownPicks.isEmpty) {
                                return Center(
                                    child: Text('내 스쿼드 팀컬러와 맞는 카드가 없습니다.',
                                        style: TextStyle(fontSize: 12.5, color: _subColor)));
                              }
                              return ListView.builder(
                                controller: controller,
                                itemCount: shownPicks.length,
                                itemBuilder: (context, i) {
                                  final p = shownPicks[i];
                                  final dup = usedSpids.contains('${p['spid']}');
                                  final users = (p['users'] as num? ?? 0).toInt();
                                  final pct = _base > 0 ? (users * 100.0 / _base).toStringAsFixed(1) : null;
                                  return ListTile(
                                    enabled: !dup,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                                    leading: ClipOval(
                                      child: FaceImage(
                                        url: p['face_url']?.toString(),
                                        spid: p['spid'] as num?,
                                        width: 40,
                                        height: 40,
                                        fallback: const Icon(Icons.person, size: 40),
                                      ),
                                    ),
                                    // 이 목록은 이름 줄에 시즌 배지가 없어 신규특성을 이름 바로 오른쪽에 둔다 (사용자 지정)
                                    title: Row(
                                      children: [
                                        Flexible(
                                          child: Text('${p['name']}${dup ? ' (다른 자리 사용 중)' : ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                        ),
                                        _newTraitIcons(p['spid'] as num?),
                                        _footBadge(p['spid'] as num?),
                                      ],
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            SeasonBadge(
                                                spid: p['spid'] as num?,
                                                height: 13,
                                                fallbackText: p['season']?.toString()),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                  '랭커 $users명 사용'
                                                  '${pct != null ? ' ($pct%)' : ''}',
                                                  style: const TextStyle(fontSize: 12),
                                                  overflow: TextOverflow.ellipsis),
                                            ),
                                          ],
                                        ),
                                        _tcMatchLine(p['spid'] as num?),
                                      ],
                                    ),
                                    isThreeLine: _tcMatches(p['spid'] as num?) != null,
                                    trailing: GradeBadge(grade: (p['grade'] as num? ?? 1).toInt(), size: 20),
                                    onTap: dup
                                        ? null
                                        : () {
                                            if (_placePick(idx, p)) {
                                              Navigator.pop(context);
                                            }
                                          },
                                  );
                                },
                              );
                            }),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => debounce?.cancel());
  }

  /// 검색/시즌 목록 공용 행 (얼굴 · 이름+시즌 · 포지션/급여/이 자리 0강 OVR · 우측 커스텀)
  Widget _playerResultRow(Map<String, dynamic> p,
      {required _Slot slot, bool disabled = false, bool isCurrent = false, Widget? trailing, VoidCallback? onTap}) {
    final posOvr = _eachOvrAt(p, slot.spPos);
    return ListTile(
      enabled: !disabled,
      selected: isCurrent,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: ClipOval(
        child: FaceImage(
          url: p['face_url']?.toString(),
          spid: p['spid'] as num?,
          width: 40,
          height: 40,
          fallback: const Icon(Icons.person, size: 40),
        ),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
                '${p['name'] ?? ''}${disabled ? ' (배치됨)' : ''}'
                '${isCurrent ? ' (현재)' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 6),
          SeasonBadge(spid: p['spid'] as num?, height: 13, fallbackText: p['season']?.toString()),
          _newTraitIcons(p['spid'] as num?),
          _footBadge(p['spid'] as num?),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              '${(p['position'] ?? '').toString().toUpperCase()}'
              ' · 급여 ${p['pay'] ?? '-'}'
              ' · 이 자리 0강 OVR ${posOvr > 0 ? posOvr : '-'}',
              style: TextStyle(fontSize: 11.5, color: _subColor)),
          _tcMatchLine(p['spid'] as num?),
        ],
      ),
      trailing: trailing,
      onTap: disabled ? null : onTap,
    );
  }

  // ── 선수 편집 시트 (강화 1~13 · 시즌 카드 변경 · 검색/제거 — 웹 편집 팝업 이식) ──
  void _openEditSheet(int idx) {
    List<Map<String, dynamic>>? variants;
    var variantsLoading = true;
    var loadRequested = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          final slot = _slots[idx];
          final p = slot.player;
          if (p == null) return const SizedBox.shrink();

          if (!loadRequested) {
            loadRequested = true;
            _searchPlayers(p['name']?.toString() ?? '').then((players) {
              // 검색 응답이 오기 전에 시트를 닫으면 setSheet가 폐기된 상태를 건드려 'Null check operator' 오류
              // (오류 자동 기록 5건·41회, 1.0.8~1.0.12 — 2026-09-11 수정)
              if (!context.mounted) return;
              final pid = _playerPid(p);
              final v = (players ?? []).where((c) => _playerPid(c) == pid).toList();
              setSheet(() {
                variants = v;
                variantsLoading = false;
              });
              // 시즌 카드별 신규특성·팀컬러 메타를 묶음 1회로 확보 (신규특성은 카드마다 다름, 2026-09-20)
              final ids = v.map((c) => c['spid'] as num?).whereType<num>().toList();
              if (ids.isNotEmpty) {
                PlayerMetaStore.ensureAll(ids).then((_) {
                  if (context.mounted) setSheet(() {});
                });
              }
            });
          }

          final ovr = _slotOvr(slot);
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            maxChildSize: 0.95,
            builder: (context, controller) => ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                Text('${slot.role.toUpperCase()} — ${p['name'] ?? ''}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                // 현재 카드 요약
                Row(
                  children: [
                    ClipOval(
                      child: FaceImage(
                        url: p['face_url']?.toString(),
                        spid: p['spid'] as num?,
                        width: 48,
                        height: 48,
                        fallback: const Icon(Icons.person, size: 48),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text('${p['name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(width: 6),
                              SeasonBadge(spid: p['spid'] as num?, height: 14, fallbackText: p['season']?.toString()),
                              // 신규특성 → 양발 + 참여도 (편집 시트 — 목록 행과 같은 순서, 2026-09-28)
                              _newTraitIcons(p['spid'] as num?),
                              _footBadge(p['spid'] as num?),
                            ],
                          ),
                          Text(
                              '${(p['position'] ?? '').toString().toUpperCase()}'
                              ' · 급여 ${p['pay'] ?? '-'}'
                              ' · OVR ${ovr ?? '-'}',
                              style: TextStyle(fontSize: 12, color: _subColor)),
                          Text('${slot.grade}강 시세 ${formatBp(_priceAt(p, slot.grade))}',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _accent)),
                        ],
                      ),
                    ),
                    // 오른쪽 공백에 키·몸무게 (2026-09-28)
                    _bodyStats(p),
                  ],
                ),
                const SizedBox(height: 14),
                _tcChips(p['spid'] as num?),
                const SizedBox(height: 12),
                Text('강화 단계',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _subColor)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var g = 1; g <= 13; g++)
                      GestureDetector(
                        onTap: () {
                          if (g == slot.grade) return;
                          setState(() {
                            slot.grade = g;
                            _tcCalc = null;
                          });
                          setSheet(() {});
                          _scheduleCalc();
                        },
                        child: Container(
                          width: 38,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: g == slot.grade ? _accent.withOpacity(0.20) : Colors.grey.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(8),
                            border: g == slot.grade ? Border.all(color: _accent) : null,
                          ),
                          child: Text('$g',
                              style: TextStyle(fontWeight: FontWeight.w800, color: g == slot.grade ? _accent : null)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('시즌 카드 변경 (강화 단계 유지)',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _subColor)),
                const SizedBox(height: 4),
                if (variantsLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (variants == null || variants!.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('다른 시즌 카드가 없습니다.', style: TextStyle(fontSize: 12.5, color: _subColor)),
                  )
                else
                  for (final c in variants!)
                    _playerResultRow(
                      c,
                      slot: slot,
                      isCurrent: '${c['spid']}' == '${p['spid']}',
                      disabled: '${c['spid']}' != '${p['spid']}' &&
                          _slots.asMap().entries.any((e) =>
                              e.key != idx && e.value.player != null && '${e.value.player!['spid']}' == '${c['spid']}'),
                      trailing: Text('1강 ${formatBp(_priceAt(c, 1))}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      onTap: () {
                        if ('${c['spid']}' == '${p['spid']}') return;
                        setState(() {
                          slot.player = Map<String, dynamic>.from(c);
                          _tcCalc = null;
                        });
                        TraitStore.ensure(c['spid'] as num?);
                        setSheet(() {});
                        _scheduleCalc();
                      },
                    ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _openSearchSheet(idx);
                        },
                        icon: const Icon(Icons.search, size: 16),
                        label: const Text('다른 선수 검색'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            slot.player = null;
                            slot.grade = 1;
                            _tcCalc = null;
                          });
                          _scheduleCalc();
                          Navigator.pop(context);
                        },
                        icon: Icon(Icons.person_remove, size: 16, color: _rose),
                        label: Text('제거', style: TextStyle(color: _rose)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // 집훈 계산기 (2026-08-22, A안) — 이 카드의 세부 능력치로 OVR 시뮬레이션
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.of(this.context).push(MaterialPageRoute(
                        builder: (_) => TrainingCalcScreen(
                          spid: (p['spid'] as num).toInt(),
                          name: '${p['name'] ?? ''}',
                          grade: slot.grade,
                          // 현재 스쿼드에서 발동 중인 팀컬러를 3칸(강화/소속/특성)에 자동 채움 + 구 합계(폴백)
                          tcBonus: _slotTcBonus(slot),
                          tcPreset: _slotTcPreset(slot),
                          role: slot.role,
                          faceUrl: p['face_url']?.toString(),
                          season: p['season']?.toString(),
                        ),
                      ));
                    },
                    icon: const Icon(Icons.fitness_center, size: 16),
                    label: const Text('집훈 계산기'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── 저장/불러오기 (SharedPreferences — 웹 localStorage 이식) ──
  static const _keepFields = [
    'spid',
    'pid',
    'name',
    'season',
    'seasonImgBig',
    'position',
    'pay',
    'eachOvr',
    'eachPrice',
    'face_url',
    'thumb',
  ];

  Map<String, dynamic> _slimPlayer(Map<String, dynamic> p) {
    final out = <String, dynamic>{};
    for (final k in _keepFields) {
      if (p[k] != null) out[k] = p[k];
    }
    return out;
  }

  Future<Map<String, dynamic>> _loadStore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return Map<String, dynamic>.from(json.decode(prefs.getString(_storageKey) ?? '{}'));
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveStore(Map<String, dynamic> store) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, json.encode(store));
  }

  Future<void> _saveSquad() async {
    if (_filled.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('배치된 선수가 없습니다.')));
      return;
    }
    final nameCtrl = TextEditingController(text: '내 스쿼드');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('스쿼드 저장'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: '스쿼드 이름'),
          onSubmitted: (v) => Navigator.pop(context, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(context, nameCtrl.text.trim()), child: const Text('저장')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final store = await _loadStore();
    store[name] = {
      'formation': _formation,
      'custom_label': _customLabel,
      'custom_notice': _customNotice,
      'adap': _adap,
      'saved_at': DateTime.now().toIso8601String(),
      'slots': _slots
          .map((s) => {
                'role': s.role,
                'sp_pos': s.spPos,
                'grade': s.grade,
                'player': s.player == null ? null : _slimPlayer(s.player!),
              })
          .toList(),
    };
    await _saveStore(store);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"$name" 저장 완료 (이 기기에 저장됩니다)')));
    }
  }

  Future<void> _openLoadSheet() async {
    final store = await _loadStore();
    if (store.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('저장된 스쿼드가 없습니다.')));
      }
      return;
    }
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text('저장된 스쿼드', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final name in store.keys.toList())
                      ListTile(
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            '${store[name]?['custom_label'] ?? store[name]?['formation'] ?? ''}'
                            ' · ${(store[name]?['saved_at'] ?? '').toString().split('T').first}',
                            style: TextStyle(fontSize: 11.5, color: _subColor)),
                        trailing: IconButton(
                          icon: Icon(Icons.delete_outline, size: 20, color: _rose),
                          onPressed: () async {
                            store.remove(name);
                            await _saveStore(store);
                            setSheet(() {});
                            if (store.isEmpty && context.mounted) {
                              Navigator.pop(context);
                            }
                          },
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _applySaved(Map<String, dynamic>.from(store[name] as Map));
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _applySaved(Map<String, dynamic> data) {
    final rows = (data['slots'] as List? ?? []).map((s) => Map<String, dynamic>.from(s)).toList();
    if (rows.isEmpty) return;
    setState(() {
      _formation = data['formation']?.toString() ?? '4-3-3';
      _customLabel = data['custom_label']?.toString();
      _customNotice = _customLabel == null ? '' : (data['custom_notice']?.toString() ?? '');
      _adap = (data['adap'] as num? ?? 5).toInt();
      _slots = rows.map((s) {
        final sp = (s['sp_pos'] as num? ?? kRoleSppos[s['role']?.toString() ?? 'st'] ?? 25).toInt();
        return _Slot(s['role']?.toString() ?? (kSpposRole[sp] ?? 'st'), sp,
            player: s['player'] == null ? null : Map<String, dynamic>.from(s['player'] as Map),
            grade: (s['grade'] as num? ?? 1).toInt());
      }).toList();
      _tcCalc = null;
    });
    _scheduleCalc();
  }

  /// 공유 창을 띄울 기준 위치 — '이미지' 버튼의 화면 좌표.
  /// iOS는 Xcode 26 이후 빌드에서 share_plus(12.0.1 미만)가 아이폰에도 이 값을 요구한다.
  /// 비어 있거나 화면 밖으로 나가면 공유가 PlatformException으로 실패한다 (2026-12-18).
  Rect _shareOrigin() {
    final Rect screen = Offset.zero & MediaQuery.sizeOf(context);
    final RenderBox? box = _shareBtnKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final Rect rect = (box.localToGlobal(Offset.zero) & box.size).intersect(screen);
      if (rect.width > 0 && rect.height > 0) return rect;
    }
    // 버튼 위치를 못 구하면 화면 가운데의 작은 영역으로 대신한다
    return Rect.fromCenter(center: screen.center, width: 1, height: 1);
  }

  // ── 이미지 공유 (RepaintBoundary 캡처 — 웹 html2canvas 대응) ──
  Future<void> _shareImage() async {
    // 기준 위치는 비동기 작업 전에 구해 둔다 (그 뒤에는 화면이 바뀌었을 수 있음)
    final Rect origin = _shareOrigin();
    try {
      final boundary = _pitchKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final dir = await getTemporaryDirectory();
      final ts = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final path = '${dir.path}/squad_${ts.year}${two(ts.month)}${two(ts.day)}'
          '_${two(ts.hour)}${two(ts.minute)}.png';
      final file = File(path);
      await file.writeAsBytes(byteData.buffer.asUint8List());
      await Share.shareXFiles([XFile(path)], sharePositionOrigin: origin);
    } catch (e) {
      print('[SquadTab] 이미지 공유 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('이미지 공유에 실패했습니다.')));
      }
    }
  }

  void _clearSquad() {
    if (_filled.isEmpty) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        content: const Text('배치한 선수를 모두 지울까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() {
                _customLabel = null;
                _customNotice = '';
                if (!kFormations.containsKey(_formation)) {
                  _formation = '4-3-3';
                }
                _buildSlots(_formation, keepPlayers: false);
                _tcCalc = null;
              });
            },
            child: const Text('초기화'),
          ),
        ],
      ),
    );
  }

  // ── 팀컬러 선택 시트 (콤보 + 직접입력 자동완성 통합 — 모바일형) ──
  void _openTeamcolorSheet() {
    final tcs = (_meta?['teamcolors'] as List? ?? []).map((t) => Map<String, dynamic>.from(t)).toList();
    final filterCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          final q = filterCtrl.text.trim().toLowerCase();
          final hits = q.isEmpty ? tcs : tcs.where((t) => (t['name'] as String).toLowerCase().contains(q)).toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            maxChildSize: 0.95,
            builder: (context, controller) => Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 14, bottom: MediaQuery.of(context).viewInsets.bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('팀컬러 선택', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: filterCtrl,
                    decoration: const InputDecoration(
                        hintText: '팀컬러 검색',
                        isDense: true,
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.search, size: 18)),
                    onChanged: (_) => setSheet(() {}),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView(
                      controller: controller,
                      children: [
                        ListTile(
                          dense: true,
                          title: const Text('전체 팀컬러'),
                          selected: _teamcolor.isEmpty,
                          onTap: () {
                            setState(() => _teamcolor = '');
                            Navigator.pop(context);
                          },
                        ),
                        for (final t in hits)
                          ListTile(
                            dense: true,
                            title: Text('${t['name']}'),
                            subtitle: Text('${t['pct'] ?? 0}% (${t['users'] ?? 0}명)',
                                style: TextStyle(fontSize: 11, color: _subColor)),
                            selected: _teamcolor == t['name'],
                            onTap: () {
                              setState(() => _teamcolor = t['name'] as String);
                              Navigator.pop(context);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── 조건 패널 ──
  Widget _condPanel() {
    final fms = (_meta?['formations'] as List? ?? []);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: PillTabs(
                labels: const ['감독모드', '1vs1'],
                selectedIndex: _mode == 'manager' ? 0 : 1,
                onSelected: (i) {
                  setState(() => _mode = i == 0 ? 'manager' : '1vs1');
                  _loadMeta();
                },
              ),
            ),
            const SizedBox(width: 8),
            DropdownButton<int>(
              value: _top,
              items:
                  _topOptions.map((t) => DropdownMenuItem(value: t, child: Text(t == 10000 ? '전체' : '상위 $t'))).toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() => _top = v);
                _loadMeta();
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            // 팀컬러: 검색 가능한 선택 시트 (웹 콤보+직접입력 자동완성 통합)
            Expanded(
              child: InkWell(
                onTap: _openTeamcolorSheet,
                borderRadius: BorderRadius.circular(8),
                child: InputDecorator(
                  decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(_teamcolor.isEmpty ? '전체 팀컬러' : _teamcolor,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                      ),
                      Icon(Icons.arrow_drop_down, color: _subColor),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButton<String>(
                value: _formationCond,
                isExpanded: true,
                items: [
                  const DropdownMenuItem(value: '', child: Text('전체 포메이션')),
                  ...fms.map((f) => DropdownMenuItem(
                        value: f['name'] as String,
                        // 값은 서버 키(5줄 원형) 유지, 글자만 넥슨 표기
                        child: Text('${fmtFormation(f['name'])} (${f['pct']}%)', overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: (v) => setState(() => _formationCond = v ?? ''),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: (_metaLoading || _generating) ? null : _generate,
                icon: _generating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_fix_high, size: 18),
                label: Text(_generating ? '생성 중...' : '랭커 스쿼드 생성'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _userLoading ? null : _openUserSquadSheet,
                // 좁은 화면에서 '유저 스/쿼드' 두 줄 줄바꿈 방지 — 한 줄 유지 + 축소
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                icon: _userLoading
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.person_search, size: 16),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('유저 스쿼드', maxLines: 1, softWrap: false),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 포메이션 직접 선택 + 적응도 (웹 동일 기능)
        Row(
          children: [
            Expanded(
              child: DropdownButton<String>(
                value: _customLabel != null ? '__custom' : _formation,
                isExpanded: true,
                items: [
                  ...kFormations.keys.map((f) => DropdownMenuItem(value: f, child: Text('포메이션 $f'))),
                  if (_customLabel != null)
                    DropdownMenuItem(value: '__custom', child: Text(_customLabel!, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v == null || v == '__custom') return;
                  setState(() {
                    _formation = v;
                    _customLabel = null;
                    _customNotice = '';
                    _buildSlots(v, keepPlayers: true);
                    _tcCalc = null;
                  });
                  _scheduleCalc();
                },
              ),
            ),
            const SizedBox(width: 8),
            DropdownButton<int>(
              value: _adap,
              items: [
                for (var a = 1; a <= 5; a++) DropdownMenuItem(value: a, child: Text('적응도 $a')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _adap = v;
                  _tcCalc = null;
                });
                _scheduleCalc();
              },
            ),
          ],
        ),
        // 요청 모드가 아닌 경기 종류에서 불러온 유저 스쿼드면 출처 안내 (서버 source_notice)
        if (_customLabel != null && _customNotice.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(_customNotice, style: TextStyle(fontSize: 11, color: _subColor)),
          ),
      ],
    );
  }

  // ── 요약 카드 (인원/급여/구단가치 + 팀컬러 로고·발동 스킬) ──
  // ── 특성 팀컬러 배정 섹션 (A안, 1.0.5): 팀컬러 행마다 선택(초록)/후보(점선) 칩, 누르면 옮김 ──
  Widget _featureAssignSection() {
    final active = _activeFeatures;
    final inactive = _inactiveFeatures;
    if (active.isEmpty && inactive.isEmpty) return const SizedBox.shrink();
    final good = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final nameOf = <String, String>{
      for (final s in _filled) '${s.player!['spid']}': _shortName(s.player!['name']?.toString())
    };
    String shortTc(String n) {
      final t = n.replaceAll(' 잉글랜드', '');
      return t.length > 8 ? t.substring(0, 8) : t;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (active.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('특성 팀컬러 배정', style: TextStyle(fontSize: 10, color: _subColor)),
              _toolChip('넥슨 기본', () => setState(_resetAssignToNexon)),
              _toolChip('포지션 맞춤', _recommendByPosition, primary: true),
              PopupMenuButton<int>(
                tooltip: '한 팀컬러에 몰아주기',
                onSelected: _assignAllTo,
                itemBuilder: (_) => [
                  for (final f in active)
                    PopupMenuItem(
                        value: (f['tc_id'] as num).toInt(),
                        child: Text('${f['name']} (후보 ${(f['candidates'] as List? ?? []).length})',
                            style: const TextStyle(fontSize: 13))),
                ],
                child: _toolChip('몰아주기 ▾', null),
              ),
            ],
          ),
        ],
        for (final f in active) ...[
          const SizedBox(height: 8),
          Builder(builder: (_) {
            final tid = (f['tc_id'] as num).toInt();
            final cands = (f['candidates'] as List? ?? []).map((c) => '$c').toList();
            final sel = cands.where((sp) => _assign[sp] == tid).toList();
            final effects =
                (f['effects'] as List? ?? []).whereType<Map>().map((e) => '${e['stat']} +${e['value']}').join(' · ');
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ('${f['icon'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Image.network('${f['icon']}',
                        width: 22, height: 22, errorBuilder: (c, e, s) => const SizedBox(width: 22, height: 22)),
                  )
                else
                  const SizedBox(width: 28),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('${f['name']}',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _accent)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration:
                                BoxDecoration(color: good.withOpacity(.18), borderRadius: BorderRadius.circular(999)),
                            child: Text('발동 · 후보 ${cands.length}/${f['threshold']}',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: good)),
                          ),
                          Text('선택 ${sel.length}명', style: TextStyle(fontSize: 10, color: _subColor)),
                          _toolChip('교체 추천', () => _openTcRecoSheet(f, isActive: true)),
                        ],
                      ),
                      if (effects.isNotEmpty) Text(effects, style: TextStyle(fontSize: 11, color: _subColor)),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final sp in cands)
                            Builder(builder: (_) {
                              final here = _assign[sp] == tid;
                              final other = (!here && _assign[sp] != null) ? _featureById(_assign[sp]) : null;
                              final label =
                                  (nameOf[sp] ?? sp) + (other != null ? ' ←${shortTc('${other['name']}')}' : '');
                              return InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => setState(() {
                                  if (here) {
                                    _assign.remove(sp);
                                  } else {
                                    _assign[sp] = tid;
                                  }
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: here ? good.withOpacity(.14) : Colors.transparent,
                                    border: Border.all(color: here ? good : _subColor.withOpacity(.5)),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(label,
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: here ? FontWeight.w700 : FontWeight.w500,
                                          color: here ? good : _subColor)),
                                ),
                              );
                            }),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
        if (inactive.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              dense: true,
              title: Text('미발동 특성 팀컬러 ${inactive.length}개 (후보 부족) — 누르면 부족 인원 추천',
                  style: TextStyle(fontSize: 11.5, color: _subColor)),
              children: [
                Builder(builder: (_) {
                  // 부족 인원 오름차순 — 발동 임박(1~3명 부족)은 강조 (웹 B안 동일)
                  int lackOf(Map<String, dynamic> f) =>
                      ((f['threshold'] as num?)?.toInt() ?? 8) - (f['candidates'] as List? ?? []).length;
                  final sorted = [...inactive]..sort((a, b) => lackOf(a).compareTo(lackOf(b)));
                  return Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final f in sorted)
                        Builder(builder: (_) {
                          final lack = lackOf(f);
                          final near = lack <= 3;
                          return InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _openTcRecoSheet(f, isActive: false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: near ? _accent.withOpacity(.10) : Colors.transparent,
                                border: Border.all(color: near ? _accent : _subColor.withOpacity(.45)),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${f['name']} ${(f['candidates'] as List? ?? []).length}/${f['threshold']}'
                                '${near ? ' · $lack명 부족' : ''}',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: near ? FontWeight.w700 : FontWeight.w500,
                                    color: near ? _accent : _subColor),
                              ),
                            ),
                          );
                        }),
                    ],
                  );
                }),
                const SizedBox(height: 6),
              ],
            ),
          ),
      ],
    );
  }

  Widget _toolChip(String label, VoidCallback? onTap, {bool primary = false}) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          border: Border.all(color: primary ? _accent : _subColor.withOpacity(.5)),
          borderRadius: BorderRadius.circular(8),
        ),
        child:
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: primary ? _accent : null)),
      ),
    );
  }

  /// 총 급여·총 구단가치 — 스쿼드 그림 바로 위, 좌우 2칸 (2026-09-07 사용자 지정: 인원 표기 제거, 팀컬러 카드와 분리)
  Widget _totalsBar() {
    num totalPay = 0;
    var payKnown = 0;
    num totalPrice = 0;
    for (final s in _filled) {
      final pay = num.tryParse('${s.player!['pay'] ?? ''}');
      if (pay != null) {
        totalPay += pay;
        payKnown++;
      }
      totalPrice += _priceAt(s.player!, s.grade);
    }
    // 시세 상태 보조 줄: 계산 중 / 미확보 N명(다시 시도) / 기준 시각(30분 초과)
    final missing = _priceMissingSpids.length;
    final stale = _oldestStalePriceAt;
    Widget? priceSub;
    if (_filled.isNotEmpty) {
      if (_pricesLoading) {
        priceSub = Text('시세 확인 중…', style: TextStyle(fontSize: 10, color: _subColor));
      } else if (missing > 0) {
        priceSub = InkWell(
          onTap: _retryPrices,
          child: Text('시세 미확보 $missing명 · 다시 시도',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _accent)),
        );
      } else if (stale != null) {
        priceSub = Text('기준 ${_hhmm(stale)} (넥슨 재조회 실패로 마지막 시세)',
            style: TextStyle(fontSize: 10, color: _subColor));
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _totalCell('총 급여', payKnown == 0 ? '-' : '$totalPay / $_payLimit',
                color: totalPay > _payLimit ? _rose : null),
          ),
          const SizedBox(width: 8),
          Expanded(
              child: _totalCell('총 구단가치', totalPrice == 0 ? (_pricesLoading ? '계산 중…' : '-') : formatBp(totalPrice),
                  sub: priceSub)),
        ],
      ),
    );
  }

  Widget _totalCell(String label, String value, {Color? color, Widget? sub}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _subColor.withOpacity(.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10, color: _subColor)),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          if (sub != null) sub,
        ],
      ),
    );
  }

  /// 팀컬러 카드 (발동 목록 + 특성 배정) — 스쿼드 그림 아래
  Widget _teamColorCard() {
    // 팀컬러 발동 목록 (소속/특성/강화 — 로고·발동 스킬 포함, 웹 renderTeamColor 이식)
    final tcEntries = <Map<String, dynamic>>[];
    final tc = _tcCalc?['total_team_color'] as Map?;
    if (tc != null) {
      for (final sec in const [
        ['affiliation', '소속'],
        ['enhance', '강화'],
      ]) {
        final entries = tc[sec[0]] as Map? ?? {};
        for (final e in entries.values) {
          if (e is! Map) continue;
          final skills = (e['skill']?.toString() ?? '').split('|').where((s) => s.trim().isNotEmpty).join(' · ');
          tcEntries.add({
            'label': sec[1],
            'name': '${e['name'] ?? ''}',
            'lv': e['lv'],
            'cnt': e['playercnt'] ?? (e['playerlist'] as List?)?.length ?? '',
            'image': e['image']?.toString() ?? '',
            'skill': skills,
          });
        }
      }
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('팀컬러', style: TextStyle(fontSize: 10, color: _subColor)),
            const SizedBox(height: 4),
            if (_filled.isEmpty)
              Text('배치된 선수가 없습니다.', style: TextStyle(fontSize: 12, color: _subColor))
            else if (_tcCalc == null)
              Text('팀컬러 계산 중...', style: TextStyle(fontSize: 12, color: _subColor))
            else if (tcEntries.isEmpty && _activeFeatures.isEmpty)
              Text('발동한 팀컬러가 없습니다.', style: TextStyle(fontSize: 12, color: _subColor))
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _featureAssignSection(),
                  for (final e in tcEntries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if ((e['image'] as String).isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Image.network(
                                e['image'] as String,
                                width: 22,
                                height: 22,
                                errorBuilder: (c, err, s) => const SizedBox(width: 22, height: 22),
                              ),
                            )
                          else
                            const SizedBox(width: 28),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 5,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text('${e['name']}',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: e['label'] == '특별' ? _accent : null)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: e['label'] == '특별'
                                            ? _accent.withOpacity(0.18)
                                            : Colors.grey.withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                          '${e['label']}'
                                          '${e['lv'] != null ? ' Lv.${e['lv']}' : ''}'
                                          ' · ${e['cnt']}명',
                                          style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: e['label'] == '특별' ? _accent : _subColor)),
                                    ),
                                  ],
                                ),
                                if ((e['skill'] as String).isNotEmpty)
                                  Text('${e['skill']}', style: TextStyle(fontSize: 11, color: _subColor)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ── 필드 ──
  Widget _slotCard(int idx, double cardW) {
    final slot = _slots[idx];
    final pick = slot.player;
    final footer = <Widget>[];
    if (pick != null) {
      // 선수명 아래 = 시세만 (OVR·급여·시즌은 카드 코너로 이동 — 2026-08-19 사용자 확정)
      final price = _priceAt(pick, slot.grade);
      if (price > 0) {
        footer.add(Text(formatBp(price),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB9E3C6),
                shadows: [Shadow(color: Colors.black87, blurRadius: 3)])));
      }
    }
    return PlayerFieldCard(
      cardW: cardW,
      spPos: slot.spPos,
      spid: pick?['spid'] as num?,
      faceUrl: pick?['face_url']?.toString(),
      name: pick == null ? '' : _shortName(pick['name']?.toString()),
      grade: pick == null ? null : slot.grade,
      ovr: pick == null ? null : _slotOvr(slot),
      pay: pick?['pay'],
      seasonFallback: pick?['season']?.toString(),
      footerLines: footer,
      empty: pick == null,
      onTap: () => _onSlotTap(idx),
    );
  }

  Widget _field() {
    return RepaintBoundary(
      key: _pitchKey,
      child: AspectRatio(
        aspectRatio: 0.72,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            final cardW = w / 5.4;
            // 겹침 방지 공용 배치 (같은 줄 자동 분산 — ST·CF 등, 2026-09-11)
            final coords = layoutRoleCoords(
                [for (final s in _slots) kSpposRole[s.spPos] ?? 'cm']);
            // 축구장 배경(시안 A) — 라인 마킹은 PitchField가 그림 (2026-09-07)
            return PitchField(
              child: Stack(
                children: [
                  for (var i = 0; i < _slots.length; i++)
                    Builder(builder: (context) {
                      final fx = coords[i][0];
                      final fy = coords[i][1];
                      return Positioned(
                        left: (w - cardW) * fx,
                        top: 8 + (h - cardW * 0.62 - 58 - kWorkRateRowH) * fy,   // 참여도 줄만큼 여유 (09-28)
                        child: _draggableSlot(i, cardW),
                      );
                    }),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _actionBar() {
    Widget btn(IconData icon, String label, VoidCallback onTap, {Key? key}) => Expanded(
          child: OutlinedButton.icon(
            key: key,
            onPressed: onTap,
            icon: Icon(icon, size: 15),
            label: Text(label, style: const TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
          ),
        );
    return Row(
      children: [
        btn(Icons.save_outlined, '저장', _saveSquad),
        const SizedBox(width: 6),
        btn(Icons.folder_open, '불러오기', _openLoadSheet),
        const SizedBox(width: 6),
        btn(Icons.refresh, '초기화', _clearSquad),
        const SizedBox(width: 6),
        btn(Icons.ios_share, '이미지', _shareImage, key: _shareBtnKey),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: _loadMeta,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _condPanel(),
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _rose.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_error!, style: TextStyle(color: _rose)),
              ),
            const SizedBox(height: 12),
            _totalsBar(),
            _field(),
            const SizedBox(height: 8),
            _actionBar(),
            const SizedBox(height: 6),
            Text(
              '빈 자리를 누르면 선수 검색/랭커픽, 배치된 카드를 누르면 강화·시즌 변경, '
              '길게 눌러 끌어다 놓으면 자리를 바꿀 수 있습니다(골키퍼 제외).'
              '${_snapDate.isNotEmpty ? ' ($_snapDate 랭커픽 수집 기준)' : ''}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            _teamColorCard(),
            if (_metaLoading)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

/// 팀컬러 멤버 추천 — 후보 카드 1장 (그 자리 0강 eachOvr)
class _TcRecoPick {
  final Map<String, dynamic> m;
  final int ovr;
  const _TcRecoPick(this.m, this.ovr);
}

/// 팀컬러 멤버 추천 — 슬롯 1개의 추천 결과
class _TcRecoEntry {
  final int idx;
  final _Slot slot;
  final int cur; // 현재 선수의 그 자리 0강 OVR (빈 자리면 0)
  final List<_TcRecoPick> recs;
  final int best; // recs.first.ovr - cur
  const _TcRecoEntry({required this.idx, required this.slot, required this.cur, required this.recs, required this.best});
}
