// 상태 탭 등급 판의 대기실 캡처 그림 (2026-12-24): 챔피언스 아래 등급에서 매크로가 올린 그림 두 장
// (위 = 10경기 전적 칸, 아래 = 승급 점수 막대)을 랭킹 점수 오른쪽에 그린다.
// - 그릴 크기 계산(비율 유지·원본보다 키우지 않음)
// - 좁은 화면(320·360·412)에서 넘침 없이 그려지는지, 그림이 없으면 예전 모습 그대로인지
// - 그림을 받을 때 로그인 정보를 붙이는지
// 환경 변수 SLAB_CAPTURE_DIR 를 주면 실제 한글 글꼴·실제 그림으로 그린 화면을 그 폴더에 저장한다 (눈으로 확인용).
//   SLAB_RECORD_PNG1 · SLAB_RECORD_PNG2 에 그림 파일 경로를 주면 그 그림을 쓴다.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fc_macro_app/providers/theme_provider.dart';
import 'package:fc_macro_app/widgets/status_card_parts.dart';

/// 1×1 투명 PNG (그림 파일을 주지 않았을 때 쓴다)
final Uint8List _dotPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x62, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

final List<String> _requested = [];
final Map<String, String> _sentHeaders = {};

class _Overrides extends HttpOverrides {
  final Uint8List first, second;
  _Overrides(this.first, this.second);

  @override
  HttpClient createHttpClient(SecurityContext? context) => _Client(this);
}

class _Client implements HttpClient {
  final _Overrides source;
  _Client(this.source);

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    _requested.add(url.toString());
    if (!url.path.endsWith('/record_image')) {
      final logo = Platform.environment['SLAB_TIER_LOGO'];
      return _Request(logo == null ? _dotPng : File(logo).readAsBytesSync());
    }
    return _Request(url.queryParameters['n'] == '2' ? source.second : source.first);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  final Uint8List bytes;
  _Request(this.bytes);

  @override
  final HttpHeaders headers = _Headers();

  @override
  Future<HttpClientResponse> close() async => _Response(bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Headers implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) => _sentHeaders[name] = '$value';

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) => _sentHeaders[name] = '$value';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response implements HttpClientResponse {
  final Uint8List bytes;
  _Response(this.bytes);

  @override
  int get statusCode => 200;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(bytes).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget child, {GlobalKey? boundaryKey, String? fontFamily}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: fontFamily,
        extensions: [PanenkaTokens.dark(kPanenkaPresets.first)],
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: RepaintBoundary(
            key: boundaryKey,
            child: Padding(padding: const EdgeInsets.all(16), child: child), // 상태 탭 카드 안쪽 여백과 같음
          ),
        ),
      ),
    );

StatusTierSlab _slab(
        {String tier = '월드클래스1부감독',
        String score = '2,157',
        int? scoreDelta,
        int? rankDelta,
        String rank = '',
        bool records = true,
        int count = 2,
        String protection = ''}) =>
    StatusTierSlab(
      tier: tier,
      score: score,
      rank: rank,
      showRank: rank.isNotEmpty,
      scoreDelta: scoreDelta,
      rankDelta: rankDelta,
      highestScore: '2,301',
      highestScoreTime: '12-21 21:44',
      protection: protection,
      recordUrls: records
          ? [
              for (var n = 1; n <= count; n++)
                'https://example.invalid/api/user/dashboard/record_image?username=u&key=abcdef0123456789&n=$n'
            ]
          : const [],
      recordSizes: records ? const [Size(205, 100), Size(380, 70)].sublist(0, count) : const [],
      recordHeaders: const {'Authorization': 'Bearer tok'},
    );

void main() {
  final captureDir = Platform.environment['SLAB_CAPTURE_DIR'];
  final png1 = Platform.environment['SLAB_RECORD_PNG1'];
  final png2 = Platform.environment['SLAB_RECORD_PNG2'];
  final first = png1 != null ? File(png1).readAsBytesSync() : _dotPng;
  final second = png2 != null ? File(png2).readAsBytesSync() : _dotPng;

  test('현재 점수와 순위가 해당 판독값과 같은 항목만 직전 경기 변화를 보여 준다', () {
    const view = {'score_after': 2864, 'rank_after': 1130, 'score_delta': 31, 'rank_delta': 0, 'show_rank': true};
    expect(statusRankDelta(view, 'score', '2,864점'), 31);
    expect(statusRankDelta(view, 'rank', '1,130위'), 0);
    expect(statusRankDelta(view, 'rank', '1,140위'), isNull);
    expect(statusRankDelta({...view, 'show_rank': false}, 'rank', '1130'), isNull);
    expect(statusRankDelta({...view, 'placement': true}, 'score', '2864'), isNull);
    expect(statusRankDelta({...view, 'score_delta': null}, 'score', '2864'), isNull);
    expect(statusRankDelta(null, 'score', '2864'), isNull);
    expect(statusRankDelta({'score_delta': 31}, 'score', '2864'), isNull);
  });

  test('그릴 크기: 비율을 지키고 원본보다 키우지 않는다', () {
    const sources = [Size(205, 100), Size(380, 70)];
    final sizes = StatusTierSlab.recordDrawSizes(sources, 190, 104);
    // 아래 그림(막대)은 폭 190까지, 위 그림(전적 칸)은 남은 높이
    expect(sizes[1].width, closeTo(190, 0.01));
    expect(sizes[1].height, closeTo(35, 0.01));
    expect(sizes[0].height, closeTo(63, 0.01));
    expect(sizes[0].width / sizes[0].height, closeTo(205 / 100, 0.001));
    expect(sizes[1].width / sizes[1].height, closeTo(380 / 70, 0.001));
    expect(sizes[0].height + 6 + sizes[1].height, lessThanOrEqualTo(104.001));
    // 자리가 넉넉해도 원본보다 크게 그리지 않는다
    final big = StatusTierSlab.recordDrawSizes(const [Size(60, 20), Size(58, 22)], 190, 104);
    expect(big, const [Size(60, 20), Size(58, 22)]);
    // 한 장만 있을 때
    final one = StatusTierSlab.recordDrawSizes(const [Size(380, 70)], 190, 104);
    expect(one.single.width, closeTo(190, 0.01));
    expect(StatusTierSlab.recordDrawSizes(const [], 190, 104), isEmpty);
  });

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('폭 $width 직전 경기의 각 증감은 수치 아래에 표시하고 대기실 그림을 가리지 않는다', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await HttpOverrides.runZoned(() async {
        await tester.pumpWidget(_app(_slab(tier: '챔피언스감독', records: false, rank: '12,345',
            scoreDelta: 31, rankDelta: -1500)));
        expect(tester.getTopLeft(find.text('▲31점')).dy, greaterThan(tester.getBottomLeft(find.text('2,157')).dy));
        expect(tester.getTopLeft(find.text('▼1,500위')).dy, greaterThan(tester.getBottomLeft(find.text('12,345')).dy));
        expect(tester.getSize(find.text('2,157')).height, tester.getSize(find.text('12,345')).height);
        await tester.pumpWidget(_app(_slab(tier: '챔피언스감독', records: false, rank: '1130', rankDelta: 0)));
        expect(find.text('0위'), findsOneWidget);
        expect(find.text('0점'), findsNothing);
        await tester.pumpWidget(_app(_slab(scoreDelta: -18, protection: '보호날')));
        final delta = tester.getRect(find.text('▼18점'));
        expect(delta.right, lessThan(tester.getRect(find.byType(Image).last).left));
        expect(tester.getRect(find.text('보호날')).bottom, lessThan(tester.getRect(find.text('랭킹 점수')).top));
        expect(tester.takeException(), isNull);
      }, createHttpClient: (_) => _Client(_Overrides(first, second)));
    });

    testWidgets('등급 판 — 폭 $width 에서 넘침 없음 (그림 2장 · 1장 · 없음 · 다섯 자리 점수)', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await HttpOverrides.runZoned(() async {
        for (final slab in [
          _slab(),
          _slab(count: 1),
          _slab(records: false),
          _slab(score: '12,345'),
          _slab(tier: '슈퍼챌린저감독'),
          _slab(protection: '보호날'),
          _slab(protection: '강등날', records: false),
        ]) {
          await tester.pumpWidget(_app(slab));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('랭킹 점수'), findsOneWidget);
          expect(find.text('최고 점수'), findsOneWidget);
          expect(find.text('순위'), findsNothing);
        }
      }, createHttpClient: (_) => _Client(_Overrides(first, second)));
    });
  }

  testWidgets('그림 자리 크기와 받을 때 붙이는 로그인 정보', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    _requested.clear();
    _sentHeaders.clear();
    // 앞 시험에서 같은 주소를 이미 받아 뒀으면 다시 요청하지 않으므로 그림 보관함을 비운다
    imageCache.clear();
    imageCache.clearLiveImages();
    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(_app(_slab()));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final images = tester.widgetList<Image>(find.byType(Image)).where((image) => image.image is NetworkImage).toList();
      expect(images.length, 2);
      // 위 그림은 아래 그림보다 좁고 높다. 둘 다 등급 판 안에 들어간다.
      final upper = tester.getSize(find.byWidget(images[0]));
      final lower = tester.getSize(find.byWidget(images[1]));
      expect(upper.width, lessThan(lower.width));
      expect(upper.height, greaterThan(lower.height));
      expect(upper.width / upper.height, closeTo(2.05, 0.01));
      expect(lower.width / lower.height, closeTo(380 / 70, 0.01));
      final slabRect = tester.getRect(find.byType(StatusTierSlab));
      for (final image in images) {
        final rect = tester.getRect(find.byWidget(image));
        expect(rect.left, greaterThanOrEqualTo(slabRect.left));
        expect(rect.right, lessThanOrEqualTo(slabRect.right));
        expect(rect.top, greaterThanOrEqualTo(slabRect.top));
        expect(rect.bottom, lessThanOrEqualTo(slabRect.bottom));
      }
      // 등급 이름·랭킹 점수가 그림과 겹치지 않는다
      final upperRect = tester.getRect(find.byWidget(images[0]));
      final lowerRect = tester.getRect(find.byWidget(images[1]));
      expect(tester.getRect(find.text('월드클래스1부감독')).right, lessThanOrEqualTo(upperRect.left));
      // 등급 이름은 줄임표로 잘리지 않고 한 줄에 다 들어간다
      final nameBox = tester.renderObject<RenderParagraph>(find.text('월드클래스1부감독'));
      expect(nameBox.didExceedMaxLines, isFalse);
      expect(tester.getRect(find.text('2,157')).right, lessThanOrEqualTo(lowerRect.left));
      expect(_requested.length, 2);
      expect(_requested.every((url) => url.contains('key=abcdef0123456789')), isTrue);
      expect(_sentHeaders['Authorization'], 'Bearer tok');
    }, createHttpClient: (_) => _Client(_Overrides(first, second)));
  });

  if (captureDir != null) {
    for (final width in [360.0, 412.0]) {
      testWidgets('화면 저장 — 폭 $width', (tester) async {
        await tester.runAsync(() async {
          // 시험 기본 글꼴은 글자가 전부 네모라, 실제 한글 글꼴을 기본 글꼴 이름으로 올려 그린다
          final fonts = <String, List<String>>{
            'Roboto': [r'C:\Windows\Fonts\malgun.ttf', r'C:\Windows\Fonts\malgunbd.ttf'],
            kStatusNumFont: ['assets/fonts/BarlowCondensed-Medium.ttf', 'assets/fonts/BarlowCondensed-SemiBold.ttf'],
            'MaterialIcons': [
              '${Platform.environment['FLUTTER_ROOT']}\\bin\\cache\\artifacts\\material_fonts\\MaterialIcons-Regular.otf'
            ],
          };
          for (final entry in fonts.entries) {
            final loader = FontLoader(entry.key);
            for (final path in entry.value) {
              if (!File(path).existsSync()) continue;
              loader.addFont(Future.value(ByteData.view(Uint8List.fromList(File(path).readAsBytesSync()).buffer)));
            }
            await loader.load();
          }
        });
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await HttpOverrides.runZoned(() async {
          await tester.pumpWidget(_app(
            Column(
              children: [
                _slab(),
                const SizedBox(height: 14),
                _slab(tier: '챔피언스감독', records: false, score: '2,864', rank: '1,130', scoreDelta: 31, rankDelta: 115),
                const SizedBox(height: 14),
                _slab(score: '12,345', protection: '보호날', scoreDelta: -18),
                const SizedBox(height: 14),
                _slab(records: false, protection: '보호날', scoreDelta: 0),
              ],
            ),
            boundaryKey: key,
          ));
          for (var i = 0; i < 5; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
            await tester.pump();
          }
          expect(tester.takeException(), isNull);
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$captureDir/app_slab_${width.toInt()}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }, createHttpClient: (_) => _Client(_Overrides(first, second)));
      });
    }
  }
}
