// 상태 탭 계정 카드 화면 조각 (2026-12-23)
// - 좁은 화면(320·360·412)·밝은/어두운 화면에서 넘침 없이 그려지는지
// - 챔피언스 아래 등급은 순위 칸을 그리지 않는지, 옛 매크로 값(live_view 없음)에서도 깨지지 않는지
// 환경 변수 STATUS_CARD_CAPTURE_DIR 를 주면 실제 글꼴로 그린 그림을 그 폴더에 저장한다 (눈으로 확인용).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fc_macro_app/providers/theme_provider.dart';
import 'package:fc_macro_app/widgets/status_card_parts.dart';

ThemeData _theme(bool dark, int preset) => ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      extensions: [dark ? PanenkaTokens.dark(kPanenkaPresets[preset]) : PanenkaTokens.light(kPanenkaPresets[preset])],
    );

List<String> _results(int count) {
  const pattern = 'WLWDWWLWDLWWWDLWWLDW';
  return [
    for (int i = 0; i < count; i++)
      {'W': 'WIN', 'D': 'DRAW', 'L': 'LOSE'}[pattern[i % pattern.length]]!,
  ];
}

Map<String, dynamic> _base({String tier = '챔피언스감독', String score = '4208', String rank = '2775', int results = 30}) => {
      'username': '땅화리',
      'status': 'online',
      'mode': '주차모드',
      'tier': tier,
      'score': score,
      'rank': rank,
      'record': '120-18-54',
      'goals_for': 310,
      'goals_against': 228,
      'pk_win': 4,
      'pk_lose': 2,
      'pk_sub_win': 3,
      'pk_sub_lose': 1,
      'fc_total': 1284,
      'highest_score': 4251,
      'highest_score_time': '12월 20일 14:02',
      'protection_status': '보호날',
      'recent_results': _results(results),
    };

Map<String, dynamic> _liveView({String oppName = '서울의밤', int my = 2, int opp = 2}) => {
      'v': 1,
      'status_text': '주차모드 실행 중',
      'dot': 'run',
      'in_match': true,
      'title': '대기',
      'sub': '',
      'rows': [],
      'phase': '후반',
      'clock': '71:12',
      'minute': 71.2,
      'my_name': '땅화리',
      'opp_name': oppName,
      'my_icon': '',
      'opp_icon': '',
      'opp_rank_score': '4,120',
      'my_score': my,
      'opp_score': opp,
      'my_scorers': [
        ['비니시우스', "23',58'"]
      ],
      'opp_scorers': [
        ['오펜다', "38'"],
        ['셰슈코', "64'"]
      ],
      'my_goal_minutes': [23.0, 58.0],
      'opp_goal_minutes': [38.0, 64.0],
      'events': [
        [75.0, '전술 변경'],
        [104.0, '골키퍼 교체']
      ],
      'results': [],
      'show_rank': true,
    };

Map<String, dynamic> _stateView(String title, String sub, List<Map<String, String>> rows, {String dot = 'run', bool showRank = true}) => {
      'v': 1,
      'dot': dot,
      'in_match': false,
      'title': title,
      'sub': sub,
      'rows': rows,
      'show_rank': showRank,
    };

/// 시험할 계정 값들 (이름 → 계정 값)
Map<String, Map<String, dynamic>> _scenes() {
  final scenes = <String, Map<String, dynamic>>{};
  scenes['live'] = _base()
    ..addAll({'ingame_time': '71:12', 'ingame_my_score': 2, 'ingame_opp_score': 2, 'live_view': _liveView()});
  scenes['live_super'] = _base(tier: '슈퍼챔피언스감독')
    ..addAll({'ingame_time': '71:12', 'ingame_my_score': 2, 'ingame_opp_score': 2, 'live_view': _liveView()});
  // 골이 많고 이름이 긴 경우
  final many = _liveView(oppName: '가나다라마바사아자차', my: 8, opp: 7)
    ..addAll({
      'my_scorers': [
        ['크리스티아누 호날두', "3',11',20'"],
        ['킬리안 음바페', "33',41'"],
        ['비니시우스 주니오르', "52'"],
        ['주드 벨링엄', "67'"],
        ['페데리코 발베르데', "80'"],
      ],
      'opp_scorers': [
        ['알렉산데르 쇠를로트', "8',15'"],
        ['로베르트 레반도프스키', "29',44',61'"],
        ['라민 야말', "70'"],
        ['하피냐', "88'"],
      ],
      'my_goal_minutes': [3.0, 11.0, 20.0, 33.0, 41.0, 52.0, 67.0, 80.0],
      'opp_goal_minutes': [8.0, 15.0, 29.0, 44.0, 61.0, 70.0, 88.0],
      'phase': '후반',
      'clock': '89:40',
      'minute': 89.7,
    });
  scenes['live_many'] = _base(score: '12345', rank: '10000')
    ..addAll({'ingame_time': '89:40', 'ingame_my_score': 8, 'ingame_opp_score': 7, 'live_view': many});
  scenes['penalty'] = _base()
    ..addAll({
      'ingame_time': '승부차기중',
      'ingame_my_score': 1,
      'ingame_opp_score': 1,
      'live_view': _liveView(my: 1, opp: 1)..addAll({'phase': '승부차기', 'clock': '', 'minute': 120.0}),
    });
  // 챔피언스 아래 등급: 순위 없음 — 랭킹 점수만
  scenes['master_wait'] = _base(tier: '마스터 1부 감독', score: '2351', rank: '-')
    ..addAll({
      'protection_status': '',
      'live_view': _stateView('매칭 대기 중', '상대를 찾고 있습니다', [
        {'label': '직전 경기', 'text': '가자쓰밤', 'score': '3 : 1', 'result': '승'},
        {'label': '이번 실행', 'text': '12경기 · 1시간 34분째'},
      ], showRank: false),
    });
  scenes['ready'] = _base()
    ..addAll({
      'live_view': _stateView('경기 준비 중', '상대가 정해졌습니다 · 곧 시작합니다', [
        {'label': '상대 랭킹 점수', 'text': '4,120점'},
        {'label': '직전 경기', 'text': '', 'score': '0 : 2', 'result': '패'},
      ]),
    });
  scenes['paused'] = _base()
    ..addAll({
      'live_view': _stateView('일시정지', '재개 버튼을 누르면 이어서 진행합니다', [
        {'label': '멈춘 때', 'text': '후반 71분 · 2 : 2 (서울의밤)'},
      ], dot: 'hold'),
    });
  scenes['stopped'] = _base(results: 8)
    ..addAll({
      'mode': '정지',
      'live_view': _stateView('정지됨', '예약한 경기 수를 채워 19:42에 멈췄습니다', [
        {'label': '직전 경기', 'text': '서울의밤', 'score': '1 : 1', 'result': '무'},
        {'label': '이번 실행', 'text': '12경기 · 1시간 34분'},
      ], dot: 'off'),
    });
  // 옛 매크로 (live_view 없음)
  scenes['old_live'] = _base()..addAll({'ingame_time': '33:20', 'ingame_my_score': 1, 'ingame_opp_score': 0, 'opponent_score': 4120});
  scenes['old_matching'] = _base()..addAll({'ingame_time': '매칭대기중'});
  // 처음 켠 계정: 등급·전적 없음
  scenes['first'] = {
    'username': '새계정',
    'status': 'online',
    'mode': '',
    'tier': '-',
    'score': '-',
    'rank': '-',
    'record': '0-0-0',
    'fc_total': 0,
    'highest_score': 0,
    'highest_score_time': '',
    'recent_results': [],
    'live_view': _stateView('대기', '시작 버튼을 누르면 실행합니다', [], dot: 'off'),
  };
  scenes['rank_out'] = _base(rank: '순위권이탈')..addAll({'live_view': _stateView('매칭 대기 중', '상대를 찾고 있습니다', [])});
  return scenes;
}

/// 상태 탭 계정 카드의 본문(머리줄·원격 제어 제외)을 화면과 같은 순서로 쌓는다
Widget _card(Map<String, dynamic> account) {
  final view = account['live_view'] is Map ? Map<String, dynamic>.from(account['live_view'] as Map) : null;
  final record = '${account['record']}'.split('-').map((e) => int.tryParse(e) ?? 0).toList();
  final results = (account['recent_results'] as List).map((e) => '$e').toList();
  return Card(
    margin: EdgeInsets.zero,
    elevation: 4,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusTierSlab(
            tier: '${account['tier']}',
            score: statusNum(account['score']),
            rank: statusRankText(account['rank']),
            showRank: statusShowRank('${account['tier']}', account['rank'], view),
            highestScore: statusNum(account['highest_score']),
            highestScoreTime: '${account['highest_score_time'] ?? ''}',
            protection: '${account['protection_status'] ?? ''}',
            onResetHighest: () {},
          ),
          const SizedBox(height: 12),
          ...statusLiveSection(account, view, account['status'] == 'online'),
          StatusRecordBlock(
            wins: record[0],
            draws: record[1],
            losses: record[2],
            goalsFor: statusInt(account['goals_for']),
            goalsAgainst: statusInt(account['goals_against']),
            pkWin: statusInt(account['pk_win']),
            pkLose: statusInt(account['pk_lose']),
            pkSubWin: statusInt(account['pk_sub_win']),
            pkSubLose: statusInt(account['pk_sub_lose']),
            onReset: () {},
          ),
          if (results.isNotEmpty) ...[const SizedBox(height: 12), StatusFormStrip(results: results)],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: StatusTile(label: '모드', value: '${account['mode']}'.isEmpty ? '-' : '${account['mode']}')),
              const SizedBox(width: 8),
              Expanded(child: StatusTile(label: 'FC', value: statusNum(account['fc_total']), unit: 'FC', onReset: () {})),
            ],
          ),
        ],
      ),
    ),
  );
}

Widget _app(Map<String, dynamic> account, {bool dark = true, int preset = 0, GlobalKey? boundaryKey}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(dark, preset),
      home: Scaffold(
        body: SingleChildScrollView(
          child: RepaintBoundary(
            key: boundaryKey,
            child: Padding(padding: const EdgeInsets.all(16), child: _card(account)), // 상태 탭 목록 여백과 같음
          ),
        ),
      ),
    );

void main() {
  final captureDir = Platform.environment['STATUS_CARD_CAPTURE_DIR'];

  test('숫자·순위 글자', () {
    expect(statusNum('4208점'), '4,208');
    expect(statusNum('-'), '');
    expect(statusRankText('2775'), '2,775');
    expect(statusRankText('-'), '');
    expect(statusRankText('순위권이탈'), '순위권이탈');
  });

  test('순위 칸 규칙 — 챔피언스 아래 등급은 순위가 없다', () {
    expect(statusShowRank('챔피언스감독', '2775', null), isTrue);
    expect(statusShowRank('슈퍼챔피언스감독', '-', null), isTrue);
    expect(statusShowRank('마스터 1부 감독', '-', null), isFalse);
    expect(statusShowRank('슈퍼챌린저 감독', '-', null), isFalse);
    expect(statusShowRank('-', '-', null), isTrue); // 등급을 아직 모르면 두 칸 다 '-'
    expect(statusShowRank('마스터 1부 감독', '-', {'show_rank': true}), isTrue); // 매크로가 보낸 값이 먼저
    expect(statusTierKey('슈퍼챔피언스감독'), '슈퍼챔피언스');
    expect(statusTierKey('슈퍼챌린저 감독'), '챌린저');
  });

  for (final entry in _scenes().entries) {
    for (final width in [320.0, 360.0, 412.0]) {
      for (final dark in [true, false]) {
        testWidgets('넘침 없음 ${entry.key} $width ${dark ? 'dark' : 'light'}', (tester) async {
          tester.view.physicalSize = Size(width, 1800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(_app(entry.value, dark: dark));
          await tester.pump();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('챔피언스 아래 등급은 순위 칸이 없다', (tester) async {
    tester.view.physicalSize = const Size(360, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_scenes()['master_wait']!));
    expect(find.text('랭킹 점수'), findsOneWidget);
    expect(find.text('순위'), findsNothing);
    await tester.pumpWidget(_app(_scenes()['live']!));
    expect(find.text('순위'), findsOneWidget);
  });

  testWidgets('옛 매크로 값으로도 경기 판을 그린다', (tester) async {
    tester.view.physicalSize = const Size(360, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_scenes()['old_live']!));
    expect(find.text('33:20'), findsOneWidget);
    expect(find.text('4,120점'), findsOneWidget);
    await tester.pumpWidget(_app(_scenes()['old_matching']!));
    expect(find.text('매칭 대기 중'), findsOneWidget);
  });

  testWidgets('최근 경기: 밀면 이전 경기 구간으로 바뀐다', (tester) async {
    tester.view.physicalSize = const Size(360, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_scenes()['live']!));
    await tester.pumpAndSettle();
    expect(find.text('최근 20경기'), findsOneWidget);
    await tester.drag(find.byType(StatusFormStrip), const Offset(140, 0));
    await tester.pumpAndSettle();
    expect(find.text('최근 20경기'), findsNothing);
    expect(find.textContaining('번째'), findsOneWidget);
  });

  Widget offlineApp(bool dark, {GlobalKey? boundaryKey}) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(dark, 0),
        home: Scaffold(
          body: SingleChildScrollView(
            child: RepaintBoundary(
              key: boundaryKey,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const StatusOfflineCard(
                        username: '땅화리', tier: '챔피언스감독', score: '4,208', rank: '2,775', timeAgo: '3시간 전'),
                    const StatusOfflineCard(
                        username: '가나다라마바사아자차카타',
                        badge: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            child: Text('주 계정', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700))),
                        tier: '슈퍼챔피언스감독',
                        score: '12,345',
                        rank: '순위권이탈',
                        timeAgo: '12일 5시간 전'),
                    const StatusOfflineCard(username: '새계정', tier: '-', score: '', rank: '', timeAgo: '알 수 없음'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('꺼진 계정 요약 카드 넘침 없음 $width', (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(offlineApp(true));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('4,208점 · 2,775위'), findsOneWidget);
      expect(find.textContaining('순위권이탈위'), findsNothing);
    });
  }

  // ── 눈으로 확인할 그림 저장 (STATUS_CARD_CAPTURE_DIR 를 줬을 때만) ──
  if (captureDir != null && captureDir.isNotEmpty) {
    Future<void> loadFonts() async {
      // 시험 기본 글꼴은 글자가 전부 네모라, 실제 글꼴을 올려 그린다
      final fonts = <String, List<String>>{
        'Roboto': [r'C:\Windows\Fonts\malgun.ttf', r'C:\Windows\Fonts\malgunbd.ttf'],
        'MaterialIcons': ['${Platform.environment['FLUTTER_ROOT']}\\bin\\cache\\artifacts\\material_fonts\\MaterialIcons-Regular.otf'],
        kStatusNumFont: ['assets/fonts/BarlowCondensed-Medium.ttf', 'assets/fonts/BarlowCondensed-SemiBold.ttf'],
      };
      for (final font in fonts.entries) {
        final loader = FontLoader(font.key);
        for (final path in font.value) {
          if (!File(path).existsSync()) continue;
          loader.addFont(Future.value(ByteData.view(Uint8List.fromList(File(path).readAsBytesSync()).buffer)));
        }
        await loader.load();
      }
    }

    for (final dark in [true, false]) {
      testWidgets('그림 저장 offline_${dark ? 'dark' : 'light'}_360', (tester) async {
        await tester.runAsync(loadFonts);
        tester.view.physicalSize = const Size(720, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await tester.pumpWidget(offlineApp(dark, boundaryKey: key));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$captureDir/offline_${dark ? 'dark' : 'light'}_360.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      });
    }

    final shots = <List<dynamic>>[
      // 이름, 장면, 어두운 화면, 프리셋 번호, 폭
      ['live_dark_390', 'live', true, 0, 390.0],
      ['live_super_light_390', 'live_super', false, 6, 390.0],
      ['live_many_dark_360', 'live_many', true, 2, 360.0],
      ['live_many_light_320', 'live_many', false, 0, 320.0],
      ['penalty_dark_390', 'penalty', true, 3, 390.0],
      ['master_wait_dark_390', 'master_wait', true, 2, 390.0],
      ['master_wait_light_360', 'master_wait', false, 2, 360.0],
      ['ready_dark_390', 'ready', true, 3, 390.0],
      ['paused_light_390', 'paused', false, 0, 390.0],
      ['stopped_dark_390', 'stopped', true, 0, 390.0],
      ['old_live_dark_390', 'old_live', true, 0, 390.0],
      ['old_matching_dark_390', 'old_matching', true, 0, 390.0],
      ['first_dark_390', 'first', true, 0, 390.0],
      ['rank_out_dark_320', 'rank_out', true, 0, 320.0],
    ];
    for (final shot in shots) {
      testWidgets('그림 저장 ${shot[0]}', (tester) async {
        await tester.runAsync(loadFonts);
        final width = shot[4] as double;
        tester.view.physicalSize = Size(width * 2, 3600);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await tester.pumpWidget(_app(_scenes()[shot[1]]!, dark: shot[2] as bool, preset: shot[3] as int, boundaryKey: key));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$captureDir/${shot[0]}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      });
    }
  }
}
