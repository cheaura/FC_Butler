import 'package:flutter/material.dart';
import '../providers/theme_provider.dart';

// 승부차기 골키퍼 교체 통계 카드 (2026-12-13) — 통계 탭, 시간대별 승률 아래
// 서버 /api/user/gk-sub-stats 응답을 그대로 받는다 (웹 대시보드 통계 탭 카드와 같은 내용).
// - 내 기록 / 전체 사용자: 매크로 기록 기준 (매크로가 교체를 신청하고 적용을 확인한 경기 + 경기 종료 때 보낸 결과)
// - 참고: 넥슨 경기 기록에서 교체 명단 골키퍼가 출전한 팀과 아닌 팀 (상대 팀·손 교체 포함)
// - 매크로 자동 교체 신청 기록 요약
// 표본이 모자라면(서버 기준 양쪽 30경기 미만) 유의 판정을 하지 않는다.
// 2026-12-16: 교체 효과 분석(종합 판정·교체 순간 점수 상황별 결과·교체 뒤 득점·실점·표본 기준) +
//   조회 조건(기간, 골키퍼 — 매크로 GK교체 설정에 시즌·이름을 적어 둔 경우) 추가. 웹 카드와 같은 구성·문구.

/// 숫자 천 단위 쉼표
String _gkNum(dynamic v) {
  final n = (v as num? ?? 0).toInt();
  final s = n.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return n < 0 ? '-$buf' : buf.toString();
}

String _gkPct(dynamic v) => v == null ? '-' : '${(v as num).toStringAsFixed(1)}%';
String _gkAvg(dynamic v) => v == null ? '-' : (v as num).toStringAsFixed(2);
String _gkSigned(num v) => '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}%p';

/// 비교 결과 한 줄 — 웹 gk_sub_stats.js verdictText 와 같은 문구
String gkSubVerdictText(Map<String, dynamic> c) {
  final withSub = Map<String, dynamic>.from(c['with_sub'] ?? {});
  final withoutSub = Map<String, dynamic>.from(c['without_sub'] ?? {});
  if ((withSub['games'] as num? ?? 0) == 0) return 'GK를 교체한 승부차기 경기가 아직 없습니다.';
  if ((withoutSub['games'] as num? ?? 0) == 0) return '비교할 경기(GK를 교체하지 않은 승부차기)가 없습니다.';
  final diff = c['diff_pp'] as num? ?? 0;
  final verdict = c['verdict']?.toString();
  if (verdict == 'insufficient') {
    return '승률 차이 ${_gkSigned(diff)} · 표본 부족 (양쪽 모두 ${c['min_sample'] ?? 30}경기 이상이어야 판정)';
  }
  if (verdict == 'significant') return '승률 차이 ${_gkSigned(diff)} · 우연으로 보기 어려운 차이';
  return '승률 차이 ${_gkSigned(diff)} · 우연 수준의 차이';
}

/// 매크로 자동 교체 신청 요약 한 줄
String gkSubMacroText(Map<String, dynamic>? m) {
  if (m == null || (m['requests'] as num? ?? 0) == 0) return '매크로 자동 교체 기록이 아직 없습니다.';
  // 신청은 경기가 멈춰야 실제로 적용된다 — 매크로가 화면에서 교체를 확인했는지도 같이 보여 준다
  final parts = <String>['매크로 교체 신청 ${m['requests']}회'];
  if ((m['applied'] as num? ?? 0) > 0) parts.add('적용 확인 ${m['applied']}');
  if ((m['unconfirmed'] as num? ?? 0) > 0) parts.add('적용 확인 못 함 ${m['unconfirmed']}');
  if ((m['unchecked'] as num? ?? 0) > 0) parts.add('확인 기능 이전 기록 ${m['unchecked']}');
  parts.addAll(['승부차기까지 간 경기 ${m['went_to_pk'] ?? 0}', '승부차기 승 ${m['pk_wins'] ?? 0}']);
  if ((m['pending'] as num? ?? 0) > 0) parts.add('경기 중 ${m['pending']}');
  if ((m['no_result'] as num? ?? 0) > 0) parts.add('결과 없음 ${m['no_result']}');
  if ((m['not_done'] as num? ?? 0) > 0) parts.add('교체하지 않음 ${m['not_done']}');
  return parts.join(' · ');
}

/// 전적 탭 요약 아래 승부차기 전적 줄 (2026-12-13) — 서버 pk_statistics 를 그대로 받는다.
/// - 승부차기: 전적과 같은 필터 기준. 승부차기 경기가 없으면 숨긴다.
/// - GK 교체: 매크로가 GK를 교체한 승부차기 경기 전적 (매크로 기록 기준 누적). 감독모드에서만.
class PkRecordLines extends StatelessWidget {
  final Map<String, dynamic> stats;
  final bool showGkSub;

  const PkRecordLines({Key? key, required this.stats, required this.showGkSub}) : super(key: key);

  static Map<String, dynamic> _b(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  /// 승부차기 경기 수 (0이면 줄을 숨긴다)
  static int pkTotal(Map<String, dynamic> stats) => (_b(stats['pk'])['total'] as num? ?? 0).toInt();

  /// 매크로가 GK를 교체한 승부차기 경기 수
  static int gkSubTotal(Map<String, dynamic> stats) => (_b(stats['gk_sub'])['total'] as num? ?? 0).toInt();

  @override
  Widget build(BuildContext context) {
    final showPk = pkTotal(stats) > 0;
    final showGk = showGkSub && (showPk || gkSubTotal(stats) > 0);
    if (!showPk && !showGk) return const SizedBox.shrink();
    final tokens = PanenkaTokens.of(context);
    Widget line(String label, Map<String, dynamic> b) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              SizedBox(width: 64, child: Text(label, style: TextStyle(fontSize: 12, color: tokens.mute))),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${_gkNum(b['total'])}경기 · ${_gkNum(b['wins'])}승 ${_gkNum(b['losses'])}패 · 승률 ${_gkPct(b['win_rate'] ?? 0)}',
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 20, color: tokens.mute.withOpacity(0.3)),
        if (showPk) line('승부차기', _b(stats['pk'])),
        if (showGk) ...[
          line('GK 교체', _b(stats['gk_sub'])),
          Padding(
            padding: const EdgeInsets.only(left: 64, top: 1),
            child: Text('매크로 자동 교체 기록 · 전체 기간', style: TextStyle(fontSize: 10.5, color: tokens.mute)),
          ),
        ],
      ],
    );
  }
}

/// 골키퍼 교체 통계 조회 조건 (2026-12-16) — 기간과 골키퍼는 서로 독립이라 따로·함께 걸 수 있다.
/// keeperKey: 'all'(가리지 않음) | 'none'(시즌·이름을 적지 않은 기록만) | 'k:<시즌>\u001f<이름>'(소문자)
class GkSubFilter {
  final DateTime? from;
  final DateTime? to;
  final String keeperKey;
  final String gkSeason;
  final String gkName;

  const GkSubFilter({this.from, this.to, this.keeperKey = 'all', this.gkSeason = '', this.gkName = ''});

  GkSubFilter withPeriod(DateTime? newFrom, DateTime? newTo) =>
      GkSubFilter(from: newFrom, to: newTo, keeperKey: keeperKey, gkSeason: gkSeason, gkName: gkName);

  GkSubFilter withKeeper(String key, {String season = '', String name = ''}) =>
      GkSubFilter(from: from, to: to, keeperKey: key, gkSeason: season, gkName: name);

  /// 날짜 → YYYY-MM-DD
  static String ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 서버 조회 주소에 붙일 값들 (비어 있으면 붙이지 않는다)
  Map<String, String> toQuery() {
    final q = <String, String>{};
    if (from != null) q['from'] = ymd(from!);
    if (to != null) q['to'] = ymd(to!);
    if (keeperKey == 'none') {
      q['gk_none'] = '1';
    } else if (keeperKey != 'all') {
      q['gk_season'] = gkSeason;
      q['gk_name'] = gkName;
    }
    return q;
  }
}

/// 서버 keepers 목록 한 줄 → 선택 칸의 값
String gkSubKeeperKey(Map<String, dynamic> k) {
  final season = (k['season'] ?? '').toString();
  final name = (k['name'] ?? '').toString();
  return (season.isEmpty && name.isEmpty) ? 'none' : 'k:${season.toLowerCase()}\u001f${name.toLowerCase()}';
}

/// 서버 keepers 목록 한 줄 → 선택 칸에 보이는 이름
String gkSubKeeperLabel(Map<String, dynamic> k) {
  final season = (k['season'] ?? '').toString();
  final name = (k['name'] ?? '').toString();
  final label = (season.isEmpty && name.isEmpty) ? '시즌·이름 안 적음' : '$season $name'.trim();
  return '$label (${_gkNum(k['games'])}경기)';
}

/// 종합 판정 이름 — 웹 gk_sub_stats.js OVERALL_TITLE 과 같은 문구
const Map<String, String> kGkSubOverallTitle = {
  'keep': '교체 유지가 유리',
  'stop': '교체하지 않는 쪽이 유리',
  'mixed': '결과가 엇갈림',
  'unclear': '아직 가려지지 않음',
  'insufficient': '아직 표본 부족',
};

class GkSubStatsCard extends StatelessWidget {
  /// 서버 응답 전체 ({success, data} 또는 {success:false, error}). null = 불러오는 중
  final Map<String, dynamic>? response;

  /// 조회 조건과, 조건을 바꿨을 때 부르는 함수 (없으면 조건 칸을 그리지 않는다)
  final GkSubFilter filter;
  final ValueChanged<GkSubFilter>? onFilterChanged;

  /// 시험에서 '오늘'을 고정하려고 받는다 (없으면 현재 시각)
  final DateTime? today;

  const GkSubStatsCard({
    Key? key,
    required this.response,
    this.filter = const GkSubFilter(),
    this.onFilterChanged,
    this.today,
  }) : super(key: key);

  static Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static int _int(dynamic v) => (v as num? ?? 0).toInt();
  static List<String> _lines(Map<String, dynamic> an) =>
      (an['lines'] is List) ? (an['lines'] as List).map((e) => e.toString()).toList() : <String>[];

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    final resp = response;
    final data = (resp != null && resp['success'] == true && resp['data'] is Map)
        ? Map<String, dynamic>.from(resp['data'])
        : null;
    final keepers = (data != null && data['keepers'] is List)
        ? (data['keepers'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final analysis = (data != null && data['analysis'] is Map) ? _map(data['analysis']) : null;
    final analysisAll = (data != null && data['analysis_all'] is Map) ? _map(data['analysis_all']) : null;
    final lines = analysis == null ? <String>[] : _lines(analysis);
    final minSample = analysis == null ? 30 : (_int(_map(analysis['pk_test'])['min_sample']) == 0
        ? 30
        : _int(_map(analysis['pk_test'])['min_sample']));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('승부차기 골키퍼 교체', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text('매크로가 골키퍼를 교체한 감독모드 경기 기준', style: TextStyle(fontSize: 11, color: tokens.mute)),
            const SizedBox(height: 12),
            if (onFilterChanged != null) ...[
              _filterBlock(context, tokens, keepers),
              const SizedBox(height: 12),
            ],
            if (resp == null)
              const Center(child: Padding(padding: EdgeInsets.all(16.0), child: Text('불러오는 중...')))
            else if (data == null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(resp['error']?.toString() ?? '조회에 실패했습니다'),
                ),
              )
            else ...[
              if (analysis != null) ...[
                _verdictBox(tokens, analysis, lines),
                const SizedBox(height: 14),
              ],
              _sectionTitle('승부차기까지 간 경기'),
              _headerRow(tokens),
              ..._group(tokens, '내 기록', Map<String, dynamic>.from(data['mine'] ?? {})),
              ..._group(tokens, '전체 사용자', Map<String, dynamic>.from(data['all_users'] ?? {})),
              ..._group(tokens, '참고 · 넥슨 경기 기록 (상대 팀 포함)', Map<String, dynamic>.from(data['nexon'] ?? {}),
                  labels: const ['교체 GK 출전', '출전 없음']),
              if (lines.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('내 기록 — ${lines[0]}', style: const TextStyle(fontSize: 12, height: 1.45)),
              ],
              if (analysis != null) ...[
                const SizedBox(height: 16),
                _sectionTitle('교체 순간 점수 상황별 결과'),
                _situationHeader(tokens),
                ..._situationGroup(tokens, '내 기록', analysis),
                if (analysisAll != null) ..._situationGroup(tokens, '전체 사용자', analysisAll),
                const SizedBox(height: 6),
                Text(
                  '승차 = 승부차기. 이기는 중 → 승차 = 동점을 내준 경기, 이기는 중 → 연장 패 = 역전당한 경기, 지는 중 → 승차 = 동점을 만든 경기입니다. '
                  "교체 순간의 점수는 매크로 2.1.1부터 기록되며, 그 전 버전으로 치른 경기는 '점수 기록 없음'으로 묶입니다.",
                  style: TextStyle(fontSize: 11, color: tokens.mute, height: 1.4),
                ),
                const SizedBox(height: 16),
                _sectionTitle('교체 뒤 득점·실점', sub: '내 기록 · 연장 끝까지'),
                _afterTiles(tokens, _map(analysis['after'])),
                if (lines.length > 1) ...[
                  const SizedBox(height: 8),
                  Text(lines[1], style: const TextStyle(fontSize: 12, height: 1.45)),
                ],
                if (lines.length > 2) ...[
                  const SizedBox(height: 16),
                  _sectionTitle('표본 기준'),
                  Text(
                    '${lines[2].replaceFirst(RegExp(r'^표본 기준:\s*'), '')} 한쪽이 $minSample경기 미만이면 판정하지 않습니다.',
                    style: const TextStyle(fontSize: 12, height: 1.45),
                  ),
                ],
                if (analysisAll != null && _lines(analysisAll).isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _sectionTitle('전체 사용자'),
                  for (final line in _lines(analysisAll))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('· ', style: TextStyle(fontSize: 12, color: tokens.mute)),
                          Expanded(child: Text(line, style: const TextStyle(fontSize: 12, height: 1.45))),
                        ],
                      ),
                    ),
                ],
              ],
              const SizedBox(height: 12),
              Text(gkSubMacroText(data['macro'] is Map ? Map<String, dynamic>.from(data['macro']) : null),
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              Text(
                "'GK 교체'는 매크로가 교체를 신청해 실제로 교체된 경기 중 승부차기까지 간 경기이고, 결과는 매크로가 경기 종료 때 보낸 기록입니다. "
                '신청 뒤 경기가 멈추지 않아 교체를 확인하지 못한 경기는 넣지 않습니다(확인 기능이 없던 이전 버전 기록은 신청 기준). '
                "'참고' 줄은 넥슨 경기 기록에서 교체 명단 골키퍼가 출전한 팀을 센 것으로, 손으로 교체한 경기와 상대 팀이 포함됩니다.",
                style: TextStyle(fontSize: 11, color: tokens.mute, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, {String? sub}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          if (sub != null) TextSpan(text: '  $sub', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
        ])),
      );

  // ── 조회 조건: 골키퍼(시즌·이름을 적은 기록이 있을 때만) · 기간 ──
  Widget _filterBlock(BuildContext context, PanenkaTokens tokens, List<Map<String, dynamic>> keepers) {
    final named = keepers.any((k) => gkSubKeeperKey(k) != 'none');
    final now = today ?? DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    bool isRange(int days) =>
        filter.from != null &&
        filter.to != null &&
        GkSubFilter.ymd(filter.from!) == GkSubFilter.ymd(day.subtract(Duration(days: days - 1))) &&
        GkSubFilter.ymd(filter.to!) == GkSubFilter.ymd(day);
    final quick = (filter.from == null && filter.to == null) ? 0 : (isRange(7) ? 1 : (isRange(30) ? 2 : -1));

    Future<void> pick(bool isFrom) async {
      final current = isFrom ? filter.from : filter.to;
      final first = DateTime(2026, 1, 1);
      final last = day.isBefore(first) ? first : day;
      final initial = (current == null || current.isAfter(last) || current.isBefore(first)) ? last : current;
      final picked = await showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);
      if (picked == null) return;
      onFilterChanged!(isFrom ? filter.withPeriod(picked, filter.to) : filter.withPeriod(filter.from, picked));
    }

    Widget quickButton(String label, int index, VoidCallback onTap) {
      final on = quick == index;
      return Expanded(
        child: Material(
          color: on ? tokens.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: SizedBox(
              height: 40,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                          color: on ? tokens.accentInk : tokens.mute)),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget dateButton(DateTime? value, String hint, bool isFrom) => Expanded(
          child: OutlinedButton(
            onPressed: () => pick(isFrom),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              side: BorderSide(color: tokens.lineStrong),
              foregroundColor: tokens.ink,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value == null ? hint : GkSubFilter.ymd(value),
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontSize: 12.5, color: value == null ? tokens.mute : tokens.ink)),
            ),
          ),
        );

    final keeperValue = (filter.keeperKey == 'all' || keepers.any((k) => gkSubKeeperKey(k) == filter.keeperKey))
        ? filter.keeperKey
        : 'all';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (named) ...[
          Row(
            children: [
              Text('골키퍼', style: TextStyle(fontSize: 12, color: tokens.mute)),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(color: tokens.lineStrong),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: keeperValue,
                      isExpanded: true,
                      isDense: true,
                      style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
                          .copyWith(fontSize: 13, color: tokens.ink),
                      items: [
                        const DropdownMenuItem(value: 'all', child: Text('전체', overflow: TextOverflow.ellipsis)),
                        for (final k in keepers)
                          DropdownMenuItem(
                            value: gkSubKeeperKey(k),
                            child: Text(gkSubKeeperLabel(k), overflow: TextOverflow.ellipsis, maxLines: 1),
                          ),
                      ],
                      onChanged: (key) {
                        if (key == null || key == filter.keeperKey) return;
                        final picked =
                            keepers.firstWhere((k) => gkSubKeeperKey(k) == key, orElse: () => <String, dynamic>{});
                        onFilterChanged!(filter.withKeeper(key,
                            season: (picked['season'] ?? '').toString(), name: (picked['name'] ?? '').toString()));
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: tokens.soft, borderRadius: BorderRadius.circular(999)),
          child: Row(
            children: [
              quickButton('전체', 0, () => onFilterChanged!(filter.withPeriod(null, null))),
              quickButton(
                  '최근 7일', 1, () => onFilterChanged!(filter.withPeriod(day.subtract(const Duration(days: 6)), day))),
              quickButton(
                  '최근 30일', 2, () => onFilterChanged!(filter.withPeriod(day.subtract(const Duration(days: 29)), day))),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            dateButton(filter.from, '시작일', true),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('~', style: TextStyle(color: tokens.mute)),
            ),
            dateButton(filter.to, '종료일', false),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          named
              ? "골키퍼와 기간은 따로 걸어도 되고 함께 걸어도 됩니다. 기간은 교체한 날 기준이고, 골키퍼 선택은 내 기록에만 적용됩니다. '교체 없음'은 조건과 상관없이 전체 기록입니다."
              : "기간은 교체한 날 기준입니다. 매크로 'GK교체 설정'에 골키퍼 시즌·이름을 적어 두면 골키퍼별로도 나눠 볼 수 있습니다. '교체 없음'은 조건과 상관없이 전체 기록입니다.",
          style: TextStyle(fontSize: 11, color: tokens.mute, height: 1.4),
        ),
      ],
    );
  }

  // ── 종합 판정: 판정 이름 + 설명 + 표본 막대 (승부차기까지 간 교체 경기 수 기준) ──
  Widget _verdictBox(PanenkaTokens tokens, Map<String, dynamic> an, List<String> lines) {
    final overall = an['overall']?.toString() ?? '';
    final badgeInk = overall == 'keep' ? tokens.winInk : (overall == 'stop' ? tokens.loseInk : tokens.accentInk);
    final pk = _map(an['pk_test']);
    final games = _int(_map(pk['with'])['games']);
    final minSample = _int(pk['min_sample']) == 0 ? 30 : _int(pk['min_sample']);
    final need10 = pk['need_10pp'] == null ? null : _int(pk['need_10pp']);
    final need5 = pk['need_5pp'] == null ? null : _int(pk['need_5pp']);
    // 막대 끝값: 10%p 기준을 못 채웠으면 거기까지(세로선=판정 최소 표본), 채웠으면 5%p 기준까지(세로선=10%p 기준)
    int? goal, mark;
    String goalText = '', markText = '';
    if (need10 != null && need10 > 0 && games < need10) {
      goal = need10;
      goalText = '10%p 차이 판정 기준 ${_gkNum(need10)}경기';
      mark = minSample;
      markText = '세로선 = 판정 최소 $minSample경기';
    } else if (need10 != null && need5 != null && need5 > 0) {
      goal = need5;
      goalText = '5%p 차이 판정 기준 ${_gkNum(need5)}경기';
      mark = need10;
      markText = '세로선 = 10%p 차이 판정 기준 ${_gkNum(need10)}경기';
    }
    final barGoal = goal;
    final barMark = (goal != null && mark != null && mark < goal) ? mark : null;
    final caption = <String>[
      '교체한 승부차기 ${_gkNum(games)}경기',
      if (barGoal != null) goalText,
      if (barMark != null) markText,
      if (pk['detectable_pp'] != null) '지금 표본으로는 ${pk['detectable_pp']}%p 넘게 벌어져야 가려낼 수 있음',
    ];
    final last = lines.isEmpty ? '' : lines.last.replaceFirst(RegExp(r'^종합:\s*'), '');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: tokens.soft, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: badgeInk.withOpacity(0.18), borderRadius: BorderRadius.circular(999)),
                child: Text('종합 판정', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeInk)),
              ),
              Text(kGkSubOverallTitle[overall] ?? '-', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          if (last.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(last, style: const TextStyle(fontSize: 12.5, height: 1.45)),
          ],
          if (barGoal != null) ...[
            const SizedBox(height: 10),
            Semantics(
              label: '교체한 승부차기 $games경기, $goalText',
              child: SizedBox(
                height: 16,
                child: LayoutBuilder(builder: (context, box) {
                  final width = box.maxWidth;
                  final fill = (games / barGoal).clamp(0.0, 1.0) * width;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 3,
                        height: 10,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                              color: tokens.lineStrong.withOpacity(0.25), borderRadius: BorderRadius.circular(999)),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 3,
                        height: 10,
                        width: fill,
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: tokens.accentInk, borderRadius: BorderRadius.circular(999)),
                        ),
                      ),
                      if (barMark != null)
                        Positioned(
                          left: (barMark / barGoal) * width - 1,
                          top: 0,
                          height: 16,
                          width: 2,
                          child: ColoredBox(color: tokens.ink),
                        ),
                    ],
                  );
                }),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(caption.join(' · '), style: TextStyle(fontSize: 11, color: tokens.mute, height: 1.4)),
        ],
      ),
    );
  }

  // ── 교체 순간 점수 상황별 결과 ──
  // 열 너비 비율: 교체 순간 9 · 경기 4 · 연장 승 4 · 연장 패 4 · 승차 승 4 · 승차 패 4 · 승률 5
  Widget _situationCells(List<Widget> cells) => Row(
        children: [
          Expanded(flex: 9, child: cells[0]),
          for (var i = 1; i < cells.length; i++)
            Expanded(
              flex: i == cells.length - 1 ? 5 : 4,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Align(alignment: Alignment.centerRight, child: cells[i]),
              ),
            ),
        ],
      );

  Widget _situationHeader(PanenkaTokens tokens) {
    final st = TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: tokens.mute);
    Widget head(String h, Alignment align) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align,
          child: Text(h, style: st, maxLines: 1, softWrap: false),
        );
    return Container(
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.mute.withOpacity(0.35)))),
      child: _situationCells([
        head('교체 순간', Alignment.centerLeft),
        for (final h in const ['경기', '연장 승', '연장 패', '승차 승', '승차 패', '승률']) head(h, Alignment.centerRight),
      ]),
    );
  }

  static const List<List<String>> _situations = [
    ['winning', '이기는 중'],
    ['draw', '동점'],
    ['losing', '지는 중'],
    ['unknown', '점수 기록 없음'],
  ];

  List<Widget> _situationGroup(PanenkaTokens tokens, String title, Map<String, dynamic> an) {
    final by = _map(an['by_situation']);
    int games(String key) => _int(_map(by[key])['games']);
    // 점수 상황이 기록된 경기가 하나도 없으면(전부 이전 버전 기록) 0뿐인 세 줄은 만들지 않는다
    final recorded = games('winning') + games('draw') + games('losing') > 0;
    final total = _int(an['games']);
    final unconfirmed = _int(an['unconfirmed']);
    const st = TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]);
    Widget num(String s, {bool bold = false}) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(s, maxLines: 1, softWrap: false, style: bold ? st.copyWith(fontWeight: FontWeight.w800) : st),
        );
    final rows = <Widget>[];
    for (final s in _situations) {
      final c = _map(by[s[0]]);
      final n = _int(c['games']);
      if (s[0] == 'unknown' ? n == 0 : !recorded) continue;
      final rate = n == 0 ? '-' : '${((_int(c['win']) + _int(c['pk_win'])) / n * 100).toStringAsFixed(1)}%';
      rows.add(Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.mute.withOpacity(0.18)))),
        child: _situationCells([
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(s[1], style: const TextStyle(fontSize: 12), maxLines: 1, softWrap: false),
          ),
          num(_gkNum(n)),
          num(_gkNum(c['win'])),
          num(_gkNum(c['lose'])),
          num(_gkNum(c['pk_win'])),
          num(_gkNum(c['pk_lose'])),
          num(rate, bold: true),
        ]),
      ));
    }
    return [
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
      const SizedBox(height: 2),
      Text(
        '교체가 적용된 끝난 경기 ${_gkNum(total)}${unconfirmed > 0 ? ' · 적용 확인 못 한 ${_gkNum(unconfirmed)}경기 제외' : ''}',
        style: TextStyle(fontSize: 11, color: tokens.mute),
      ),
      const SizedBox(height: 4),
      if (total == 0)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text('해당하는 경기가 없습니다.', style: TextStyle(fontSize: 12, color: tokens.mute)),
        )
      else
        ...rows,
    ];
  }

  // ── 교체 뒤 득점·실점 ──
  Widget _afterTiles(PanenkaTokens tokens, Map<String, dynamic> after) {
    final games = _int(after['games']);
    if (games == 0) {
      return Text('교체 순간의 점수가 기록된 경기가 아직 없습니다. (매크로 2.1.1부터 기록)',
          style: TextStyle(fontSize: 12, color: tokens.mute, height: 1.4));
    }
    Widget tile(String label, dynamic count) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(color: tokens.soft, borderRadius: BorderRadius.circular(10)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(label, maxLines: 1, softWrap: false, style: TextStyle(fontSize: 10.5, color: tokens.mute)),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('${_gkNum(count)} / ${_gkNum(games)}',
                      maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        tile('실점한 경기', after['conceded_games']),
        const SizedBox(width: 6),
        tile('득점한 경기', after['scored_games']),
        const SizedBox(width: 6),
        tile('골 없는 경기', after['quiet_games']),
      ],
    );
  }

  // 열 너비 비율: 구분 3 · 경기 2 · 승 2 · 승률 2 · 평균 실점 2
  Widget _cells(List<Widget> cells) => Row(
        children: [
          Expanded(flex: 3, child: cells[0]),
          for (var i = 1; i < cells.length; i++)
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Align(alignment: Alignment.centerRight, child: cells[i]),
              ),
            ),
        ],
      );

  Widget _headerRow(PanenkaTokens tokens) {
    final st = TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tokens.mute);
    return Container(
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.mute.withOpacity(0.35)))),
      child: _cells([
        Text('구분', style: st),
        for (final h in const ['경기', '승', '승률', '평균 실점'])
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(h, style: st, maxLines: 1, softWrap: false),
          ),
      ]),
    );
  }

  List<Widget> _group(PanenkaTokens tokens, String title, Map<String, dynamic> c,
      {List<String> labels = const ['GK 교체', '교체 없음']}) {
    return [
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
      const SizedBox(height: 2),
      Text(gkSubVerdictText(c), style: TextStyle(fontSize: 11, color: tokens.mute)),
      const SizedBox(height: 4),
      _dataRow(tokens, labels[0], Map<String, dynamic>.from(c['with_sub'] ?? {})),
      _dataRow(tokens, labels[1], Map<String, dynamic>.from(c['without_sub'] ?? {})),
    ];
  }

  Widget _dataRow(PanenkaTokens tokens, String label, Map<String, dynamic> b) {
    const st = TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]);
    Widget num(String s, {bool bold = false}) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(s, maxLines: 1, softWrap: false, style: bold ? st.copyWith(fontWeight: FontWeight.w800) : st),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.mute.withOpacity(0.18)))),
      child: _cells([
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(label, style: const TextStyle(fontSize: 12), maxLines: 1, softWrap: false),
        ),
        num(_gkNum(b['games'])),
        num(_gkNum(b['wins'])),
        num(_gkPct(b['win_rate']), bold: true),
        num(_gkAvg(b['avg_conceded'])),
      ]),
    );
  }
}
