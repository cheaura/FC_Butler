// 상태 탭 계정 카드의 화면 조각 (2026-12-23)
//
// 매크로 미니모드와 같은 내용을 앱 색상 규칙(PanenkaTokens)으로 그린다.
//  - 등급 판: 등급 고유색(프리셋과 무관 — 티어 로고처럼 고정). 챔피언스 아래 등급은 순위가 없어 랭킹 점수만 그린다.
//  - 경기 판: 경기 중 띠 배경 + 강조색(시간·점수). 아래에 경기 흐름 줄(0~120분, 골·예정된 매크로 동작·현재 위치).
//  - 전적: 승률 크게 + 승·무·패 비율 막대 + 골 / 승차 / GK 교체 줄.
//  - 최근 경기: 승은 위, 무는 가운데, 패는 아래로 찍는 흐름 줄(맨 오른쪽이 최근, 밀어서 이전 경기).
// 득·실 색(파랑/주황)과 온라인 점은 기존 규칙대로 프리셋과 무관하게 고정이다.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../providers/theme_provider.dart';

/// 숫자 전용 글꼴 (폭이 좁은 숫자 — 매크로 미니모드와 같은 글꼴, pubspec fonts)
const String kStatusNumFont = 'BarlowCondensed';

const Color _drawFill = Color(0xFF8B87A0); // 무 채움색 (프리셋 무관 중립 회색 — 기존 값)

Color _drawInk(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF8B87A0) : const Color(0xFF6E6884);

/// 숫자만 뽑아 쉼표를 넣는다. 숫자가 없으면 빈 글자.
String statusNum(dynamic value) {
  final digits = (value?.toString() ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  final n = int.tryParse(digits);
  if (n == null) return '';
  return n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}

int statusInt(dynamic value) => int.tryParse('${value ?? 0}') ?? 0;

/// 점수와 순위가 따로 갱신될 수 있어 화면에 표시할 값과 같은 항목만 사용한다.
int? statusRankDelta(Map<String, dynamic>? view, String field, String value) {
  if (view == null || view['placement'] == true) return null;
  if (field == 'rank' && view['show_rank'] != true) return null;
  final after = view['${field}_after'];
  final delta = view['${field}_delta'];
  if (after is! int || after <= 0 || delta is! int) return null;
  return after == int.tryParse(statusNum(value).replaceAll(',', '')) ? delta : null;
}

/// 등급 이름 → 등급 색 열쇠 (매크로 mini_tier_key와 같은 순서: 슈퍼챔피언스를 챔피언스보다 먼저 본다)
String statusTierKey(String tierText) {
  final clean = tierText.replaceAll(' ', '');
  for (final key in const ['슈퍼챔피언스', '챔피언스', '마스터', '월드클래스', '프로', '챌린저']) {
    if (clean.contains(key)) return key;
  }
  return '기타';
}

/// 순위 글자: 숫자면 쉼표를 넣고, 숫자가 아니면(예: 순위권이탈) 그대로, 없으면('-') 빈 글자.
String statusRankText(dynamic rank) {
  final text = rank?.toString() ?? '';
  final number = statusNum(text);
  if (number.isNotEmpty) return number;
  return text == '-' ? '' : text;
}

/// 순위 칸을 그릴지. 챔피언스·슈퍼챔피언스 아래 등급은 게임에 순위가 없어 랭킹 점수만 보인다(매크로 미니모드와 같은 규칙).
/// 새 매크로는 화면 값(live_view.show_rank)을 그대로 따르고, 없으면 같은 규칙으로 계산한다.
bool statusShowRank(String tier, dynamic rank, Map<String, dynamic>? view) {
  if (view != null && view['show_rank'] is bool) return view['show_rank'] as bool;
  final key = statusTierKey(tier);
  return statusRankText(rank).isNotEmpty || tier.isEmpty || tier == '-' || key == '챔피언스' || key == '슈퍼챔피언스';
}

/// 등급 판 색: 위·가운데·아래·글자 (매크로 등급 색과 같은 값)
const Map<String, List<Color>> _tierColors = {
  '슈퍼챔피언스': [Color(0xFF1C1812), Color(0xFF16130F), Color(0xFF0C0C0B), Color(0xFFF5E5AD)],
  '챔피언스': [Color(0xFF54295B), Color(0xFF472250), Color(0xFF31173C), Color(0xFFF2DEF0)],
  '마스터': [Color(0xFF127040), Color(0xFF0E5E35), Color(0xFF093D21), Color(0xFF8CF0B4)],
  '월드클래스': [Color(0xFF38296E), Color(0xFF2E225F), Color(0xFF1E1745), Color(0xFFD8D2F5)],
  '프로': [Color(0xFF86571A), Color(0xFF714815), Color(0xFF4A2E0C), Color(0xFFF7DB80)],
  '챌린저': [Color(0xFF1E736D), Color(0xFF19605B), Color(0xFF123F3B), Color(0xFFC9F5EA)],
  '기타': [Color(0xFF243C3D), Color(0xFF1E3334), Color(0xFF142425), Color(0xFFFCFCF7)],
};

/// 등급 이름 앞에 로고를 붙이는 등급 (감독모드 로고 — 전적 목록이 쓰는 것과 같은 넥슨 그림)
const Map<String, String> _tierLogoUrls = {
  '슈퍼챔피언스': 'https://ssl.nexon.com/s2/game/fo4/obt/rank/large/update_2026/ico_rank0_m.png',
  '챔피언스': 'https://ssl.nexon.com/s2/game/fo4/obt/rank/large/update_2026/ico_rank1_m.png',
};

TextStyle _numStyle(double size, Color color, {FontWeight weight = FontWeight.w600, double height = 1.0}) => TextStyle(
      fontFamily: kStatusNumFont,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: 0.3,
      color: color,
    );

/// 작은 ⟳ 버튼 (최고 점수·전적·FC 초기화)
Widget _resetButton(VoidCallback onTap, Color color) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(width: 30, height: 30, child: Icon(Icons.refresh, size: 16, color: color)),
    );

// ─────────────────────────────────────────────────────────── 등급 판
class StatusTierSlab extends StatelessWidget {
  final String tier; // 등급 이름 ('-'면 아직 모름)
  final String score; // 랭킹 점수(쉼표 포함) — 비면 '-'
  final String rank; // 순위(쉼표 포함) — 비면 '-'
  final bool showRank; // 챔피언스 아래 등급은 순위가 없어 false
  final int? scoreDelta;
  final int? rankDelta;
  final String highestScore;
  final String highestScoreTime;
  final String protection; // '보호날' 등, 없으면 ''
  final VoidCallback? onResetHighest;

  /// 챔피언스 아래 등급: 매크로가 대기실 화면에서 잘라 올린 그림(위 = 10경기 전적 칸, 아래 = 승급 점수 막대)의 주소. 없으면 빈 목록.
  final List<String> recordUrls;
  final List<Size> recordSizes; // 그 그림들의 원본 크기 — 받기 전에 자리를 잡는 데 쓴다
  final Map<String, String> recordHeaders; // 그림을 받을 때 붙이는 로그인 정보

  const StatusTierSlab({
    super.key,
    required this.tier,
    required this.score,
    required this.rank,
    required this.showRank,
    this.scoreDelta,
    this.rankDelta,
    required this.highestScore,
    required this.highestScoreTime,
    required this.protection,
    this.onResetHighest,
    this.recordUrls = const [],
    this.recordSizes = const [],
    this.recordHeaders = const {},
  });

  /// 대기실 캡처 그림을 그릴 크기. 가로세로 비율은 지키고 원본보다 키우지 않는다(매크로 미니모드와 같은 규칙).
  /// 아래 그림(납작한 승급 점수 막대)은 폭 [maxWidth]까지 쓰고, 위 그림(10경기 전적 칸)은 남은 높이를 쓴다.
  static List<Size> recordDrawSizes(List<Size> sources, double maxWidth, double height) {
    const gap = 6.0;
    double scaleOf(Size s, double w, double h) => math.min(1.0, math.min(w / s.width, h / s.height));
    if (sources.isEmpty) return const [];
    if (sources.length == 1) {
      final k = scaleOf(sources[0], maxWidth, height);
      return [sources[0] * k];
    }
    final upper = sources[0], lower = sources[1];
    final lowK = scaleOf(lower, maxWidth, (height - gap) / 2);
    final upK = scaleOf(upper, maxWidth, height - gap - lower.height * lowK);
    return [upper * upK, lower * lowK];
  }

  @override
  Widget build(BuildContext context) {
    final key = statusTierKey(tier);
    final colors = _tierColors[key]!;
    final ink = colors[3];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final logoUrl = _tierLogoUrls[key];
    final tierText = tier.isEmpty ? '-' : tier;

    final hasDelta = scoreDelta != null || (showRank && rankDelta != null);

    Widget change(int delta, String unit) {
      final color = delta > 0
          ? const Color(0xFF74FFB2)
          : delta < 0 ? const Color(0xFFFFABA7) : const Color(0xFFD1D1DB);
      final arrow = delta > 0 ? '▲' : delta < 0 ? '▼' : '';
      final text = '${statusNum(delta.abs())}$unit';
      return Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(color: Colors.black.withOpacity(0.28), borderRadius: BorderRadius.circular(6)),
        child: Text('$arrow$text', maxLines: 1,
            semanticsLabel: delta == 0 ? '직전 경기 변동 없음' : '직전 경기 $text ${delta > 0 ? "상승" : "하락"}',
            style: TextStyle(color: color, fontSize: 13, height: 1.1, fontWeight: FontWeight.w700)),
      );
    }

    Widget stat(String label, String value, String unit, int? delta) {
      final numeric = RegExp(r'^[0-9]').hasMatch(value);
      return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.0, color: ink.withOpacity(0.86))),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  if (value.isEmpty || numeric)
                    Text(value.isEmpty ? '-' : value, style: _numStyle(44, Colors.white, height: 0.95))
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(value,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.3, color: Colors.white)),
                    ),
                  if (numeric) ...[
                    const SizedBox(width: 2),
                    Text(unit,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.0, color: Colors.white)),
                  ],
                ],
              ),
              if (numeric && delta != null) change(delta, unit),
            ],
      );
    }

    final records = recordUrls.isNotEmpty && recordUrls.length == recordSizes.length;

    final Widget? tierLogo = logoUrl == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Image.network(logoUrl,
                width: 30, height: 30, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          );
    final tierStyle = TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.3, color: ink);
    final Widget? protectionBadge = protection.isEmpty
        ? null
        : Container(
            padding: const EdgeInsets.fromLTRB(7, 4, 9, 4),
            decoration: BoxDecoration(color: Colors.black.withOpacity(0.26), borderRadius: BorderRadius.circular(999)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(protection == '보호날' ? Icons.shield_outlined : Icons.warning_amber_rounded,
                    size: 13, color: Colors.white),
                const SizedBox(width: 4),
                Text(protection,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.0, color: Colors.white)),
              ],
            ),
          );

    // 그림이 있을 때는 등급 이름 자리가 좁다 — 이름을 줄임표로 자르지 않고 글자를 줄여 다 보이게 하고, 보호날 표시는 이름 아래 줄로 내린다
    final Widget tierRow = Padding(
      padding: const EdgeInsets.only(right: 6),
      child: records
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (tierLogo != null) tierLogo,
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(tierText, maxLines: 1, style: tierStyle),
                      ),
                    ),
                  ],
                ),
                if (protectionBadge != null) ...[const SizedBox(height: 5), protectionBadge],
              ],
            )
          : Row(
              children: [
                if (tierLogo != null) tierLogo,
                Expanded(child: Text(tierText, maxLines: 1, overflow: TextOverflow.ellipsis, style: tierStyle)),
                if (protectionBadge != null) ...[const SizedBox(width: 8), protectionBadge],
              ],
            ),
    );

    final Widget scoreRow = Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: hasDelta ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                    children: [
                      stat('랭킹 점수', score, '점', scoreDelta),
                      if (showRank) ...[const SizedBox(width: 22), stat('순위', rank, '위', rankDelta)],
                    ],
                  ),
                ),
              );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withOpacity(0.35) : const Color(0xFF14161C).withOpacity(0.10),
            blurRadius: isDark ? 18 : 14,
            offset: Offset(0, isDark ? 6 : 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _SlabPainter(colors[0], colors[1], colors[2]),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (records)
                // 챔피언스 아래 등급: 오른쪽 끝에 맞춰 위 = 10경기 전적 칸, 아래 = 승급 점수 막대.
                // 두 그림의 폭이 달라 등급 이름은 위 그림 옆, 랭킹 점수는 아래 그림 옆에 선다(매크로 미니모드와 같은 배치).
                LayoutBuilder(builder: (context, box) {
                  // 보호날 표시가 이름 아래 줄로 내려오면 그만큼 높이를 더 쓴다
                  // 두 캡처의 원래 크기를 유지하고 증감 줄만큼 높이를 확보한다.
                  final areaHeight = (protection.isEmpty ? 104.0 : 116.0) + (hasDelta ? 27.0 : 0.0);
                  final inner = box.maxWidth - 6;
                  final sizes = recordDrawSizes(recordSizes, math.min(190.0, inner * 0.56), 104.0); // 그림 크기는 보호날 표시와 무관하게 같다
                  final used = sizes.fold<double>(0, (sum, s) => sum + s.height) + 6.0 * (sizes.length - 1);
                  return SizedBox(
                    height: areaHeight,
                    child: Stack(
                      children: [
                        Positioned(left: 0, top: 0, right: sizes.first.width + 10, child: tierRow),
                        Positioned(left: 0, bottom: 0, right: sizes.last.width + 10, child: scoreRow),
                        Positioned(
                          right: 6,
                          top: (areaHeight - used) / 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < sizes.length; i++) ...[
                                if (i > 0) const SizedBox(height: 6),
                                _recordImage(recordUrls[i], sizes[i]),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                })
              else ...[
                tierRow,
                const SizedBox(height: 14),
                scoreRow,
              ],
              const SizedBox(height: 12),
              Container(height: 1, margin: const EdgeInsets.only(right: 6), color: Colors.white.withOpacity(0.14)),
              SizedBox(
                height: 34,
                child: Row(
                  children: [
                    Text('최고 점수', style: TextStyle(fontSize: 12, height: 1.0, color: ink.withOpacity(0.8))),
                    const SizedBox(width: 7),
                    Text(highestScore.isEmpty || highestScore == '0' ? '-' : highestScore,
                        style: _numStyle(18, Colors.white)),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(highestScoreTime,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, height: 1.0, color: ink.withOpacity(0.7))),
                    ),
                    if (onResetHighest != null) _resetButton(onResetHighest!, ink) else const SizedBox(width: 6),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 대기실 캡처 그림 한 장: 둥근 모서리 + 옅은 테두리. 새 그림을 받는 동안에는 앞의 그림을 그대로 둔다.
  Widget _recordImage(String url, Size size) {
    return Container(
      width: size.width,
      height: size.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), color: Colors.black.withOpacity(0.18)),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: Colors.white.withOpacity(0.20), width: 1),
      ),
      child: Image.network(
        url,
        headers: recordHeaders,
        width: size.width,
        height: size.height,
        fit: BoxFit.fill,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}

class _SlabPainter extends CustomPainter {
  final Color top, mid, bottom;
  const _SlabPainter(this.top, this.mid, this.bottom);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, mid, bottom],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );
    // 사선 무늬 (흰색 4%, 8.5px 띠가 17px 간격)
    canvas.save();
    canvas.clipRect(rect);
    canvas.rotate(math.pi / 4);
    final stripe = Paint()..color = Colors.white.withOpacity(0.04);
    final reach = size.width + size.height;
    for (double x = 0; x < reach * 1.5; x += 17) {
      canvas.drawRect(Rect.fromLTWH(x, -reach, 8.5, reach * 2), stripe);
    }
    canvas.restore();
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.5), const Radius.circular(18)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withOpacity(0.13),
    );
  }

  @override
  bool shouldRepaint(_SlabPainter old) => old.top != top || old.mid != mid || old.bottom != bottom;
}

// ─────────────────────────────────────────────────────────── 경기 판
class StatusMatchPanel extends StatelessWidget {
  final String phase; // 전반 | 후반 | 연장 전반 | 연장 후반 | 승부차기 | ''
  final String clock; // 'MM:SS' 또는 ''
  final double minute;
  final String myName;
  final String oppName;
  final String myIcon; // 팀컬러 그림 주소 (없으면 '')
  final String oppIcon;
  final String? oppNameImage; // 글자로 읽은 이름이 없을 때 쓰는 상대 감독명 그림(base64, 옛 매크로)
  final String myRankScore; // '4,208' (없으면 '')
  final String oppRankScore;
  final int myScore;
  final int oppScore;
  final List<List<String>> myScorers; // [이름, "23',58'"]
  final List<List<String>> oppScorers;
  final List<double> myGoalMinutes;
  final List<double> oppGoalMinutes;
  final List<MapEntry<double, String>> events; // 예정된 매크로 동작 (분, 이름)

  const StatusMatchPanel({
    super.key,
    required this.phase,
    required this.clock,
    required this.minute,
    required this.myName,
    required this.oppName,
    this.myIcon = '',
    this.oppIcon = '',
    this.oppNameImage,
    this.myRankScore = '',
    this.oppRankScore = '',
    required this.myScore,
    required this.oppScore,
    this.myScorers = const [],
    this.oppScorers = const [],
    this.myGoalMinutes = const [],
    this.oppGoalMinutes = const [],
    this.events = const [],
  });

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    final accent = tokens.accentInk;

    Widget icon(String url) => url.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(right: 7),
            child: Image.network(url,
                width: 19, height: 19, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          );

    Widget nameRow(String name, String iconUrl, {String? image}) {
      Widget label;
      if (name.isNotEmpty) {
        label = Text(name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.2, color: tokens.ink));
      } else if (image != null && image.isNotEmpty) {
        label = _nameImage(image);
      } else {
        label = const SizedBox.shrink();
      }
      return SizedBox(
        height: 22,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [icon(iconUrl), Flexible(child: label)],
        ),
      );
    }

    Widget rankLine(String value) => SizedBox(
          height: 12,
          child: Text(value.isEmpty ? '' : '$value점',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, height: 1.0, color: tokens.mute)),
        );

    Widget digit(int value) => SizedBox(
          height: 62,
          child: FittedBox(fit: BoxFit.scaleDown, child: Text('$value', style: _numStyle(72, accent, height: 0.9))),
        );

    Widget scorerList(List<List<String>> rows, bool mine) {
      if (rows.isEmpty) return const SizedBox.shrink();
      final mark = Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: mine ? accent : null,
          border: mine ? null : Border.all(color: tokens.ink, width: 2),
        ),
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in rows.take(4))
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  mark,
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text('${row.isNotEmpty ? row[0] : ''} ${row.length > 1 ? row[1] : ''}'.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, height: 1.28, color: tokens.ink)),
                  ),
                ],
              ),
            ),
          if (rows.length > 4)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('외 ${rows.length - 4}명', style: TextStyle(fontSize: 12, color: tokens.mute)),
            ),
        ],
      );
    }

    Widget side(String name, String iconUrl, String rankScore, int score, List<List<String>> scorers, bool mine,
            {String? image}) =>
        Expanded(
          child: Column(
            children: [
              nameRow(name, iconUrl, image: image),
              const SizedBox(height: 7),
              rankLine(rankScore),
              const SizedBox(height: 7),
              digit(score),
              const SizedBox(height: 4),
              scorerList(scorers, mine),
            ],
          ),
        );

    final colonDot = Container(
        width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withOpacity(0.55)));

    return Container(
      decoration: BoxDecoration(color: tokens.liveBg, borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: accent)),
              const SizedBox(width: 7),
              if (phase.isNotEmpty)
                Text(phase, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.0, color: accent)),
              if (phase.isNotEmpty && clock.isNotEmpty) const SizedBox(width: 7),
              if (clock.isNotEmpty) Text(clock, style: _numStyle(20, accent).copyWith(letterSpacing: 0.6)),
              if (phase.isEmpty && clock.isEmpty)
                Text('경기 중', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.0, color: accent)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              side(myName, myIcon, myRankScore, myScore, myScorers, true),
              SizedBox(
                width: 28,
                child: Column(
                  children: [
                    const SizedBox(height: 22 + 7 + 12 + 7),
                    SizedBox(
                      height: 62,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [colonDot, const SizedBox(height: 12), colonDot],
                      ),
                    ),
                  ],
                ),
              ),
              side(oppName, oppIcon, oppRankScore, oppScore, oppScorers, false, image: oppNameImage),
            ],
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(
              height: 62,
              width: double.infinity,
              child: CustomPaint(
                painter: _FlowPainter(
                  now: minute,
                  myGoals: myGoalMinutes,
                  oppGoals: oppGoalMinutes,
                  events: events,
                  accent: accent,
                  ink: tokens.ink,
                  mute: tokens.mute,
                  line: tokens.lineStrong,
                  knock: tokens.liveBg,
                  labelFamily: DefaultTextStyle.of(context).style.fontFamily,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _nameImage(String base64Png) {
    try {
      return Image.memory(base64Decode(base64Png),
          height: 16,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => const SizedBox.shrink());
    } catch (_) {
      return const SizedBox.shrink();
    }
  }
}

/// 경기 흐름 줄: 0~120분, 내 골(채운 원)·상대 골(빈 원)·예정된 매크로 동작·현재 위치
class _FlowPainter extends CustomPainter {
  final double now;
  final List<double> myGoals;
  final List<double> oppGoals;
  final List<MapEntry<double, String>> events;
  final Color accent, ink, mute, line, knock;
  final String? labelFamily; // 한글 글자에 쓸 글꼴(앱 기본 글꼴)

  const _FlowPainter({
    required this.now,
    required this.myGoals,
    required this.oppGoals,
    required this.events,
    required this.accent,
    required this.ink,
    required this.mute,
    required this.line,
    required this.knock,
    this.labelFamily,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    double x(double minute) => minute.clamp(0, 120) / 120 * w;
    const double y = 31; // 줄의 세로 가운데
    final base = Paint()
      ..color = line
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, y), Offset(x(90), y), base);
    for (double dx = x(90); dx < w; dx += 8) {
      canvas.drawLine(Offset(dx, y), Offset(math.min(dx + 4, w), y), base..strokeCap = StrokeCap.butt);
    }
    if (now > 0) {
      canvas.drawLine(
          Offset(0, y),
          Offset(x(now), y),
          Paint()
            ..color = accent
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round);
    }
    final tick = Paint()
      ..color = line
      ..strokeWidth = 1;
    void label(String text, double left, double top, {double size = 13, bool number = true, int align = 0}) {
      final painter = TextPainter(
        text: TextSpan(
            text: text,
            style: number
                ? _numStyle(size, mute, weight: FontWeight.w500).copyWith(letterSpacing: 0.4)
                : TextStyle(fontFamily: labelFamily, fontSize: size, fontWeight: FontWeight.w500, height: 1.0, color: mute)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      double dx = left;
      if (align == 0) dx = left - painter.width / 2;
      if (align == 1) dx = left - painter.width;
      painter.paint(canvas, Offset(dx.clamp(0.0, math.max(0.0, w - painter.width)), top));
    }

    for (final minute in const [45.0, 90.0]) {
      canvas.drawLine(Offset(x(minute), y - 6), Offset(x(minute), y + 6), tick);
    }
    label('0', 0, 45, align: -1);
    label('45', x(45), 45);
    label('90', x(90), 45);
    label('120', w, 45, align: 1);
    // 예정된 동작 이름: 가까이 붙은 이름끼리 겹치지 않게 옆으로 민다(좁은 화면)
    final sorted = [...events]..sort((a, b) => a.key.compareTo(b.key));
    final painters = <TextPainter>[];
    final lefts = <double>[];
    for (final event in sorted) {
      final painter = TextPainter(
        text: TextSpan(
            text: event.value,
            style: TextStyle(fontFamily: labelFamily, fontSize: 11, fontWeight: FontWeight.w500, height: 1.0, color: mute)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      painters.add(painter);
      lefts.add((x(event.key) - painter.width / 2).clamp(0.0, math.max(0.0, w - painter.width)));
    }
    const double gap = 6;
    for (int i = 1; i < lefts.length; i++) {
      lefts[i] = math.max(lefts[i], lefts[i - 1] + painters[i - 1].width + gap);
    }
    for (int i = lefts.length - 1; i >= 0; i--) {
      final limit = i == lefts.length - 1 ? w - painters[i].width : lefts[i + 1] - gap - painters[i].width;
      lefts[i] = math.max(0.0, math.min(lefts[i], limit));
    }
    for (int i = 0; i < sorted.length; i++) {
      final ex = x(sorted[i].key);
      painters[i].paint(canvas, Offset(lefts[i], 3));
      canvas.drawLine(Offset(ex, 17), Offset(ex, 29), tick);
    }
    final knockPaint = Paint()..color = knock;
    for (final minute in oppGoals) {
      final c = Offset(x(minute), y);
      canvas.drawCircle(c, 9, knockPaint);
      canvas.drawCircle(
          c,
          5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = ink);
    }
    for (final minute in myGoals) {
      final c = Offset(x(minute), y);
      canvas.drawCircle(c, 9, knockPaint);
      canvas.drawCircle(c, 6, Paint()..color = accent);
    }
    if (now > 0) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x(now) - 1, y - 12, 2, 24), const Radius.circular(1)), Paint()..color = ink);
    }
  }

  @override
  bool shouldRepaint(_FlowPainter old) =>
      old.now != now ||
      old.accent != accent ||
      old.ink != ink ||
      old.knock != knock ||
      old.myGoals.join(',') != myGoals.join(',') ||
      old.oppGoals.join(',') != oppGoals.join(',') ||
      old.events.map((e) => '${e.key}${e.value}').join() != events.map((e) => '${e.key}${e.value}').join();
}

// ─────────────────────────────────────────────────────────── 경기가 아닐 때의 상태 판
/// 상태 판의 정보 한 줄 (매크로 미니모드의 정보 줄과 같은 값)
class StatusInfoRow {
  final String label;
  final String text;
  final String score; // '3 : 1'
  final String result; // 승 | 무 | 패
  final String trail;
  const StatusInfoRow(this.label, {this.text = '', this.score = '', this.result = '', this.trail = ''});

  factory StatusInfoRow.fromJson(Map<dynamic, dynamic> json) => StatusInfoRow(
        '${json['label'] ?? ''}',
        text: '${json['text'] ?? ''}',
        score: '${json['score'] ?? ''}',
        result: '${json['result'] ?? ''}',
        trail: '${json['trail'] ?? ''}',
      );
}

class StatusStatePanel extends StatelessWidget {
  final String title; // 매칭 대기 중 | 경기 준비 중 | 일시정지 | 정지됨 | 게임 다시 켜는 중 | …
  final String sub;
  final List<StatusInfoRow> rows;
  final bool running; // 실행 중이면 제목을 강조색으로

  const StatusStatePanel({super.key, required this.title, this.sub = '', this.rows = const [], this.running = false});

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    Color resultColor(String result) =>
        result == '승' ? tokens.winInk : result == '패' ? tokens.loseInk : _drawInk(context);

    Widget rowLine(StatusInfoRow row) => Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Row(
            children: [
              Text(row.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.2, color: tokens.mute)),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (row.text.isNotEmpty)
                      Flexible(
                        child: Text(row.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.2, color: tokens.ink)),
                      ),
                    if (row.score.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(row.score, style: _numStyle(17, tokens.ink)),
                    ],
                    if (row.result.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(row.result,
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700, height: 1.2, color: resultColor(row.result))),
                    ],
                    if (row.trail.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(row.trail, style: TextStyle(fontSize: 12, height: 1.2, color: tokens.mute)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: tokens.soft, borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: running ? tokens.accentInk : _drawInk(context))),
          if (sub.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(sub, style: TextStyle(fontSize: 12, height: 1.3, color: tokens.mute)),
            ),
          for (final row in rows) rowLine(row),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── 계정 값 → 경기 판·상태 판
/// 경기 판 또는 상태 판 (보여 줄 것이 없으면 빈 목록).
/// 새 매크로는 미니모드와 같은 값(live_view)으로, 옛 매크로는 예전 값(시간·점수·상대 감독명 그림)으로 그린다.
List<Widget> statusLiveSection(Map<String, dynamic> account, Map<String, dynamic>? view, bool isOnline) {
  if (!isOnline) return const [];
  final ingameTime = account['ingame_time'] as String?;
  final clockOk = ingameTime != null && RegExp(r'^\d{1,3}:\d{2}$').hasMatch(ingameTime);
  final isMatching = ingameTime == '매칭대기중';
  final isPenalty = ingameTime == '승부차기중';
  double minuteOf(String clock) {
    final parts = clock.split(':');
    return (int.tryParse(parts[0]) ?? 0) + (int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0) / 60.0;
  }

  List<List<String>> scorers(dynamic raw) => raw is List
      ? raw.whereType<List>().map((e) => e.map((v) => '$v').toList()).toList()
      : const <List<String>>[];
  List<double> minutes(dynamic raw) =>
      raw is List ? raw.whereType<num>().map((e) => e.toDouble()).toList() : const <double>[];

  final myRankScore = view?['placement'] == true ? '' : statusNum(account['score']);
  Widget? panel;
  if (view != null) {
    if (view['in_match'] == true) {
      String phase = '${view['phase'] ?? ''}';
      String clock = '${view['clock'] ?? ''}';
      double minute = view['minute'] is num ? (view['minute'] as num).toDouble() : 0;
      if (isPenalty || phase == '승부차기') {
        phase = '승부차기';
        clock = '';
        minute = 120;
      } else if (clockOk) {
        clock = ingameTime; // 상태 값의 시간이 화면 값보다 늦게 올 일이 없다(같은 전송에 실려 온다)
        minute = minuteOf(ingameTime);
      }
      final events = view['events'] is List
          ? (view['events'] as List)
              .whereType<List>()
              .where((e) => e.length >= 2 && e[0] is num)
              .map((e) => MapEntry((e[0] as num).toDouble(), '${e[1]}'))
              .toList()
          : const <MapEntry<double, String>>[];
      panel = StatusMatchPanel(
        phase: phase,
        clock: clock,
        minute: minute,
        myName: '${view['my_name'] ?? ''}'.isNotEmpty ? '${view['my_name']}' : '${account['username'] ?? ''}',
        oppName: '${view['opp_name'] ?? ''}',
        myIcon: '${view['my_icon'] ?? ''}',
        oppIcon: '${view['opp_icon'] ?? ''}',
        myRankScore: myRankScore,
        oppRankScore: '${view['opp_rank_score'] ?? ''}',
        myScore: account['ingame_my_score'] is num ? (account['ingame_my_score'] as num).toInt() : statusInt(view['my_score']),
        oppScore: account['ingame_opp_score'] is num ? (account['ingame_opp_score'] as num).toInt() : statusInt(view['opp_score']),
        myScorers: scorers(view['my_scorers']),
        oppScorers: scorers(view['opp_scorers']),
        myGoalMinutes: minutes(view['my_goal_minutes']),
        oppGoalMinutes: minutes(view['opp_goal_minutes']),
        events: events,
      );
    } else {
      final title = '${view['title'] ?? ''}';
      if (title.isNotEmpty) {
        panel = StatusStatePanel(
          title: title,
          sub: '${view['sub'] ?? ''}',
          rows: view['rows'] is List
              ? (view['rows'] as List).whereType<Map>().map((e) => StatusInfoRow.fromJson(e)).toList()
              : const [],
          running: view['dot'] == 'run',
        );
      }
    }
  } else if (clockOk || isPenalty) {
    panel = StatusMatchPanel(
      phase: isPenalty ? '승부차기' : '',
      clock: isPenalty ? '' : ingameTime!,
      minute: isPenalty ? 120 : minuteOf(ingameTime!),
      myName: '${account['username'] ?? ''}',
      oppName: '',
      oppNameImage: account['opponent_manager_img'] as String?,
      myRankScore: myRankScore,
      oppRankScore: statusNum(account['opponent_score']),
      myScore: statusInt(account['ingame_my_score']),
      oppScore: statusInt(account['ingame_opp_score']),
    );
  } else if (isMatching) {
    panel = const StatusStatePanel(title: '매칭 대기 중', running: true);
  } else if (account['opponent_manager_img'] != null && statusNum(account['opponent_score']).isNotEmpty) {
    panel = StatusStatePanel(
      title: '경기 준비 중',
      rows: [StatusInfoRow('상대 랭킹 점수', text: '${statusNum(account['opponent_score'])}점')],
      running: true,
    );
  }
  return panel == null ? const [] : [panel, const SizedBox(height: 12)];
}

// ─────────────────────────────────────────────────────────── 전적
class StatusRecordBlock extends StatelessWidget {
  final int wins, draws, losses;
  final int goalsFor, goalsAgainst;
  final int pkWin, pkLose;
  final int pkSubWin, pkSubLose; // 승차 승·패 가운데 골키퍼를 교체한 경기
  final VoidCallback? onReset;

  const StatusRecordBlock({
    super.key,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.pkWin,
    required this.pkLose,
    required this.pkSubWin,
    required this.pkSubLose,
    this.onReset,
  });

  static String _rate(int won, int total) => total > 0 ? (won / total * 100).toStringAsFixed(1) : '0.0';

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goalFor = isDark ? const Color(0xFF7FB2F0) : const Color(0xFF2F6FB0);
    final goalAgainst = isDark ? const Color(0xFFE8A46F) : const Color(0xFFB3612F);
    final total = wins + draws + losses;
    final labelStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.0, color: tokens.mute);
    final diff = goalsFor - goalsAgainst;

    Widget count(String label, int value, Color color) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(statusNum(value).isEmpty ? '0' : statusNum(value), style: _numStyle(24, color)),
            const SizedBox(width: 3),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.0, color: color)),
          ],
        );

    Widget rate(String label, String value, double numSize, double unitSize) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(value, style: _numStyle(numSize, tokens.ink, height: 0.95)),
                const SizedBox(width: 1),
                Text('%', style: TextStyle(fontSize: unitSize, fontWeight: FontWeight.w700, height: 1.0, color: tokens.ink)),
              ],
            ),
          ],
        );

    Widget small(String label, String value, Color color) => Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(label, style: TextStyle(fontSize: 12, height: 1.0, color: tokens.mute)),
              const SizedBox(width: 5),
              Text(value, style: _numStyle(19, color)),
            ],
          ),
        );

    Widget line(String head, List<Widget> items) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [SizedBox(width: 60, child: Text(head, style: labelStyle)), ...items],
          ),
        );

    Widget bar(int flex, Color color) => flex <= 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: flex,
            child: Container(
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
            ),
          );

    return Container(
      decoration: BoxDecoration(color: tokens.soft, borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 34,
            child: Row(
              children: [
                Text('전적', style: labelStyle),
                const Spacer(),
                if (onReset != null) Transform.translate(offset: const Offset(8, 0), child: _resetButton(onReset!, tokens.mute)),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        rate('승률', _rate(wins, total), 40, 15),
                        const SizedBox(width: 14),
                        rate('무 제외', _rate(wins, wins + losses), 24, 12),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        count('승', wins, tokens.winInk),
                        const SizedBox(width: 10),
                        count('무', draws, _drawInk(context)),
                        const SizedBox(width: 10),
                        count('패', losses, tokens.loseInk),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (total > 0)
            Row(children: [bar(wins, tokens.win), bar(draws, _drawFill), bar(losses, tokens.lose)])
          else
            Container(height: 8, decoration: BoxDecoration(color: tokens.line, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 14),
          Container(height: 1, color: tokens.line),
          const SizedBox(height: 13),
          line('골', [
            small('득', statusNum(goalsFor).isEmpty ? '0' : statusNum(goalsFor), goalFor),
            small('실', statusNum(goalsAgainst).isEmpty ? '0' : statusNum(goalsAgainst), goalAgainst),
            small('득실', '${diff > 0 ? '+' : diff < 0 ? '-' : ''}${statusNum(diff.abs()).isEmpty ? '0' : statusNum(diff.abs())}',
                tokens.ink),
          ]),
          const SizedBox(height: 11),
          line('승차', [
            small('승', '$pkWin', tokens.winInk),
            small('패', '$pkLose', tokens.loseInk),
            small('승률', pkWin + pkLose > 0 ? '${_rate(pkWin, pkWin + pkLose)}%' : '-', tokens.ink),
          ]),
          const SizedBox(height: 11),
          line('GK 교체', [
            small('승', '$pkSubWin', tokens.winInk),
            small('패', '$pkSubLose', tokens.loseInk),
            small('승률', pkSubWin + pkSubLose > 0 ? '${_rate(pkSubWin, pkSubWin + pkSubLose)}%' : '-', tokens.ink),
          ]),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── 최근 경기 흐름
/// 최근 경기: 승은 위, 무는 가운데, 패는 아래. 맨 오른쪽이 최근이고 밀면 이전 경기가 나온다.
/// results: 'WIN' | 'DRAW' | 'LOSE', 오래된 것부터.
class StatusFormStrip extends StatefulWidget {
  final List<String> results;
  const StatusFormStrip({super.key, required this.results});

  @override
  State<StatusFormStrip> createState() => _StatusFormStripState();
}

class _StatusFormStripState extends State<StatusFormStrip> {
  static const int _visible = 20;
  static const double _edge = 5; // 맨 끝 경기의 고리가 잘리지 않게 두는 양옆 여백
  final ScrollController _controller = ScrollController();
  int _left = 0; // 지금 보이는 맨 왼쪽 경기의 순번 (0 = 가장 오래된 경기)
  double _extent = 14;
  bool _placed = false;

  int get _maxLeft => math.max(0, widget.results.length - _visible);

  @override
  void initState() {
    super.initState();
    _left = _maxLeft;
    _controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(StatusFormStrip old) {
    super.didUpdateWidget(old);
    if (old.results.length != widget.results.length) {
      // 경기가 늘면: 최근을 보고 있었으면 계속 최근을, 이전 경기를 보고 있었으면 그 자리를 지킨다
      final wasLatest = _left >= math.max(0, old.results.length - _visible);
      _left = wasLatest ? _maxLeft : _left.clamp(0, _maxLeft);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) {
          _controller.jumpTo((_left * _extent).clamp(0.0, _controller.position.maxScrollExtent));
        }
      });
    }
  }

  void _onScroll() {
    if (!_controller.hasClients || _extent <= 0) return;
    final next = (_controller.offset / _extent).round().clamp(0, _maxLeft);
    if (next != _left) setState(() => _left = next);
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    final results = widget.results;
    final total = results.length;
    if (total == 0) return const SizedBox.shrink();
    final end = math.min(_left + _visible, total);
    final shown = results.sublist(_left.clamp(0, total), end);
    final wins = shown.where((r) => r == 'WIN').length;
    final draws = shown.where((r) => r == 'DRAW').length;
    final losses = shown.where((r) => r == 'LOSE').length;
    final atLatest = _left >= _maxLeft;
    final newest = total - _left; // 보이는 구간에서 가장 오래된 경기가 최근 몇 번째인지
    final oldest = total - end + 1;
    final cap = TextStyle(fontSize: 11, fontWeight: FontWeight.w500, height: 1.0, color: tokens.mute);

    Widget badge(String text, Color bg, Color fg) => Container(
          margin: const EdgeInsets.only(left: 4),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
          child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2, color: fg)),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(atLatest ? '최근 ${shown.length}경기' : '최근 $oldest~$newest번째',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.0, color: tokens.mute)),
              ),
              badge('승 $wins', tokens.win, tokens.onWin),
              badge('무 $draws', _drawFill, Colors.white),
              badge('패 $losses', tokens.lose, Colors.white),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            _extent = (constraints.maxWidth - _edge * 2) / _visible;
            if (!_placed) {
              _placed = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _controller.hasClients) {
                  _controller.jumpTo((_left * _extent).clamp(0.0, _controller.position.maxScrollExtent));
                }
              });
            }
            final last = results.last;
            final lastTop = last == 'WIN' ? 4.0 : last == 'DRAW' ? 17.0 : 30.0;
            return SizedBox(
              height: 45,
              child: ClipRect(
                child: Stack(
                  children: [
                    Positioned(
                        left: 0,
                        right: 0,
                        top: 22,
                        child: Container(height: 1, color: tokens.lineStrong.withOpacity(0.5 * tokens.lineStrong.opacity))),
                    // 가장 최근 경기의 고리 — 목록을 밀면 점과 함께 움직인다(목록은 자기 테두리에서 잘려 고리를 못 그린다)
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final offset = _controller.hasClients ? _controller.offset : _left * _extent;
                        final center = _edge + (total - 1) * _extent + _extent / 2 - offset;
                        return Positioned(
                          left: center - 9.5,
                          top: lastTop - 4,
                          child: Container(
                            width: 19,
                            height: 19,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: tokens.card,
                              border: Border.all(color: tokens.ink, width: 1.5),
                            ),
                          ),
                        );
                      },
                    ),
                    Positioned.fill(
                      left: _edge,
                      right: _edge,
                      child: NotificationListener<ScrollEndNotification>(
                        // 밀기를 멈추면 경기 한 칸 경계에 맞춘다
                        onNotification: (_) {
                          if (_controller.hasClients) {
                            final snapped = (_left * _extent).clamp(0.0, _controller.position.maxScrollExtent);
                            if ((_controller.offset - snapped).abs() > 0.5) {
                              Future.microtask(() {
                                if (mounted && _controller.hasClients) {
                                  _controller.animateTo(snapped,
                                      duration: const Duration(milliseconds: 80), curve: Curves.easeOut);
                                }
                              });
                            }
                          }
                          return false;
                        },
                        child: ListView.builder(
                          controller: _controller,
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: total,
                          itemExtent: _extent,
                          itemBuilder: (context, index) {
                            final r = results[index];
                            final top = r == 'WIN' ? 4.0 : r == 'DRAW' ? 17.0 : 30.0;
                            final fill = r == 'WIN' ? tokens.win : r == 'DRAW' ? _drawFill : tokens.lose;
                            return Stack(
                              alignment: Alignment.topCenter,
                              children: [
                                Positioned(
                                  top: top,
                                  child: Container(
                                      width: 11, height: 11, decoration: BoxDecoration(shape: BoxShape.circle, color: fill)),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_left > 0 ? '‹ 밀어서 이전 경기' : '', style: cap),
              Text('최근 ›', style: cap.copyWith(color: atLatest ? tokens.ink : tokens.mute)),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── 모드·FC 칸
class StatusTile extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final VoidCallback? onReset;

  const StatusTile({super.key, required this.label, required this.value, this.unit = '', this.onReset});

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    return Container(
      decoration: BoxDecoration(color: tokens.soft, borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.fromLTRB(14, 11, 6, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.0, color: tokens.mute)),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.1, color: tokens.ink)),
                    ),
                    if (unit.isNotEmpty) ...[
                      const SizedBox(width: 3),
                      Text(unit, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.1, color: tokens.mute)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (onReset != null) _resetButton(onReset!, tokens.mute) else const SizedBox(width: 8),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── 꺼진 계정 요약
/// 꺼진 계정 요약 카드 — 이름·등급·점수·순위·마지막 활동만. 누르면 전체 카드로 펼친다.
class StatusOfflineCard extends StatelessWidget {
  final String username;
  final Widget? badge; // 주 계정 표시
  final String tier;
  final String score; // 쉼표 넣은 숫자 (없으면 빈 글자)
  final String rank; // 쉼표 넣은 숫자 또는 '순위권이탈' 같은 글자 (없으면 빈 글자)
  final String timeAgo;
  final VoidCallback? onTap;

  const StatusOfflineCard({
    super.key,
    required this.username,
    this.badge,
    required this.tier,
    required this.score,
    required this.rank,
    required this.timeAgo,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = PanenkaTokens.of(context);
    final rankIsNumber = RegExp(r'^[0-9]').hasMatch(rank);
    final summary = [
      if (tier.isNotEmpty && tier != '-') tier,
      if (score.isNotEmpty) '$score점',
      if (rank.isNotEmpty) rankIsNumber ? '$rank위' : rank,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 12, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // 이름(+주 계정 표시)이 남는 폭을 다 쓰고, 오프라인 표시는 오른쪽 끝에 붙는다
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                        if (badge != null) ...[const SizedBox(width: 8), badge!],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.circle, size: 9, color: Colors.grey),
                  const SizedBox(width: 5),
                  Text('오프라인', style: TextStyle(fontSize: 12, color: tokens.mute)),
                  Icon(Icons.chevron_right, size: 18, color: tokens.mute),
                ],
              ),
              const SizedBox(height: 11),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: tokens.mute)),
                    ),
                    const SizedBox(width: 10),
                    Text(timeAgo, style: TextStyle(fontSize: 13, color: tokens.mute)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
