import AppIntents
import SwiftUI
import WidgetKit

// 위젯 화면 (2026-12-23)
//   매크로 미니모드와 같은 색 체계: 어두운 바탕 + 등급 색 빗금 판 + 등급 강조색.

struct TierColors {
    let top: Color
    let mid: Color
    let bottom: Color
    let ink: Color      // 판 위 글자색
    let accent: Color   // 강조색
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

enum Palette {
    static let base = Color(hex: 0x131217)
    static let mute = Color(hex: 0xA6A3B0)
    static let lose = Color(hex: 0xE0706F)

    static func tier(_ key: String) -> TierColors {
        switch key {
        case "슈퍼챔피언스": return TierColors(top: Color(hex: 0x1C1812), mid: Color(hex: 0x16130F), bottom: Color(hex: 0x0C0C0B), ink: Color(hex: 0xF5E5AD), accent: Color(hex: 0xE9C766))
        case "챔피언스": return TierColors(top: Color(hex: 0x54295B), mid: Color(hex: 0x472250), bottom: Color(hex: 0x31173C), ink: Color(hex: 0xF2DEF0), accent: Color(hex: 0xDE93EC))
        case "마스터": return TierColors(top: Color(hex: 0x127040), mid: Color(hex: 0x0E5E35), bottom: Color(hex: 0x093D21), ink: Color(hex: 0x8CF0B4), accent: Color(hex: 0x63E59D))
        case "월드클래스": return TierColors(top: Color(hex: 0x38296E), mid: Color(hex: 0x2E225F), bottom: Color(hex: 0x1E1745), ink: Color(hex: 0xD8D2F5), accent: Color(hex: 0xAC9FFF))
        case "프로": return TierColors(top: Color(hex: 0x86571A), mid: Color(hex: 0x714815), bottom: Color(hex: 0x4A2E0C), ink: Color(hex: 0xF7DB80), accent: Color(hex: 0xF6BC52))
        case "챌린저": return TierColors(top: Color(hex: 0x1E736D), mid: Color(hex: 0x19605B), bottom: Color(hex: 0x123F3B), ink: Color(hex: 0xC9F5EA), accent: Color(hex: 0x55DCCD))
        default: return TierColors(top: Color(hex: 0x243C3D), mid: Color(hex: 0x1E3334), bottom: Color(hex: 0x142425), ink: Color(hex: 0xFCFCF7), accent: Color(hex: 0x9AD8D2))
        }
    }
}

/// 숫자용 글꼴 (앱·매크로와 같은 Barlow Condensed)
func numFont(_ size: CGFloat) -> Font { .custom("BarlowCondensed-SemiBold", fixedSize: size) }

func bodyFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }

// ───────────────────────────────────────────── 공통 조각

/// 등급 색 판: 세로 그라데이션 + 오른쪽 위로 올라가는 빗금
struct Band: View {
    let colors: TierColors

    var body: some View {
        LinearGradient(
            stops: [.init(color: colors.top, location: 0), .init(color: colors.mid, location: 0.5), .init(color: colors.bottom, location: 1)],
            startPoint: .top, endPoint: .bottom
        )
        .overlay(
            Canvas { context, size in
                var path = Path()
                var x = -size.height - 16
                while x < size.width + 16 {
                    path.move(to: CGPoint(x: x, y: size.height + 2))
                    path.addLine(to: CGPoint(x: x + size.height + 4, y: -2))
                    x += 16
                }
                context.stroke(path, with: .color(.white.opacity(0.05)), lineWidth: 5.7)
            }
        )
        .clipped()
    }
}

/// 상태 점: 돌고 있으면 채운 점, 아니면 빈 점
struct Lamp: View {
    let account: WidgetAccount
    let colors: TierColors

    var body: some View {
        if account.online && account.running {
            Circle().fill(colors.accent).frame(width: 7, height: 7)
        } else {
            Circle().strokeBorder(colors.ink, lineWidth: 2).frame(width: 7, height: 7)
        }
    }
}

/// 새로고침 버튼 — 누르면 위젯이 그 자리에서 새 값을 받아 온다
struct RefreshButton: View {
    var size: CGFloat = 24
    var color: Color = .white

    var body: some View {
        Button(intent: RefreshIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: size * 0.5, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.white.opacity(0.14)))
                .frame(width: size + 14, height: size + 12)   // 누르는 자리는 그림보다 넉넉하게
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("새로고침")
    }
}

/// "12승 3무 5패" — 숫자는 굵고 밝게
func recordText(_ account: WidgetAccount, size: CGFloat, number: Color = .white) -> Text {
    let n = { (value: Int) in Text("\(value)").font(bodyFont(size, .bold)).foregroundColor(number) }
    let l = { (label: String) in Text(label).font(bodyFont(size)) }
    return n(account.wins) + l("승 ") + n(account.draws) + l("무 ") + n(account.losses) + l("패")
}

/// 감독명 아래 큰 점수 두 개와 가운데 점 두 개
struct ScoreRow: View {
    let match: WidgetMatch
    var nameSize: CGFloat = 13
    var scoreSize: CGFloat = 50

    private func side(_ name: String, _ score: Int) -> some View {
        VStack(spacing: 0) {
            Text(name).font(bodyFont(nameSize, .bold)).lineLimit(1)
            Text("\(score)").font(numFont(scoreSize)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        HStack(spacing: 0) {
            side(match.myName, match.myScore)
            VStack(spacing: 7) {
                Circle().fill(Color.white.opacity(0.45)).frame(width: 5, height: 5)
                Circle().fill(Color.white.opacity(0.45)).frame(width: 5, height: 5)
            }
            .padding(.top, nameSize + 4)
            side(match.oppName, match.oppScore)
        }
        .padding(.horizontal, 18)
    }
}

/// 경기 중이 아닐 때: 제목 · 설명, 오른쪽에 직전 경기
struct StateBlock: View {
    let account: WidgetAccount
    let accent: Color

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(account.stateTitle)
                    .font(bodyFont(21, .bold))
                    .foregroundStyle(account.running && account.online ? accent : .white)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if !account.stateSub.isEmpty {
                    Text(account.stateSub).font(bodyFont(12)).foregroundStyle(Palette.mute).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
            if let last = account.lastMatch {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("직전 경기").font(bodyFont(11)).foregroundStyle(Palette.mute)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(last.score.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ":", with: " : "))
                            .font(numFont(30)).foregroundStyle(.white)
                        Text(last.result).font(bodyFont(13, .bold))
                            .foregroundStyle(last.result == "패" ? Palette.lose : (last.result == "승" ? accent : Palette.mute))
                    }
                }
                .fixedSize()
            }
        }
        .padding(.horizontal, 16)
    }
}

/// 맨 아래 줄: 왼쪽 전적 · 승률, 오른쪽 갱신 시각과 새로고침 버튼
struct Foot: View {
    let snap: WidgetSnapshot
    let account: WidgetAccount?
    var showRecord = true

    var body: some View {
        HStack(spacing: 4) {
            if showRecord, let account = account {
                (Text("전적 ").font(bodyFont(11)) + recordText(account, size: 11)
                    + Text(account.total > 0 ? " · 승률 \(account.winRate)%" : "").font(bodyFont(11)))
                    .foregroundStyle(Palette.mute).lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            // 새로고침을 누른 직후에는 받은 시각 대신 결과 안내("21:40:07 확인" / "받지 못했습니다")를 잠깐 보인다
            if !snap.note.isEmpty {
                Text(snap.note).font(bodyFont(11, .bold)).foregroundStyle(.white).lineLimit(1).fixedSize()
            } else if !snap.fetchedAt.isEmpty {
                Text("\(snap.fetchedAt) 기준").font(bodyFont(11)).foregroundStyle(Palette.mute).lineLimit(1).fixedSize()
            }
            NextPill()
            RefreshButton()
        }
        .padding(.leading, 14).padding(.trailing, 4)
        .frame(height: 38)
    }
}

/// 가로 위젯 맨 위 띠: 상태 · 계정 이름과 랭킹 점수
struct Strip: View {
    let account: WidgetAccount
    let colors: TierColors

    var body: some View {
        HStack(spacing: 6) {
            Lamp(account: account, colors: colors)
            Text(account.stripLabel).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 6)
            // 자리가 모자라면 이름만 줄이고 점수는 끝까지 보여 준다
            HStack(spacing: 0) {
                Text(account.name).lineLimit(1)
                if !account.score.isEmpty {
                    Text(" · \(account.score)점").lineLimit(1).fixedSize()
                }
            }
        }
        .font(bodyFont(12, .bold))
        .foregroundStyle(colors.ink)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(Band(colors: colors))
    }
}

/// 0~120분 경기 흐름 줄: 내 골(채운 점) · 상대 골(빈 점) · 지금 위치
struct FlowBar: View {
    let match: WidgetMatch
    let accent: Color

    var body: some View {
        Canvas { context, size in
            let cy: CGFloat = 7
            let px = { (minute: Double) -> CGFloat in size.width * CGFloat(min(max(minute, 0), 120)) / 120 }
            var line = Path()
            line.move(to: CGPoint(x: 0, y: cy)); line.addLine(to: CGPoint(x: px(90), y: cy))
            context.stroke(line, with: .color(.white.opacity(0.24)), lineWidth: 2)
            var extra = Path()
            extra.move(to: CGPoint(x: px(90), y: cy)); extra.addLine(to: CGPoint(x: size.width, y: cy))
            context.stroke(extra, with: .color(.white.opacity(0.24)), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
            for tick in [45.0, 90.0] {
                var mark = Path()
                mark.move(to: CGPoint(x: px(tick), y: cy - 4)); mark.addLine(to: CGPoint(x: px(tick), y: cy + 4))
                context.stroke(mark, with: .color(.white.opacity(0.35)), lineWidth: 1)
            }
            let now = min(max(match.minute, 0), 120)
            if now > 0 {
                var done = Path()
                done.move(to: CGPoint(x: 0, y: cy)); done.addLine(to: CGPoint(x: px(now), y: cy))
                context.stroke(done, with: .color(accent), lineWidth: 3)
            }
            for minute in match.oppGoalMinutes {
                let rect = CGRect(x: px(minute) - 5, y: cy - 5, width: 10, height: 10)
                context.fill(Path(ellipseIn: rect), with: .color(Palette.base))
                context.stroke(Path(ellipseIn: rect.insetBy(dx: 1, dy: 1)), with: .color(Color(hex: 0xE9E7EE)), lineWidth: 2)
            }
            for minute in match.myGoalMinutes {
                context.fill(Path(ellipseIn: CGRect(x: px(minute) - 5, y: cy - 5, width: 10, height: 10)), with: .color(accent))
            }
            if now > 0 {
                var cursor = Path()
                cursor.move(to: CGPoint(x: px(now), y: 0)); cursor.addLine(to: CGPoint(x: px(now), y: 14))
                context.stroke(cursor, with: .color(.white), lineWidth: 2)
            }
            for (minute, anchor) in [(0.0, UnitPoint.leading), (45.0, .center), (90.0, .center), (120.0, .trailing)] {
                let label = Text("\(Int(minute))").font(bodyFont(10)).foregroundColor(Palette.mute)
                context.draw(label, at: CGPoint(x: px(minute), y: 23), anchor: anchor)
            }
        }
        .frame(height: 30)
        .padding(.horizontal, 20)
        .accessibilityLabel("경기 흐름 \(Int(match.minute))분, 내 골 \(match.myGoalMinutes.count)개, 상대 골 \(match.oppGoalMinutes.count)개")
    }
}

// ───────────────────────────────────────────── 홈 화면 위젯

// ───────────────────────────────────────────── 다음 계정 · 감독으로 넘기기 (2026-12-24)

/// 넘김 버튼이 쓰는 값: 이 위젯의 자리 이름, 지금 몇 번째인지, 모두 몇 개인지 (count가 2보다 작으면 버튼을 그리지 않는다)
struct SwitchInfo {
    var slot = ""
    var index = 0
    var count = 0
}

/// 새로고침을 누른 직후의 결과 안내 글자 (감독명 랭킹 위젯의 아래 줄이 쓴다. 평소에는 빈 글자)
private struct RefreshNoteKey: EnvironmentKey {
    static let defaultValue = ""
}

extension EnvironmentValues {
    var refreshNote: String {
        get { self[RefreshNoteKey.self] }
        set { self[RefreshNoteKey.self] = newValue }
    }
}

private struct SwitchInfoKey: EnvironmentKey {
    static let defaultValue = SwitchInfo()
}

extension EnvironmentValues {
    var switchInfo: SwitchInfo {
        get { self[SwitchInfoKey.self] }
        set { self[SwitchInfoKey.self] = newValue }
    }
}

/// 넘김 버튼 (가로 · 큰 위젯의 맨 아래 줄): "2/3 ›" — 누르면 다음 계정 · 감독
struct NextPill: View {
    @Environment(\.switchInfo) private var info

    var body: some View {
        if info.count > 1 {
            Button(intent: NextAccountIntent(slot: info.slot)) {
                HStack(spacing: 3) {
                    Text("\(info.index + 1)/\(info.count)").font(numFont(14))
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Capsule().fill(Color.white.opacity(0.14)))
                .frame(height: 36)                 // 누르는 자리는 그림보다 넉넉하게
                .padding(.horizontal, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("다음 계정 보기, \(info.count)개 가운데 \(info.index + 1)번째")
        }
    }
}

/// 작은 위젯의 이름 자리: 계정 · 감독이 둘 이상이면 이름 옆에 ›가 붙고, 누르면 다음 것으로 넘어간다
struct SwitchName: View {
    @Environment(\.switchInfo) private var info
    let name: String

    var body: some View {
        if info.count > 1 {
            Button(intent: NextAccountIntent(slot: info.slot)) {
                HStack(spacing: 3) {
                    Text(name).font(bodyFont(12, .bold)).lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .heavy))
                }
                .frame(height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(name), 다음 계정 보기")
        } else {
            Text(name).font(bodyFont(12, .bold)).lineLimit(1)
        }
    }
}

struct SmallView: View {
    let snap: WidgetSnapshot
    let account: WidgetAccount

    var body: some View {
        let colors = Palette.tier(account.tierKey)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                SwitchName(name: account.name)
                Spacer(minLength: 4)
                Lamp(account: account, colors: colors)
                Text(account.shortState).font(bodyFont(11, .medium)).lineLimit(1).fixedSize()
            }
            Spacer(minLength: 0)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(account.score.isEmpty ? "-" : account.score)
                    .font(numFont(46)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                if !account.score.isEmpty { Text("점").font(bodyFont(13, .bold)).fixedSize() }
            }
            Text([account.tierText, account.rank].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(bodyFont(12, .medium)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                recordText(account, size: 12).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                Text(snap.noteShort.isEmpty ? snap.fetchedAt : snap.noteShort)
                    .font(bodyFont(10, snap.noteShort.isEmpty ? .regular : .bold)).lineLimit(1).fixedSize()
                RefreshButton(size: 22, color: colors.ink)
            }
            .padding(.trailing, -10)
        }
        .foregroundStyle(colors.ink)
        .padding(.top, 14).padding(.leading, 14).padding(.trailing, 14).padding(.bottom, 6)
    }
}

struct MediumView: View {
    let snap: WidgetSnapshot
    let account: WidgetAccount

    var body: some View {
        let colors = Palette.tier(account.tierKey)
        VStack(spacing: 0) {
            Strip(account: account, colors: colors)
            Group {
                if let match = account.match {
                    ScoreRow(match: match)
                } else {
                    StateBlock(account: account, accent: colors.accent)
                }
            }
            .frame(maxHeight: .infinity)
            Foot(snap: snap, account: account)
        }
    }
}

struct LargeView: View {
    let snap: WidgetSnapshot
    let account: WidgetAccount

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value).font(numFont(26)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(bodyFont(11)).foregroundStyle(Palette.mute)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }

    var body: some View {
        let colors = Palette.tier(account.tierKey)
        let wins = account.recent.filter { $0 == "W" }.count
        let draws = account.recent.filter { $0 == "D" }.count
        let losses = account.recent.filter { $0 == "L" }.count
        VStack(spacing: 0) {
            // 등급 판: 계정 이름 · 등급 / 랭킹 점수 / 상태 / 순위
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text([account.name, account.tierText].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(bodyFont(12, .bold)).lineLimit(1)
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(account.score.isEmpty ? "-" : account.score).font(numFont(30)).foregroundStyle(.white)
                            .lineLimit(1).fixedSize()
                        if !account.score.isEmpty { Text("점").font(bodyFont(12, .bold)).fixedSize() }
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 5) {
                        Lamp(account: account, colors: colors)
                        Text(account.stripLabel).font(bodyFont(11, .bold)).lineLimit(1)
                    }
                    if !account.rank.isEmpty { Text(account.rank).font(bodyFont(12, .medium)) }
                }
                .fixedSize()
            }
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 16)
            .frame(height: 64)
            .background(Band(colors: colors))

            Spacer(minLength: 0)
            if let match = account.match {
                ScoreRow(match: match, scoreSize: 42)
                Spacer(minLength: 0)
                FlowBar(match: match, accent: colors.accent)
            } else {
                StateBlock(account: account, accent: colors.accent).frame(height: 96)
            }
            Spacer(minLength: 0)
            // 전적 칸 네 개
            HStack(spacing: 8) {
                tile("\(account.wins)", "승", colors.accent)
                tile("\(account.draws)", "무", .white)
                tile("\(account.losses)", "패", Palette.lose)
                tile(account.total > 0 ? "\(account.winRate)%" : "-", "승률", .white)
            }
            .padding(.horizontal, 14)
            Spacer(minLength: 0)
            // 최근 20경기
            VStack(spacing: 9) {
                HStack {
                    Text("최근 \(account.recent.count)경기").font(bodyFont(11)).foregroundStyle(Palette.mute)
                    Spacer()
                    (Text("\(wins)").font(bodyFont(11, .bold)).foregroundColor(colors.accent) + Text("승 ").font(bodyFont(11))
                        + Text("\(draws)").font(bodyFont(11, .bold)).foregroundColor(.white) + Text("무 ").font(bodyFont(11))
                        + Text("\(losses)").font(bodyFont(11, .bold)).foregroundColor(Palette.lose) + Text("패").font(bodyFont(11)))
                        .foregroundStyle(Palette.mute)
                }
                HStack(spacing: 0) {
                    ForEach(Array(account.recent.enumerated()), id: \.offset) { _, result in
                        Group {
                            if result == "W" {
                                Circle().fill(colors.accent)
                            } else if result == "L" {
                                Circle().fill(Palette.lose)
                            } else {
                                Circle().strokeBorder(Color(hex: 0xB9B6C2), lineWidth: 2)
                            }
                        }
                        .frame(width: 10, height: 10)
                        .frame(maxWidth: 16, alignment: .leading)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 10)
            }
            .padding(.horizontal, 16)
            Spacer(minLength: 0)
            Foot(snap: snap, account: account, showRecord: false)
        }
    }
}

/// 계정이 없을 때 (로그인 풀림 · 아직 받지 못함)
struct NoticeView: View {
    let snap: WidgetSnapshot
    let small: Bool

    var body: some View {
        let colors = Palette.tier("기타")
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle().strokeBorder(colors.ink, lineWidth: 2).frame(width: 7, height: 7)
                Text(snap.needLogin ? "연결 안 됨" : "Panenka").font(bodyFont(12, .bold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 14)
            .frame(height: small ? 30 : 36)
            .background(Band(colors: colors))
            VStack(alignment: .leading, spacing: 3) {
                Text(snap.needLogin ? (small ? "로그인 필요" : "로그인이 필요합니다") : (small ? "값 없음" : "아직 받은 값이 없습니다"))
                    .font(bodyFont(small ? 16 : 21, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Text(snap.needLogin ? "앱을 열어 다시 로그인해 주세요" : "새로고침을 눌러 주세요")
                    .font(bodyFont(small ? 10.5 : 12)).foregroundStyle(Palette.mute).lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            Foot(snap: small ? WidgetSnapshot(accounts: [], fetchedAt: "", needLogin: snap.needLogin) : snap, account: nil)
        }
    }
}

// ───────────────────────────────────────────── 잠금 화면 위젯 (한 가지 색으로 표시된다)

/// 네모 ①: 지금 경기 점수판 (감독명 아래 점수, 가운데에 경기 시간). 경기 중이 아니면 지금 상태.
struct LockScoreView: View {
    let account: WidgetAccount?
    let needLogin: Bool

    private func side(_ name: String, _ score: Int) -> some View {
        VStack(spacing: 0) {
            // 감독명은 길면 조금 줄여 더 많이 보이게 하고(그래도 넘치면 말줄임), 점수는 줄이지도 자르지도 않는다
            Text(name).font(bodyFont(11, .bold)).lineLimit(1).minimumScaleFactor(0.75)
            Text("\(score)").font(numFont(30)).lineLimit(1).fixedSize()
        }
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        if let account = account, let match = account.match {
            HStack(spacing: 2) {
                side(match.myName, match.myScore)
                VStack(spacing: 2) {
                    Circle().frame(width: 5, height: 5)
                    if match.phase == "승부차기" {
                        Text("승부").font(bodyFont(10, .medium))
                        Text("차기").font(bodyFont(10, .medium))
                    } else {
                        if !match.phase.isEmpty { Text(match.phase).font(bodyFont(10, .medium)).lineLimit(1) }
                        Text("\(Int(match.minute))분").font(bodyFont(10, .medium)).lineLimit(1)
                    }
                }
                .fixedSize()
                side(match.oppName, match.oppScore)
            }
        } else if let account = account {
            VStack(alignment: .leading, spacing: 3) {
                Text(account.name).font(bodyFont(11, .bold)).lineLimit(1)
                Text(account.stateTitle).font(bodyFont(16, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                if let last = account.lastMatch {
                    Text("직전 경기 \(last.score) \(last.result)").font(bodyFont(11, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                } else if !account.stateSub.isEmpty {
                    Text(account.stateSub).font(bodyFont(11, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("Panenka").font(bodyFont(11, .bold))
                Text(needLogin ? "로그인 필요" : "값 없음").font(bodyFont(16, .bold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 네모 ②: 랭킹 점수 · 순위 · 전적
struct LockRankView: View {
    let account: WidgetAccount?
    let needLogin: Bool

    var body: some View {
        if let account = account {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    // 점수와 "점"은 줄이지도 자르지도 않는다(2026-12-24: 순위가 없는 등급에서 옆의 긴 등급 이름에 밀려
                    // 점수가 "22…"로 잘렸다). 자리가 모자라면 옆의 순위·등급 이름이 작아지고, 그래도 모자라면 그쪽이 잘린다.
                    Text(account.score.isEmpty ? "-" : account.score).font(numFont(30)).lineLimit(1)
                        .fixedSize().layoutPriority(2)
                    if !account.score.isEmpty { Text("점").font(bodyFont(11, .bold)).fixedSize().layoutPriority(2) }
                    Spacer(minLength: 4)
                    Text(account.rank.isEmpty ? account.tierText : account.rank).font(bodyFont(11, .medium)).lineLimit(1)
                        .minimumScaleFactor(0.5).truncationMode(.tail)
                }
                (recordText(account, size: 11, number: .primary)
                    + Text(account.total > 0 ? " · \(account.winRate)%" : "").font(bodyFont(11, .medium)))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("Panenka").font(bodyFont(11, .bold))
                Text(needLogin ? "로그인 필요" : "값 없음").font(bodyFont(16, .bold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 동그라미 ①: 승률 고리
struct LockRateView: View {
    let account: WidgetAccount?

    var body: some View {
        let rate = account?.winRate ?? 0
        let has = (account?.total ?? 0) > 0
        ZStack {
            AccessoryWidgetBackground()
            Circle().stroke(Color.primary.opacity(0.28), lineWidth: 4).padding(4)
            Circle().trim(from: 0, to: CGFloat(rate) / 100)
                .stroke(Color.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(4)
            VStack(spacing: -1) {
                Text(has ? "\(rate)%" : "-").font(numFont(19)).lineLimit(1).minimumScaleFactor(0.7)
                Text("승률").font(bodyFont(9, .medium))
            }
        }
    }
}

/// 동그라미 ②: 경기 수 (전적의 승·무·패 합)
struct LockCountView: View {
    let account: WidgetAccount?

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -2) {
                Text(account.map { "\($0.total)" } ?? "-").font(numFont(26)).lineLimit(1).minimumScaleFactor(0.6)
                Text("경기").font(bodyFont(10, .medium))
            }
            .padding(.horizontal, 4)
        }
    }
}

// ───────────────────────────────────────────── 감독명 랭킹 (매크로 계정이 아닐 때 · 넥슨 랭킹 값) — 2026-12-24

extension Palette {
    /// 등급 색이 없을 때(랭킹 밖 · 찾을 수 없음 · 지정 안 함) 쓰는 무채색 판
    static let plain = TierColors(top: Color(hex: 0x3A3A44), mid: Color(hex: 0x30303A), bottom: Color(hex: 0x202028),
                                  ink: Color(hex: 0xE6E4EC), accent: Color(hex: 0xC9C6D2))

    static func manager(_ manager: WidgetManager) -> TierColors {
        (manager.state == .ranked && manager.tierKey != "기타") ? tier(manager.tierKey) : plain
    }
}

/// "2,800승 364무 2,568패" — 숫자는 굵고 밝게
func seasonText(_ manager: WidgetManager, size: CGFloat, number: Color = .white) -> Text {
    let n = { (value: String) in Text(value).font(bodyFont(size, .bold)).foregroundColor(number) }
    let l = { (label: String) in Text(label).font(bodyFont(size)) }
    return n(manager.wins) + l("승 ") + n(manager.draws) + l("무 ") + n(manager.losses) + l("패")
}

/// 맨 위 띠: 왼쪽 감독명 · 등급, 오른쪽 모드 (매크로용과 달리 켜짐 표시 점이 없다)
struct ManagerStrip: View {
    let left: String
    let right: String
    let colors: TierColors
    var height: CGFloat = 36

    var body: some View {
        HStack(spacing: 8) {
            Text(left).font(bodyFont(12, .bold)).lineLimit(1)
            Spacer(minLength: 0)
            if !right.isEmpty { Text(right).font(bodyFont(12, .medium)).lineLimit(1).fixedSize() }
        }
        .foregroundStyle(colors.ink)
        .padding(.horizontal, 14)
        .frame(height: height)
        .background(Band(colors: colors))
    }
}

/// 맨 아래 줄: 왼쪽 시즌 전적, 오른쪽 랭킹 기준 시각과 새로고침 버튼
struct ManagerFoot: View {
    let manager: WidgetManager
    var showRecord = true
    var showTime = true
    @Environment(\.refreshNote) private var note

    var body: some View {
        HStack(spacing: 4) {
            if showRecord && !manager.wins.isEmpty {
                seasonText(manager, size: 11).foregroundStyle(Palette.mute).lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            // 새로고침을 누른 직후에는 랭킹 기준 시각 대신 결과 안내를 잠깐 보인다
            if !note.isEmpty {
                Text(note).font(bodyFont(11, .bold)).foregroundStyle(.white).lineLimit(1).fixedSize()
            } else if showTime && !manager.asOf.isEmpty {
                Text("\(manager.asOf) 랭킹 기준").font(bodyFont(11)).foregroundStyle(Palette.mute).lineLimit(1).fixedSize()
            }
            NextPill()
            RefreshButton()
        }
        .padding(.leading, 14).padding(.trailing, 4)
        .frame(height: 38)
    }
}

struct ManagerSmallView: View {
    let manager: WidgetManager

    var body: some View {
        let colors = Palette.manager(manager)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                SwitchName(name: manager.name)
                Spacer(minLength: 4)
                Text(manager.modeLabel).font(bodyFont(11, .medium)).lineLimit(1).fixedSize()
            }
            Spacer(minLength: 0)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(manager.score.isEmpty ? "-" : manager.score)
                    .font(numFont(46)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                if !manager.score.isEmpty { Text("점").font(bodyFont(13, .bold)) }
            }
            Text([manager.tierText, manager.rank.isEmpty ? "" : manager.rank + "위"].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(bodyFont(12, .medium)).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                if !manager.winRate.isEmpty {
                    (Text("승률 ").font(bodyFont(12)) + Text(manager.winRate).font(bodyFont(12, .bold)).foregroundColor(.white))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 2)
                Text(manager.asOf).font(bodyFont(10)).lineLimit(1).fixedSize()
                RefreshButton(size: 22, color: colors.ink)
            }
            .padding(.trailing, -10)
        }
        .foregroundStyle(colors.ink)
        .padding(.top, 14).padding(.leading, 14).padding(.trailing, 14).padding(.bottom, 6)
    }
}

struct ManagerMediumView: View {
    let manager: WidgetManager

    var body: some View {
        let colors = Palette.manager(manager)
        VStack(spacing: 0) {
            ManagerStrip(left: [manager.name, manager.tierText].filter { !$0.isEmpty }.joined(separator: " · "),
                         right: manager.modeLabel, colors: colors)
            HStack(alignment: .center, spacing: 12) {
                // 왼쪽: 랭킹 점수 · 순위
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(manager.score.isEmpty ? "-" : manager.score).font(numFont(44)).lineLimit(1).minimumScaleFactor(0.6)
                        if !manager.score.isEmpty { Text("점").font(bodyFont(13, .bold)) }
                    }
                    .foregroundStyle(.white)
                    if !manager.rank.isEmpty {
                        Text(manager.rank + "위").font(bodyFont(13, .medium)).foregroundStyle(colors.accent).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                // 오른쪽: 시즌 승률 · 랭커 가운데 상위 몇 %
                if !manager.winRate.isEmpty {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("시즌 승률").font(bodyFont(11)).foregroundStyle(Palette.mute)
                        Text(manager.winRate).font(numFont(32)).foregroundStyle(.white)
                        if manager.topPct != nil {
                            Text("상위 \(manager.topPctText)%").font(bodyFont(12, .bold)).foregroundStyle(colors.accent)
                        }
                    }
                    .fixedSize()
                }
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity)
            ManagerFoot(manager: manager)
        }
    }
}

/// 승률 상위 % 막대 — 랭커 가운데 어디쯤인지 (오른쪽 끝이 1등)
struct TopBar: View {
    let manager: WidgetManager
    let accent: Color

    private var poolLabel: String {
        guard manager.pool > 0, manager.pool != 10000 else { return "랭커 1만 명 가운데 승률" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "ko_KR")
        return "랭커 \(formatter.string(from: NSNumber(value: manager.pool)) ?? String(manager.pool))명 가운데 승률"
    }

    var body: some View {
        let pct = manager.topPct ?? 0
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(poolLabel).font(bodyFont(11)).foregroundStyle(Palette.mute).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                Text("상위 \(manager.topPctText)%").font(bodyFont(13, .bold)).foregroundStyle(accent).fixedSize()
            }
            GeometryReader { geo in
                let pos = min(max(geo.size.width * CGFloat(100 - pct) / 100, 5), geo.size.width - 5)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14)).frame(height: 6)
                    Capsule().fill(accent.opacity(0.55)).frame(width: pos, height: 6)
                    RoundedRectangle(cornerRadius: 3).fill(Color.white).frame(width: 10, height: 12).offset(x: pos - 5)
                }
                .frame(height: 12)
            }
            .frame(height: 12)
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("랭커 가운데 승률 상위 \(manager.topPctText)퍼센트")
    }
}

struct ManagerLargeView: View {
    let manager: WidgetManager

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value.isEmpty ? "-" : value).font(numFont(26)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(bodyFont(11)).foregroundStyle(Palette.mute)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }

    private var rows: [(String, String)] {
        [("구단 가치", manager.price), ("팀 컬러", manager.teamColor), ("포메이션", manager.formation), ("최고 등급", manager.bestTier)]
            .filter { !$0.1.isEmpty }
    }

    var body: some View {
        let colors = Palette.manager(manager)
        VStack(spacing: 0) {
            // 등급 판: 감독명 · 등급 / 랭킹 점수 / 모드 / 순위
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text([manager.name, manager.tierText].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(bodyFont(12, .bold)).lineLimit(1)
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(manager.score.isEmpty ? "-" : manager.score).font(numFont(30)).foregroundStyle(.white)
                        if !manager.score.isEmpty { Text("점").font(bodyFont(12, .bold)) }
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(manager.modeLabel).font(bodyFont(11, .medium)).lineLimit(1)
                    if !manager.rank.isEmpty {
                        HStack(alignment: .lastTextBaseline, spacing: 1) {
                            Text(manager.rank).font(numFont(20)).foregroundStyle(.white)
                            Text("위").font(bodyFont(12, .bold))
                        }
                    }
                }
                .fixedSize()
            }
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 16)
            .frame(height: 64)
            .background(Band(colors: colors))

            Spacer(minLength: 0)
            // 시즌 전적 칸 네 개
            HStack(spacing: 8) {
                tile(manager.wins, "시즌 승", colors.accent)
                tile(manager.draws, "무", .white)
                tile(manager.losses, "패", Palette.lose)
                tile(manager.winRate, "승률", .white)
            }
            .padding(.horizontal, 14)
            Spacer(minLength: 0)
            if manager.topPct != nil {
                TopBar(manager: manager, accent: colors.accent)
                Spacer(minLength: 0)
            }
            if !rows.isEmpty {
                VStack(spacing: 9) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(row.0).font(bodyFont(12)).foregroundStyle(Palette.mute).fixedSize()
                            Spacer(minLength: 0)
                            Text(row.1).font(bodyFont(12, .medium)).foregroundStyle(.white).lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 16)
                Spacer(minLength: 0)
            }
            ManagerFoot(manager: manager, showRecord: false)
        }
    }
}

/// 랭킹 값이 없을 때 쓰는 글자: 랭킹 밖 · 찾을 수 없음 · 감독을 지정하지 않음 · 아직 받지 못함
func managerNoticeTexts(_ manager: WidgetManager, small: Bool) -> (title: String, sub: String) {
    switch manager.state {
    case .out:
        let best = small ? (manager.bestTier.components(separatedBy: " · ").first ?? "") : manager.bestTier
        return ("랭킹 1만 위 밖", best.isEmpty ? "" : "최고 등급 " + best)
    case .notFound:
        return small ? ("찾을 수 없음", "앱에서 다시 검색") : ("감독명을 찾을 수 없습니다", "이름이 바뀌었다면 앱에서 다시 검색해 주세요")
    case .empty:
        return small ? ("감독 지정 필요", "앱 검색 화면에서 지정") : ("감독을 지정해 주세요", "앱에서 감독명을 검색해 지정하면 랭킹이 나옵니다")
    default:
        return (small ? "값 없음" : "아직 받은 값이 없습니다", "새로고침을 눌러 주세요")
    }
}

struct ManagerNoticeView: View {
    let manager: WidgetManager
    let small: Bool

    var body: some View {
        let colors = Palette.plain
        let texts = managerNoticeTexts(manager, small: small)
        VStack(spacing: 0) {
            ManagerStrip(left: manager.name.isEmpty ? "Panenka" : manager.name, right: manager.modeLabel,
                         colors: colors, height: small ? 30 : 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(texts.title)
                    .font(bodyFont(small ? 16 : 21, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                if !texts.sub.isEmpty {
                    Text(texts.sub).font(bodyFont(small ? 10.5 : 12)).foregroundStyle(Palette.mute).lineLimit(2).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            ManagerFoot(manager: manager, showRecord: false, showTime: !small && manager.state == .out)
        }
    }
}

// ───────────────────────────────────────────── 감독명 랭킹 — 잠금 화면 (매크로용과 같은 자리 · 같은 크기)

/// 랭킹 값이 없을 때의 잠금 화면 네모
struct ManagerLockNotice: View {
    let manager: WidgetManager

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(manager.name.isEmpty ? "Panenka" : manager.name).font(bodyFont(11, .bold)).lineLimit(1)
            Text(managerNoticeTexts(manager, small: true).title).font(bodyFont(16, .bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 네모 ①(매크로용 "경기 점수판" 자리): 시즌 승률 · 시즌 전적
struct ManagerLockRateRectView: View {
    let manager: WidgetManager

    var body: some View {
        if manager.state == .ranked {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text("시즌 승률").font(bodyFont(11, .medium)).lineLimit(1).fixedSize()
                    Spacer(minLength: 4)
                    Text(manager.winRate.isEmpty ? "-" : manager.winRate).font(numFont(30)).lineLimit(1).minimumScaleFactor(0.7)
                }
                seasonText(manager, size: 11, number: .primary).lineLimit(1).minimumScaleFactor(0.7)
            }
        } else {
            ManagerLockNotice(manager: manager)
        }
    }
}

/// 네모 ②(매크로용 "랭킹 점수 · 전적" 자리): 랭킹 점수 · 순위 · 감독명과 등급
struct ManagerLockRankView: View {
    let manager: WidgetManager

    var body: some View {
        if manager.state == .ranked {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    // 순위·"점"은 제 크기로 두고, 점수가 길면(다섯 자리) 말줄임 대신 점수 글자를 줄인다
                    Text(manager.score.isEmpty ? "-" : manager.score).font(numFont(30)).lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if !manager.score.isEmpty { Text("점").font(bodyFont(11, .bold)).fixedSize() }
                    Spacer(minLength: 4)
                    if !manager.rank.isEmpty {
                        Text(manager.rank + "위").font(bodyFont(11, .medium)).lineLimit(1).fixedSize()
                    }
                }
                Text([manager.name, manager.tierText].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(bodyFont(11, .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
        } else {
            ManagerLockNotice(manager: manager)
        }
    }
}

/// 동그라미 ①: 시즌 승률 고리
struct ManagerLockRateView: View {
    let manager: WidgetManager

    var body: some View {
        let value = manager.state == .ranked ? manager.winRateValue : nil
        ZStack {
            AccessoryWidgetBackground()
            Circle().stroke(Color.primary.opacity(0.28), lineWidth: 4).padding(4)
            Circle().trim(from: 0, to: CGFloat(min(max(value ?? 0, 0), 100)) / 100)
                .stroke(Color.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(4)
            VStack(spacing: -1) {
                Text(value.map { "\(Int($0.rounded()))%" } ?? "-").font(numFont(19)).lineLimit(1).minimumScaleFactor(0.7)
                Text("승률").font(bodyFont(9, .medium))
            }
        }
    }
}

/// 동그라미 ②(매크로용 "경기 수" 자리): 순위
struct ManagerLockRankCircleView: View {
    let manager: WidgetManager

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -2) {
                Text(manager.state == .ranked && !manager.rank.isEmpty ? manager.rank : "-")
                    .font(numFont(24)).lineLimit(1).minimumScaleFactor(0.5)
                Text("순위").font(bodyFont(10, .medium))
            }
            .padding(.horizontal, 4)
        }
    }
}
