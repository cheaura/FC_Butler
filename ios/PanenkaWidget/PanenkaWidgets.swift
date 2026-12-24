import AppIntents
import SwiftUI
import WidgetKit

// 위젯 등록 · 새로고침 · 계정 고르기 (2026-12-23)
//   홈 화면: 작은 · 가로 · 큰 (한 위젯에서 크기를 고른다)
//   잠금 화면: 네모 둘(경기 점수 · 승률 / 랭킹 점수 · 순위), 동그라미 둘(승률 / 경기 수 · 순위)
//   계정이 여럿이면 위젯을 길게 눌러 "위젯 편집"에서 계정을 고른다. 계정별 위젯을 겹쳐 두면 위아래로 넘겨 본다.
//   매크로 계정이 아니면(2026-12-24) 같은 위젯들이 감독명 랭킹을 그린다 — 홈 화면 3크기, 잠금 화면은
//   네모 둘(시즌 승률 · 전적 / 랭킹 점수 · 순위), 동그라미 둘(승률 / 순위).
//   앱에서 지정한 감독이 여럿(최대 3명)이면 "위젯 편집"에서 보여 줄 감독을 고른다 — 계정 고르기와 같은 자리.
//   홈 화면 위젯은 계정 · 감독이 둘 이상이면 위젯 안의 넘김 버튼(2026-12-24)으로 다음 것을 바로 본다.
//   (iOS 위젯은 손가락으로 밀어 넘기는 동작을 받지 못해 버튼으로 만든다. 잠금 화면 위젯은 누르면 새로고침이라 "위젯 편집"으로 고른다.)

@main
struct PanenkaWidgetBundle: WidgetBundle {
    var body: some Widget {
        PanenkaHomeWidget()
        PanenkaLockScoreWidget()
        PanenkaLockRankWidget()
        PanenkaLockRateWidget()
        PanenkaLockCountWidget()
    }
}

// ───────────────────────────────────────────── 계정 고르기 · 새로고침

struct AccountEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "계정 · 감독"
    static var defaultQuery = AccountQuery()
    /// 계정 이름(매크로 계정) 또는 감독 키 "모드|감독명"(감독명 랭킹). 빈 글자는 맨 앞의 것(주 계정 · 첫 번째 감독)을 뜻한다
    var id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(label)") }

    /// 고르는 목록에 보이는 이름
    var label: String {
        if id.isEmpty {
            let macro = WidgetStore.defaults.map { WidgetStore.isMacro($0) } ?? true
            return macro ? "주 계정" : "첫 번째 감독"
        }
        // 감독 키("manager|버틀러")는 "버틀러 · 감독모드"로 보여 준다
        if let bar = id.firstIndex(of: "|"), let mode = WidgetStore.modeLabels[String(id[..<bar])] {
            return String(id[id.index(after: bar)...]) + " · " + mode
        }
        return id
    }

    static let primary = AccountEntity(id: "")
}

struct AccountQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [AccountEntity] {
        identifiers.map { AccountEntity(id: $0) }
    }

    func suggestedEntities() async throws -> [AccountEntity] {
        var snap = WidgetStore.load()
        if !snap.managers.isEmpty {
            // 매크로 계정이 아님 — 앱에서 지정한 감독들 (지정하지 않았으면 고를 것이 없다)
            return [AccountEntity.primary] + snap.managers.filter { !$0.key.isEmpty }.map { AccountEntity(id: $0.key) }
        }
        if snap.accounts.isEmpty { snap = await WidgetStore.refresh() }
        return [AccountEntity.primary] + snap.accounts.map { AccountEntity(id: $0.name) }
    }

    /// 고르지 않았을 때의 기본값: 맨 앞의 것 (주 계정 · 첫 번째 감독)
    func defaultResult() async -> AccountEntity? { AccountEntity.primary }
}

struct SelectAccountIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "보여 줄 계정 · 감독 고르기"
    static var description = IntentDescription("위젯에 보여 줄 계정(매크로 계정) 또는 감독(앱에서 지정한 감독)을 고릅니다. 고르지 않으면 맨 앞의 것이 보입니다.")

    @Parameter(title: "계정 · 감독")
    var account: AccountEntity?

    /// 고른 계정 이름 또는 감독 키 (맨 앞의 것이면 nil)
    var accountName: String? {
        guard let id = account?.id, !id.isEmpty else { return nil }
        return id
    }
}

/// 새로고침 버튼: 저장해 둔 값을 버리고 모든 위젯이 새 값을 받게 한다
struct RefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "새로고침"
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        // 그 자리에서 서버에 묻고 결과 안내를 적어 둔 뒤 다시 그리게 한다(다시 그릴 때는 방금 받은 값을 그대로 쓴다)
        await WidgetStore.refreshByUser()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// 다음 계정 · 감독 버튼: 이 위젯만 한 칸 넘긴다 (끝에서 누르면 처음으로)
struct NextAccountIntent: AppIntent {
    static var title: LocalizedStringResource = "다음 계정 보기"
    static var isDiscoverable: Bool = false

    @Parameter(title: "위젯 자리")
    var slot: String

    init() {}

    init(slot: String) {
        self.slot = slot
    }

    func perform() async throws -> some IntentResult {
        WidgetStore.advance(slot: slot)
        WidgetCenter.shared.reloadTimelines(ofKind: "PanenkaHome")
        return .result()
    }
}

// ───────────────────────────────────────────── 값 공급

struct PanenkaEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
    let accountName: String?
    var slot: String = ""   // 넘김 버튼이 쓰는 이 위젯의 자리 이름
    var shift: Int = 0      // 넘김 버튼으로 넘긴 칸 수

    /// 지금 보여 줄 것의 이름: 위젯 편집에서 고른 것에서 넘긴 칸 수만큼 뒤
    var shownName: String? { snap.switched(picked: accountName, shift: shift)?.key ?? accountName }
    var account: WidgetAccount? { snap.account(named: shownName) }
    /// 그릴 감독 (매크로 계정이면 nil)
    var manager: WidgetManager? { snap.manager(picked: shownName) }
    /// 넘김 버튼에 넘길 값 (넘겨 볼 것이 하나뿐이면 count가 0 — 버튼을 그리지 않는다)
    var switchInfo: SwitchInfo {
        guard !slot.isEmpty, let now = snap.switched(picked: accountName, shift: shift) else { return SwitchInfo() }
        return SwitchInfo(slot: slot, index: now.index, count: snap.switchKeys.count)
    }
}

struct PanenkaProvider: AppIntentTimelineProvider {
    /// 넘김 버튼용 자리 이름: 위젯 편집에서 고른 것 + 크기. 홈 화면 위젯에만 붙인다(잠금 화면 위젯은 넘김 버튼이 없다).
    private func slot(_ configuration: SelectAccountIntent, _ context: Context) -> String {
        switch context.family {
        case .systemSmall: return (configuration.accountName ?? "") + "#small"
        case .systemMedium: return (configuration.accountName ?? "") + "#medium"
        case .systemLarge: return (configuration.accountName ?? "") + "#large"
        default: return ""
        }
    }

    func placeholder(in context: Context) -> PanenkaEntry {
        PanenkaEntry(date: Date(), snap: .sample, accountName: nil)
    }

    func snapshot(for configuration: SelectAccountIntent, in context: Context) async -> PanenkaEntry {
        // 위젯 고르는 화면에서는 예시를, 그 밖에는 저장해 둔 값을 보여 준다
        var snap = WidgetStore.load()
        if context.isPreview {
            if let manager = snap.manager(picked: configuration.accountName) {
                if manager.state != .ranked { snap.managers = [.sample] }
            } else if snap.accounts.isEmpty {
                snap = .sample
            }
        }
        let slot = context.isPreview ? "" : slot(configuration, context)
        return PanenkaEntry(date: Date(), snap: snap, accountName: configuration.accountName,
                            slot: slot, shift: slot.isEmpty ? 0 : WidgetStore.shift(slot: slot))
    }

    func timeline(for configuration: SelectAccountIntent, in context: Context) async -> Timeline<PanenkaEntry> {
        // 넘김 버튼을 막 눌렀을 때는 서버에 다시 묻지 않고 저장해 둔 값으로 바로 그린다
        let snap = WidgetStore.switchedJustNow ? WidgetStore.load() : await WidgetStore.refresh()
        let slot = slot(configuration, context)
        let shift = slot.isEmpty ? 0 : WidgetStore.shift(slot: slot)
        let entry = PanenkaEntry(date: Date(), snap: snap, accountName: configuration.accountName, slot: slot, shift: shift)
        var entries = [entry]
        // 새로고침을 막 눌렀으면: 지금은 결과 안내를 보이고, 몇 초 뒤에는 평소 모습(받은 시각)으로 돌아간다
        if let note = WidgetStore.activeNote() {
            var noted = snap
            noted.note = note.text
            noted.noteShort = note.short
            entries = [
                PanenkaEntry(date: Date(), snap: noted, accountName: configuration.accountName, slot: slot, shift: shift),
                PanenkaEntry(date: note.until, snap: snap, accountName: configuration.accountName, slot: slot, shift: shift),
            ]
        }
        // 다음 자동 갱신 희망 시각 — 실제 시각은 iOS가 정한다(자주 보는 위젯일수록 자주)
        return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(15 * 60)))
    }
}

// ───────────────────────────────────────────── 홈 화면 위젯

struct HomeEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PanenkaEntry

    var body: some View {
        let account = entry.account
        let manager = entry.manager
        Group {
            if let manager = manager {
                // 매크로 계정이 아님 — 감독명 랭킹
                if manager.state != .ranked {
                    ManagerNoticeView(manager: manager, small: family == .systemSmall)
                } else {
                    switch family {
                    case .systemSmall: ManagerSmallView(manager: manager)
                    case .systemLarge: ManagerLargeView(manager: manager)
                    default: ManagerMediumView(manager: manager)
                    }
                }
            } else if let account = account {
                switch family {
                case .systemSmall: SmallView(snap: entry.snap, account: account)
                case .systemLarge: LargeView(snap: entry.snap, account: account)
                default: MediumView(snap: entry.snap, account: account)
                }
            } else {
                NoticeView(snap: entry.snap, small: family == .systemSmall)
            }
        }
        .environment(\.switchInfo, entry.switchInfo)
        .environment(\.refreshNote, entry.snap.note)
        .containerBackground(for: .widget) {
            if let manager = manager {
                if manager.state == .ranked && family == .systemSmall {
                    Band(colors: Palette.manager(manager))
                } else {
                    Palette.base
                }
            } else if let account = account, family == .systemSmall {
                Band(colors: Palette.tier(account.tierKey))
            } else {
                Palette.base
            }
        }
    }
}

struct PanenkaHomeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PanenkaHome", intent: SelectAccountIntent.self, provider: PanenkaProvider()) { entry in
            HomeEntryView(entry: entry)
        }
        .configurationDisplayName("랭킹 현황")
        .description("랭킹 점수와 순위, 승률, 전적을 보여 줍니다. 매크로 실행 중에는 지금 경기 점수가 나옵니다.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// ───────────────────────────────────────────── 잠금 화면 위젯

/// 잠금 화면 위젯 공통 틀: 누르면 그 자리에서 새로고침된다
struct LockFrame<Content: View>: View {
    var padded = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Button(intent: RefreshIntent()) {
                Group {
                    if padded {
                        content()
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(AccessoryWidgetBackground().clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)))
                    } else {
                        content()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

struct PanenkaLockScoreWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PanenkaLockScore", intent: SelectAccountIntent.self, provider: PanenkaProvider()) { entry in
            LockFrame {
                if let manager = entry.manager {
                    ManagerLockRateRectView(manager: manager)
                } else {
                    LockScoreView(account: entry.account, needLogin: entry.snap.needLogin)
                }
            }
        }
        .configurationDisplayName("경기 점수 · 승률")
        .description("매크로 실행 중에는 지금 경기 점수와 시간을, 그 밖에는 시즌 승률과 전적을 보여 줍니다.")
        .supportedFamilies([.accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct PanenkaLockRankWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PanenkaLockRank", intent: SelectAccountIntent.self, provider: PanenkaProvider()) { entry in
            LockFrame {
                if let manager = entry.manager {
                    ManagerLockRankView(manager: manager)
                } else {
                    LockRankView(account: entry.account, needLogin: entry.snap.needLogin)
                }
            }
        }
        .configurationDisplayName("랭킹 점수 · 순위")
        .description("랭킹 점수와 순위를 보여 줍니다.")
        .supportedFamilies([.accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct PanenkaLockRateWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PanenkaLockRate", intent: SelectAccountIntent.self, provider: PanenkaProvider()) { entry in
            LockFrame(padded: false) {
                if let manager = entry.manager {
                    ManagerLockRateView(manager: manager)
                } else {
                    LockRateView(account: entry.account)
                }
            }
        }
        .configurationDisplayName("승률")
        .description("승률을 고리로 보여 줍니다.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct PanenkaLockCountWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PanenkaLockCount", intent: SelectAccountIntent.self, provider: PanenkaProvider()) { entry in
            LockFrame(padded: false) {
                if let manager = entry.manager {
                    ManagerLockRankCircleView(manager: manager)
                } else {
                    LockCountView(account: entry.account)
                }
            }
        }
        .configurationDisplayName("경기 수 · 순위")
        .description("매크로 계정은 전적의 경기 수를, 그 밖에는 랭킹 순위를 보여 줍니다.")
        .supportedFamilies([.accessoryCircular])
    }
}
