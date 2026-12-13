import 'package:flutter/material.dart';
import '../providers/theme_provider.dart';

// 승부차기 골키퍼 교체 통계 카드 (2026-12-13) — 통계 탭, 시간대별 승률 아래
// 서버 /api/user/gk-sub-stats 응답을 그대로 받는다 (웹 대시보드 통계 탭 카드와 같은 내용).
// - 내 기록 / 전체 사용자: 매크로 기록 기준 (매크로가 교체를 신청하고 적용을 확인한 경기 + 경기 종료 때 보낸 결과)
// - 참고: 넥슨 경기 기록에서 교체 명단 골키퍼가 출전한 팀과 아닌 팀 (상대 팀·손 교체 포함)
// - 매크로 자동 교체 신청 기록 요약
// 표본이 모자라면(서버 기준 양쪽 30경기 미만) 유의 판정을 하지 않는다.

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

class GkSubStatsCard extends StatelessWidget {
  /// 서버 응답 전체 ({success, data} 또는 {success:false, error}). null = 불러오는 중
  final Map<String, dynamic>? response;

  const GkSubStatsCard({Key? key, required this.response}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    final resp = response;
    final data = (resp != null && resp['success'] == true && resp['data'] is Map)
        ? Map<String, dynamic>.from(resp['data'])
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('승부차기 골키퍼 교체', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text('감독모드 승부차기 경기 기준', style: TextStyle(fontSize: 11, color: tokens.mute)),
            const SizedBox(height: 12),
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
              _headerRow(tokens),
              ..._group(tokens, '내 기록', Map<String, dynamic>.from(data['mine'] ?? {})),
              ..._group(tokens, '전체 사용자', Map<String, dynamic>.from(data['all_users'] ?? {})),
              ..._group(tokens, '참고 · 넥슨 경기 기록 (상대 팀 포함)', Map<String, dynamic>.from(data['nexon'] ?? {}),
                  labels: const ['교체 GK 출전', '출전 없음']),
              const SizedBox(height: 10),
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
