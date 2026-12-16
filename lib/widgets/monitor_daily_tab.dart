// 모니터 '일별' 탭 (2026-12-16) — 매크로 계정의 날짜별 승률·채굴 FC를 월 달력으로 본다.
// 검색 탭 '일별'과 같은 달력 위젯(daily_calendar.dart)을 그대로 쓰고,
// 자료는 웹 대시보드 일별 탭과 같은 /api/user/daily-calendar 에서 받는다 (감독명 검색 없이 내 계정 바로 조회).
import 'package:flutter/material.dart';
import '../providers/theme_provider.dart';
import '../services/api_service.dart';
import 'daily_calendar.dart';
import 'pill_tabs.dart';

class MonitorDailyTab extends StatefulWidget {
  /// 조회할 매크로 계정 (본계정 또는 연동 계정)
  final String username;

  /// 탭 맨 위에 둘 위젯 — 모니터의 계정 선택 줄 (연동 계정이 없으면 빈 위젯)
  final Widget? header;

  const MonitorDailyTab({Key? key, required this.username, this.header}) : super(key: key);

  @override
  State<MonitorDailyTab> createState() => _MonitorDailyTabState();
}

class _MonitorDailyTabState extends State<MonitorDailyTab> with AutomaticKeepAliveClientMixin {
  static const List<String> _modeKeys = ['manager', '1vs1'];
  static const List<String> _modeLabels = ['감독모드', '1vs1'];

  final ApiService _api = ApiService();
  final Map<String, Map<String, dynamic>> _cache = {}; // '모드|YYYY-MM' → 서버 응답
  int _modeIndex = 0;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _selected; // 선택한 날짜 'YYYY-MM-DD'
  bool _loading = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  String get _monthKey => '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
  String get _cacheKey => '${_modeKeys[_modeIndex]}|$_monthKey';
  Map<String, dynamic>? get _current => _cache[_cacheKey];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    if (widget.username.isEmpty) return;
    final key = _cacheKey;
    final monthKey = _monthKey;
    final mode = _modeKeys[_modeIndex];
    // 달·모드별로 한 번만 조회 — 다시 받는 것은 당겨서 새로고침할 때만
    if (!force && _cache[key] != null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await _api.getDailyCalendar(widget.username, mode, monthKey);
    if (!mounted) return;
    setState(() {
      // 응답을 기다리는 사이 달·모드를 바꿨으면 화면 상태는 건드리지 않고 받은 값만 보관한다
      final stillCurrent = key == _cacheKey;
      if (res['success'] == true) {
        _cache[key] = res;
        if (stillCurrent) {
          final days = (res['days'] as List? ?? []).map((e) => e['date']?.toString()).toSet();
          final today = dailyTodayKey();
          if (_selected == null || !days.contains(_selected)) {
            _selected = days.contains(today) ? today : null;
          }
        }
      } else if (stillCurrent) {
        _error = res['error']?.toString() ?? '일별 기록을 불러오지 못했습니다.';
      }
      if (stillCurrent) _loading = false;
    });
  }

  void _shiftMonth(int delta) {
    final now = DateTime.now();
    final next = DateTime(_month.year, _month.month + delta);
    if (next.year > now.year || (next.year == now.year && next.month > now.month)) return; // 미래 달은 없음
    setState(() {
      _month = next;
      _selected = null;
      _loading = false;
      _error = null;
    });
    _load();
  }

  void _setMode(int index) {
    if (index == _modeIndex) return;
    setState(() {
      _modeIndex = index;
      _selected = null;
      _loading = false;
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tokens = PanenkaTokens.of(context);
    final now = DateTime.now();
    final isCurrentMonth = _month.year == now.year && _month.month == now.month;
    final raw = _current;

    final children = <Widget>[
      if (widget.header != null) widget.header!,
      PillTabs(labels: _modeLabels, selectedIndex: _modeIndex, onSelected: _setMode),
      const SizedBox(height: 4),
      // 월 이동 (검색 탭 일별과 같은 모양)
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: '이전 달',
            onPressed: () => _shiftMonth(-1),
          ),
          Text('${_month.year}년 ${_month.month}월',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: '다음 달',
            onPressed: isCurrentMonth ? null : () => _shiftMonth(1),
          ),
        ],
      ),
    ];

    if (raw == null) {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: _loading
              ? const CircularProgressIndicator()
              : Text(_error ?? '일별 기록을 불러오지 못했습니다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: tokens.mute)),
        ),
      ));
      if (!_loading) {
        children.add(Center(
          child: TextButton.icon(
            onPressed: () => _load(force: true),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('다시 시도'),
          ),
        ));
      }
    } else {
      final data = DailyMonthData.fromJson(raw);
      final sel = _selected != null ? data.days[_selected!] : null;
      final source = raw['data_source']?.toString();
      final note = source == 'client_record'
          ? '※ 넥슨 전적 데이터가 없어 매크로가 보낸 경기 기록으로 집계했습니다 (감독모드만).'
          : (source == 'none' ? '※ 이 계정의 전적 데이터가 아직 없습니다.' : '');
      children.addAll([
        DailyCalendar(
          data: data,
          selected: _selected,
          onPick: (key) => setState(() => _selected = key),
        ),
        const SizedBox(height: 6),
        const DailyLegend(),
        if (sel != null)
          DailyDetailCard(
            day: sel,
            isToday: sel.date == dailyTodayKey(),
            isBestFc: sel.date == data.bestFcDate,
            isBestWr: sel.date == data.bestWinrateDate,
          )
        else
          const SizedBox(height: 10),
        DailySummaryTiles(data: data),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(note, style: TextStyle(fontSize: 11, color: tokens.mute)),
        ],
      ]);
    }

    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: children,
      ),
    );
  }
}
