// 승부차기 골키퍼 교체 카드 (2026-12-16): 교체 효과 분석·기간·골키퍼 선택을 넣은 뒤
// - 좁은 화면(320·360·412)·밝은/어두운 테마에서 넘침 없이 그려지는지
// - 조회 조건이 서버 주소 값으로 맞게 바뀌는지, 조건 칸을 누르면 바뀐 조건이 넘어오는지
// - 분석 칸이 없는 옛 응답에서도 깨지지 않는지
// 환경 변수 GK_CARD_CAPTURE_DIR 를 주면 실제 한글 글꼴로 그린 그림을 그 폴더에 저장한다 (눈으로 확인용).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fc_macro_app/providers/theme_provider.dart';
import 'package:fc_macro_app/widgets/gk_sub_stats_card.dart';

Map<String, dynamic> _fixture(String name) =>
    Map<String, dynamic>.from(jsonDecode(File('test/fixtures/gk_sub_stats_$name.json').readAsStringSync()) as Map);

ThemeData _theme(bool dark) => ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      extensions: [dark ? PanenkaTokens.dark(kPanenkaPresets.first) : PanenkaTokens.light(kPanenkaPresets.first)],
    );

final DateTime _today = DateTime(2026, 12, 16, 17, 30);

Widget _app(
  Map<String, dynamic>? response, {
  bool dark = false,
  GkSubFilter filter = const GkSubFilter(),
  ValueChanged<GkSubFilter>? onChanged,
  GlobalKey? boundaryKey,
}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(dark),
      home: Scaffold(
        body: SingleChildScrollView(
          child: RepaintBoundary(
            key: boundaryKey,
            child: Padding(
              padding: const EdgeInsets.all(16), // 통계 탭 본문 여백과 같음
              child: GkSubStatsCard(response: response, filter: filter, onFilterChanged: onChanged ?? (_) {}, today: _today),
            ),
          ),
        ),
      ),
    );

void main() {
  final captureDir = Platform.environment['GK_CARD_CAPTURE_DIR'];

  test('조회 조건 → 서버 주소 값', () {
    expect(const GkSubFilter().toQuery(), isEmpty);
    final period = const GkSubFilter().withPeriod(DateTime(2026, 12, 1), DateTime(2026, 12, 16));
    expect(period.toQuery(), {'from': '2026-12-01', 'to': '2026-12-16'});
    // 골키퍼를 고른 뒤에도 기간은 그대로 — 둘을 함께 건다
    final both = period.withKeeper('k:icon tm\u001f레프 야신', season: 'ICON TM', name: '레프 야신');
    expect(both.toQuery(), {'from': '2026-12-01', 'to': '2026-12-16', 'gk_season': 'ICON TM', 'gk_name': '레프 야신'});
    // 기간을 지워도 골키퍼 선택은 남는다
    expect(both.withPeriod(null, null).toQuery(), {'gk_season': 'ICON TM', 'gk_name': '레프 야신'});
    // 시즌·이름을 적지 않은 기록만
    expect(period.withKeeper('none').toQuery(), {'from': '2026-12-01', 'to': '2026-12-16', 'gk_none': '1'});
    // 시작일만 / 종료일만
    expect(const GkSubFilter().withPeriod(DateTime(2026, 12, 3), null).toQuery(), {'from': '2026-12-03'});
    expect(const GkSubFilter().withPeriod(null, DateTime(2026, 12, 3)).toQuery(), {'to': '2026-12-03'});
  });

  test('골키퍼 목록 한 줄 → 선택 칸 값·이름', () {
    expect(gkSubKeeperKey({'season': '', 'name': ''}), 'none');
    expect(gkSubKeeperKey({'season': 'ICON TM', 'name': '레프 야신'}), 'k:icon tm\u001f레프 야신');
    expect(gkSubKeeperLabel({'season': '', 'name': '', 'games': 63}), '시즌·이름 안 적음 (63경기)');
    expect(gkSubKeeperLabel({'season': 'ICON TM', 'name': '레프 야신', 'games': 1234}), 'ICON TM 레프 야신 (1,234경기)');
    expect(gkSubKeeperLabel({'season': '', 'name': '야신', 'games': 1}), '야신 (1경기)');
  });

  for (final width in [320.0, 360.0, 412.0]) {
    for (final name in ['real', 'rich', 'empty', 'old']) {
      for (final dark in [false, true]) {
        testWidgets('카드 $name — 폭 $width ${dark ? '어두운' : '밝은'} 테마에서 넘침 없음', (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(_app(_fixture(name), dark: dark));
          expect(tester.takeException(), isNull);
          expect(find.text('승부차기 골키퍼 교체'), findsOneWidget);
          expect(find.text('승부차기까지 간 경기'), findsOneWidget);
          expect(find.text('최근 30일'), findsOneWidget);
          // 분석이 없는 옛 응답은 예전 내용만, 있으면 새 구역이 모두 보인다
          final matcher = name == 'old' ? findsNothing : findsOneWidget;
          expect(find.text('종합 판정'), matcher);
          expect(find.text('교체 순간 점수 상황별 결과'), matcher);
          expect(find.text('표본 기준'), matcher);
        });
      }
    }
  }

  testWidgets('불러오는 중·조회 실패에서도 조건 칸은 남는다', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(null));
    expect(tester.takeException(), isNull);
    expect(find.text('불러오는 중...'), findsOneWidget);
    expect(find.text('최근 7일'), findsOneWidget);
    await tester.pumpWidget(_app({'success': false, 'error': '권한이 없습니다'}));
    expect(tester.takeException(), isNull);
    expect(find.text('권한이 없습니다'), findsOneWidget);
    expect(find.text('시작일'), findsOneWidget);
  });

  testWidgets('골키퍼 선택 칸은 시즌·이름을 적은 기록이 있을 때만 보인다', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_fixture('real'))); // 전부 안 적은 기록
    expect(find.text('골키퍼'), findsNothing);
    await tester.pumpWidget(_app(_fixture('rich')));
    expect(find.text('골키퍼'), findsOneWidget);
  });

  testWidgets('기간 버튼·골키퍼 선택 → 바뀐 조건이 넘어온다', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var filter = const GkSubFilter();
    late StateSetter rebuild;
    final response = _fixture('rich');
    await tester.pumpWidget(StatefulBuilder(builder: (context, setState) {
      rebuild = setState;
      return _app(response, filter: filter, onChanged: (f) => rebuild(() => filter = f));
    }));

    await tester.tap(find.text('최근 7일'));
    await tester.pump();
    expect(filter.toQuery(), {'from': '2026-12-10', 'to': '2026-12-16'});
    expect(find.text('2026-12-10'), findsOneWidget);
    expect(find.text('2026-12-16'), findsOneWidget);

    await tester.tap(find.text('최근 30일'));
    await tester.pump();
    expect(filter.toQuery(), {'from': '2026-11-17', 'to': '2026-12-16'});

    // 골키퍼를 골라도 기간은 유지된다
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ICON TM 레프 야신 (41경기)').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(filter.toQuery(), {'from': '2026-11-17', 'to': '2026-12-16', 'gk_season': 'ICON TM', 'gk_name': '레프 야신'});

    // 기간 '전체' → 골키퍼 선택만 남는다 (선택 칸의 '전체'와 구분하려고 마지막 것을 누른다)
    await tester.tap(find.text('전체').last);
    await tester.pump();
    expect(filter.toQuery(), {'gk_season': 'ICON TM', 'gk_name': '레프 야신'});

    // 시즌·이름 안 적은 기록만
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시즌·이름 안 적음 (63경기)').last);
    await tester.pumpAndSettle();
    expect(filter.toQuery(), {'gk_none': '1'});
  });

  testWidgets('날짜 칸을 누르면 날짜 고르는 창이 뜨고, 고른 날이 시작일로 넘어온다', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var filter = const GkSubFilter();
    late StateSetter rebuild;
    final response = _fixture('real');
    await tester.pumpWidget(StatefulBuilder(builder: (context, setState) {
      rebuild = setState;
      return _app(response, filter: filter, onChanged: (f) => rebuild(() => filter = f));
    }));
    await tester.tap(find.text('시작일'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('10'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(filter.toQuery(), {'from': '2026-12-10'});
  });

  // ── 눈으로 확인할 그림 저장 (GK_CARD_CAPTURE_DIR 를 줬을 때만) ──
  if (captureDir != null && captureDir.isNotEmpty) {
    for (final name in ['real', 'rich', 'empty']) {
      for (final dark in [false, true]) {
        for (final width in [360.0, 320.0]) {
          if (width == 320.0 && (name != 'rich' || dark)) continue;
          testWidgets('그림 저장 $name ${dark ? 'dark' : 'light'} $width', (tester) async {
            await tester.runAsync(() async {
              // 시험 기본 글꼴은 글자가 전부 네모라, 실제 한글 글꼴을 기본 글꼴 이름으로 올려 그린다
              for (final family in ['Roboto', 'MaterialIcons']) {
                final path = family == 'Roboto'
                    ? r'C:\Windows\Fonts\malgun.ttf'
                    : '${Platform.environment['FLUTTER_ROOT']}\\bin\\cache\\artifacts\\material_fonts\\MaterialIcons-Regular.otf';
                if (!File(path).existsSync()) continue;
                final loader = FontLoader(family)
                  ..addFont(Future.value(ByteData.view(Uint8List.fromList(File(path).readAsBytesSync()).buffer)));
                await loader.load();
              }
            });
            tester.view.physicalSize = Size(width * 2, 3400);
            tester.view.devicePixelRatio = 2.0;
            addTearDown(tester.view.reset);
            final key = GlobalKey();
            final filter = name == 'rich'
                ? const GkSubFilter().withPeriod(DateTime(2026, 12, 10), DateTime(2026, 12, 16))
                : const GkSubFilter();
            await tester.pumpWidget(_app(_fixture(name), dark: dark, filter: filter, boundaryKey: key));
            await tester.pump();
            expect(tester.takeException(), isNull);
            await tester.runAsync(() async {
              final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
              final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
              final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
              File('$captureDir/app_${name}_${dark ? 'dark' : 'light'}_${width.toInt()}.png')
                  .writeAsBytesSync(bytes!.buffer.asUint8List());
            });
          });
        }
      }
    }
  }
}
