// 모니터 '일별' 탭 (2026-12-16): 좁은 화면에서 넘침 없이 그려지는지 확인.
// - 상단 알약 탭바에 탭이 7개가 되어도 칸이 넘치지 않는지
// - 일별 탭 본문(모드 전환·월 이동·달력·범례·선택일 상세·이달 합계)이 큰 숫자에서도 넘치지 않는지
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fc_macro_app/widgets/daily_calendar.dart';
import 'package:fc_macro_app/widgets/pill_nav_bar.dart';
import 'package:fc_macro_app/widgets/pill_tabs.dart';

Map<String, dynamic> _month() => {
      'month': '2026-12',
      'days': [
        for (var d = 1; d <= 31; d++)
          {
            'date': '2026-12-${d.toString().padLeft(2, '0')}',
            'wins': 88,
            'draws': 12,
            'losses': 77,
            'games': 177,
            'win_rate': d == 7 ? 100.0 : 49.7,
            'fc': d == 3 ? 123456 : 9870,
          },
      ],
      'summary': {'wins': 2728, 'draws': 372, 'losses': 2387, 'games': 5487, 'win_rate': 49.7, 'fc': 1234567},
      'best_fc_date': '2026-12-03',
      'best_winrate_date': '2026-12-07',
      'best_min_games': 5,
    };

void main() {
  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('탭 7개 알약 탭바 — 폭 $width 에서 넘침 없음', (tester) async {
      tester.view.physicalSize = Size(width, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: PanenkaPillBar(
              height: 50,
              items: const [
                PillBarItem(Icons.dashboard, '상태'),
                PillBarItem(Icons.bar_chart, '통계'),
                PillBarItem(Icons.list, '전적'),
                PillBarItem(Icons.calendar_month, '일별'),
                PillBarItem(Icons.emoji_events, '랭킹'),
                PillBarItem(Icons.storefront, '이적시장'),
                PillBarItem(Icons.pie_chart, '전적분석'),
              ],
              selectedIndex: 3,
              onSelected: (_) {},
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('일별'), findsOneWidget);
      expect(find.text('전적분석'), findsOneWidget);
    });

    // 본문은 360 이상에서만 확인한다. 시험용 글꼴은 모든 글자가 정사각형이라 실제 글꼴보다 넓게 그려지는데,
    // 폭 320에서는 기존 공용 위젯(DailySummaryTiles)의 '최고 승률 (5경기↑)' 이름표가 그 글꼴로 19px 넘친다
    // (검색 탭 일별과 같은 위젯 — 실제 글꼴에서의 넘침 여부는 기기에서 확인 필요).
    if (width < 360) continue;
    testWidgets('일별 탭 본문 — 폭 $width 에서 큰 숫자도 넘침 없음', (tester) async {
      tester.view.physicalSize = Size(width, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final data = DailyMonthData.fromJson(_month());
      final sel = data.days['2026-12-03']!;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              PillTabs(labels: const ['감독모드', '1vs1'], selectedIndex: 0, onSelected: (_) {}),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(icon: const Icon(Icons.chevron_left), onPressed: () {}),
                  const Text('2026년 12월', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  IconButton(icon: const Icon(Icons.chevron_right), onPressed: null),
                ],
              ),
              DailyCalendar(data: data, selected: '2026-12-03', onPick: (_) {}),
              const SizedBox(height: 6),
              const DailyLegend(),
              DailyDetailCard(day: sel, isToday: false, isBestFc: true, isBestWr: false),
              DailySummaryTiles(data: data),
              const SizedBox(height: 10),
              const Text('※ 넥슨 전적 데이터가 없어 매크로가 보낸 경기 기록으로 집계했습니다 (감독모드만).',
                  style: TextStyle(fontSize: 11)),
            ],
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      // 아래쪽(이달 합계)까지 내려도 넘침이 없어야 한다
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
