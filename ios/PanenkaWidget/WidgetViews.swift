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

/// 등급 이름을 짧게: "챔피언스감독" → "챔피언스", "마스터1부감독" → "마스터1" (감독명 랭킹·앱 검색 화면이 쓰는 이름과 같은 꼴)
func shortTier(_ text: String) -> String {
    var name = text.hasSuffix("감독") && text.count > 2 ? String(text.dropLast(2)) : text
    if name.hasSuffix("부"), let digit = name.dropLast().last, digit.isNumber { name = String(name.dropLast()) }
    return name
}

/// 보관해 둔 그림(등급 로고 · 팀컬러 그림) 한 장. 아직 내려받지 못했으면 아무것도 그리지 않는다.
struct WidgetPicture: View {
    let address: String
    let size: CGFloat

    var body: some View {
        if let image = WidgetImages.image(address) {
            if #available(iOS 18.0, *) {
                // 홈 화면을 한 가지 색조로 쓰는 설정에서도 그림이 한 덩어리로 뭉개지지 않게 제 색으로 그린다
                Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width: size, height: size)
            } else {
                Image(uiImage: image).resizable().scaledToFit().frame(width: size, height: size)
            }
        }
    }
}

/// "감독명 · 등급" 한 줄. 감독명이 길면 감독명 쪽이 말줄임 되고 등급 이름은 언제나 다 보인다.
/// logo(등급 로고 주소)를 주면 등급 이름 앞에 로고를 그린다.
struct NameTierLine: View {
    let name: String
    let tier: String
    let size: CGFloat
    var tierWeight: Font.Weight = .bold
    var logo: String = ""
    var logoSize: CGFloat = 17

    var body: some View {
        HStack(spacing: 0) {
            Text(name).font(bodyFont(size, .bold)).lineLimit(1).truncationMode(.tail)
            if !tier.isEmpty {
                if WidgetImages.image(logo) != nil {
                    Text(name.isEmpty ? "" : " · ").font(bodyFont(size, tierWeight)).fixedSize()
                    WidgetPicture(address: logo, size: logoSize).padding(.trailing, 3)
                    Text(tier).font(bodyFont(size, tierWeight)).lineLimit(1).fixedSize().layoutPriority(1)
                } else {
                    Text((name.isEmpty ? "" : " · ") + tier).font(bodyFont(size, tierWeight)).lineLimit(1).fixedSize().layoutPriority(1)
                }
            }
        }
    }
}

/// 작은 위젯의 등급 줄: 왼쪽에 등급 로고 · 등급 이름, 오른쪽 끝에 팀컬러 그림 (둘을 붙이면 그림 두 개가 나란히 놓여 헷갈린다)
struct SmallTierRow: View {
    let tier: String
    let logo: String
    let crest: String

    var body: some View {
        HStack(spacing: 4) {
            WidgetPicture(address: logo, size: 20)
            Text(shortTier(tier)).font(bodyFont(12, .medium)).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            WidgetPicture(address: crest, size: 20)
        }
    }
}

/// 순위 글에서 숫자만: "4,208위" → "4,208"
func rankNumber(_ text: String) -> String { text.replacingOccurrences(of: "위", with: "") }

/// 큰 숫자 + 작은 단위 한 덩어리: "2,775" + "점"
struct NumberUnit: View {
    let number: String
    let unit: String
    let size: CGFloat
    var unitSize: CGFloat = 11
    var numberColor: Color? = nil

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 2) {
            if let color = numberColor {
                Text(number).font(numFont(size)).foregroundStyle(color).lineLimit(1).fixedSize()
            } else {
                Text(number).font(numFont(size)).lineLimit(1).fixedSize()
            }
            if !unit.isEmpty { Text(unit).font(bodyFont(unitSize, .bold)).fixedSize() }
        }
    }
}

/// 랭킹 점수와 순위를 **같은 글자 크기**로 나란히 그린다: "2,775점        4,208위".
/// 크기는 큰 것부터 차례로 대 보고 폭에 들어가는 첫 크기를 쓴다(둘은 언제나 같은 크기, 숫자는 자르지 않는다).
struct ScoreRankPair: View {
    let score: String
    let rank: String          // 숫자만 ("4,208")
    let sizes: [CGFloat]
    var unitSize: CGFloat = 11
    var numberColor: Color? = nil
    var spread = true         // 참: 순위를 오른쪽 끝에 붙인다 / 거짓: 점수 옆에 붙인다
    var gap: CGFloat = 8

    private func row(_ size: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            NumberUnit(number: score.isEmpty ? "-" : score, unit: score.isEmpty ? "" : "점", size: size, unitSize: unitSize, numberColor: numberColor)
            if spread { Spacer(minLength: gap) } else { Spacer().frame(width: gap) }
            NumberUnit(number: rank, unit: "위", size: size, unitSize: unitSize, numberColor: numberColor)
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(sizes, id: \.self) { row($0) }
        }
    }
}

// 직전 한 경기의 변동이 있을 때만 쓰는 매크로 계정용 표시다.
private extension WidgetAccount {
    var hasRankChange: Bool { scoreDelta != nil || rankDelta != nil }
}

private struct ChangedRankValues: View {
    let account: WidgetAccount
    let sizes: [CGFloat]
    let unitSize: CGFloat
    let deltaSize: CGFloat
    var inline = false
    var lockScreen = false
    var spread = true
    var gap: CGFloat = 8

    private func change(_ delta: Int) -> some View {
        let arrow = delta > 0 ? "▲" : delta < 0 ? "▼" : ""
        let color = Color(hex: delta > 0 ? 0x74FFB2 : delta < 0 ? 0xFFABA7 : 0xD1D1DB)
        let amount = delta.magnitude.formatted(.number.locale(Locale(identifier: "ko_KR")))
        return HStack(spacing: 1) {
            if !arrow.isEmpty { Text(arrow).font(bodyFont(deltaSize * 0.65, .bold)) }
            Text(amount).font(numFont(deltaSize))
        }
        .foregroundStyle(lockScreen ? Color.primary : color)
        .padding(.horizontal, lockScreen ? 0 : 3)
        .background(Capsule().fill(Color.black.opacity(lockScreen ? 0 : 0.22)))
        .fixedSize()
    }

    private func value(_ number: String, unit: String, size: CGFloat, delta: Int?) -> some View {
        let base = NumberUnit(number: number.isEmpty ? "-" : number, unit: number.isEmpty ? "" : unit,
                              size: size, unitSize: unitSize, numberColor: lockScreen ? .primary : .white)
        return VStack(spacing: -1) {
            HStack(spacing: 4) {
                base
                if inline, let delta = delta { change(delta) }
            }
            if !inline, let delta = delta { change(delta) }
        }
    }

    // 두 수치와 증감까지 들어가는 가장 큰 공통 글자 크기를 선택한다.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(sizes, id: \.self) { size in
                HStack(alignment: .top, spacing: 0) {
                    value(account.score, unit: "점", size: size, delta: account.scoreDelta)
                    if !account.rank.isEmpty {
                        if spread { Spacer(minLength: gap) } else { Spacer().frame(width: gap) }
                        value(rankNumber(account.rank), unit: "위", size: size, delta: account.rankDelta)
                    }
                }
            }
        }
    }
}

/// 글 한 줄을 큰 크기부터 차례로 대 보고 폭에 들어가는 첫 크기로 그린다(자르지 않는다).
/// 가장 작은 크기로도 안 들어가면 make의 둘째 값(덧붙이는 승률)을 빼고 다시 대 본다.
struct FitLine: View {
    let sizes: [CGFloat]
    let make: (CGFloat, Bool) -> Text

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(sizes, id: \.self) { size in make(size, true).lineLimit(1).fixedSize() }
            ForEach(sizes.suffix(3).map { -$0 }, id: \.self) { key in make(-key, false).lineLimit(1).fixedSize() }
            make(sizes.last ?? 7, false).lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

/// 잠금 화면 네모 "랭킹 점수 · 순위"의 공통 틀(매크로 계정 · 감독명 랭킹 공용):
/// 위 = 감독명 · 등급(작게) / 가운데 = 랭킹 점수와 순위(같은 크기) / 아래 = 전적 · 승률(작게)
struct LockRankFrame: View {
    let name: String
    let tier: String
    let score: String
    let rank: String                       // 숫자만, 없으면 빈 글자
    let record: ((CGFloat, Bool) -> Text)? // 없으면 아랫줄을 그리지 않는다
    var changedAccount: WidgetAccount? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: -1) {
            NameTierLine(name: name, tier: tier, size: 9, tierWeight: .medium)
            if let account = changedAccount, account.hasRankChange {
                ChangedRankValues(account: account, sizes: [21, 20, 19, 18, 17, 16, 14, 12], unitSize: 9,
                                  deltaSize: 11, lockScreen: true, gap: 5)
            } else if rank.isEmpty {
                NumberUnit(number: score.isEmpty ? "-" : score, unit: score.isEmpty ? "" : "점", size: 24, unitSize: 10)
            } else {
                ScoreRankPair(score: score, rank: rank, sizes: [24, 23, 22, 21, 20, 19, 18, 17, 16], unitSize: 10)
            }
            if let record = record {
                FitLine(sizes: [9, 8.5, 8, 7.5, 7], make: record)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
    var myCrest: String = ""    // 내 팀컬러 그림 주소 (내 감독명 앞에 그린다)

    private func side(_ name: String, _ score: Int, crest: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                WidgetPicture(address: crest, size: nameSize + 3)
                // 양쪽 모두 같은 너비에서 이름만 줄인다. 그림이 없으면 남은 자리를 이름에 쓴다.
                if !name.isEmpty {
                    Text(name).font(bodyFont(nameSize, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                        .truncationMode(.tail).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: nameSize + 3)
            Text("\(score)").font(numFont(scoreSize)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        HStack(spacing: 0) {
            side(match.myName, match.myScore, crest: myCrest)
            VStack(spacing: 7) {
                Circle().fill(Color.white.opacity(0.45)).frame(width: 5, height: 5)
                Circle().fill(Color.white.opacity(0.45)).frame(width: 5, height: 5)
            }
            .padding(.top, nameSize + 4)
            side(match.oppName, match.oppScore, crest: match.oppCrest)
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

    // 경기 중에는 두 팀 그림과 감독명이 본문에 나온다. 대기 중에만 왼쪽에 내 팀과 이름을 넣는다.
    private var changedStrip: some View {
        GeometryReader { proxy in
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Lamp(account: account, colors: colors)
                        if let match = account.match {
                            let detail = [match.phase, match.minuteLabel].filter { !$0.isEmpty }.joined(separator: " ")
                            Text(detail.isEmpty ? account.shortState : detail).lineLimit(1).minimumScaleFactor(0.75)
                        } else {
                            Text(account.shortState).lineLimit(1).fixedSize()
                        }
                    }
                    if account.match == nil {
                        HStack(spacing: 3) {
                            WidgetPicture(address: account.crest, size: 15)
                            Text(account.name).lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    WidgetPicture(address: account.tierLogo, size: 18)
                    Text(shortTier(account.tierText)).lineLimit(1).minimumScaleFactor(0.7)
                }
                ChangedRankValues(account: account, sizes: [21, 20, 18, 16, 14, 12], unitSize: 10,
                                  deltaSize: 12, gap: 6)
                    .frame(width: proxy.size.width * (account.rank.isEmpty ? 0.24 : 0.44), alignment: .trailing)
            }
            .font(bodyFont(11, .bold))
            .foregroundStyle(colors.ink)
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 11)
        .frame(height: 44)
        .background(Band(colors: colors))
    }

    /// 오른쪽 묶음: 팀컬러 그림 · 감독명 · 등급 로고 · 등급 · 점수 · 순위.
    /// 경기 중에는 감독명과 팀컬러 그림이 바로 아래 점수 줄에 나오므로 여기서는 등급 · 점수 · 순위만 쓴다.
    @ViewBuilder private func right(size: CGFloat, tierText: Bool, shrink: Bool) -> some View {
        let waiting = account.match == nil
        let hasLogo = WidgetImages.image(account.tierLogo) != nil
        let score = account.score.isEmpty ? "" : account.score + "점"
        let tail = ((tierText ? [shortTier(account.tierText)] : []) + [score, account.rank]).filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 4) {
            if waiting {
                WidgetPicture(address: account.crest, size: 16)
                if shrink { Text(account.name).lineLimit(1) } else { Text(account.name).lineLimit(1).fixedSize() }
            }
            WidgetPicture(address: account.tierLogo, size: 18).padding(.leading, waiting ? 2 : 0)
            // 로고가 없을 때는 감독명과 뒤 글자 사이에 가운뎃점을 넣는다
            Text((waiting && !hasLogo && !tail.isEmpty ? "· " : "") + tail).lineLimit(1).fixedSize()
        }
        .font(bodyFont(size, .bold))
    }

    var body: some View {
        if account.hasRankChange { changedStrip } else { plainStrip }
    }

    private var plainStrip: some View {
        HStack(spacing: 6) {
            Lamp(account: account, colors: colors)
            Text(account.stripLabel).lineLimit(1).fixedSize().layoutPriority(1)
            Spacer(minLength: 6)
            // 넘치면 글자를 조금씩 줄여 본다 → 그래도 넘치면 등급 글자만 빼고(로고는 남는다) → 끝으로 이름을 줄인다
            let hasLogo = WidgetImages.image(account.tierLogo) != nil
            ViewThatFits(in: .horizontal) {
                ForEach([12, 11.5, 11, 10.5, 10] as [CGFloat], id: \.self) { size in right(size: size, tierText: true, shrink: false) }
                if hasLogo {
                    ForEach([-12, -11, -10] as [CGFloat], id: \.self) { size in right(size: -size, tierText: false, shrink: false) }
                }
                right(size: 10, tierText: account.match == nil && !hasLogo, shrink: true)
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
        .accessibilityLabel("경기 흐름 \(match.minuteLabel), 내 골 \(match.myGoalMinutes.count)개, 상대 골 \(match.oppGoalMinutes.count)개")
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
        if account.hasRankChange {
            GeometryReader { proxy in
                contents(compact: proxy.size.height < 155)
            }
        } else {
            contents(compact: false)
        }
    }

    private func contents(compact: Bool) -> some View {
        let colors = Palette.tier(account.tierKey)
        let changed = account.hasRankChange
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                SwitchName(name: account.name)
                Spacer(minLength: 4)
                Lamp(account: account, colors: colors)
                Text(account.shortState).font(bodyFont(11, .medium)).lineLimit(1).fixedSize()
            }
            .frame(height: changed ? 18 : nil)
            Spacer(minLength: 0)
            // 등급(점수 위) → 랭킹 점수와 순위(같은 크기, 한 줄)
            SmallTierRow(tier: account.tierText, logo: account.tierLogo, crest: account.crest)
            let rank = rankNumber(account.rank)
            if changed {
                ChangedRankValues(account: account, sizes: compact ? [22, 20, 18, 16, 14] : [28, 26, 24, 22, 20, 18, 16],
                                  unitSize: compact ? 10 : 11, deltaSize: compact ? 11 : 12, gap: 5)
            } else if rank.isEmpty {
                // 순위가 없는 등급: 점수만 크게
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(account.score.isEmpty ? "-" : account.score)
                        .font(numFont(40)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    if !account.score.isEmpty { Text("점").font(bodyFont(13, .bold)).fixedSize() }
                }
            } else {
                ScoreRankPair(score: account.score, rank: rank, sizes: [32, 30, 28, 26, 24, 22, 20], unitSize: 12, numberColor: .white)
            }
            Spacer(minLength: 0)
            // 전적은 제 줄을 따로 쓴다(전에는 시각·새로고침 버튼과 한 줄이라 세 자리 전적부터 잘렸다)
            ViewThatFits(in: .horizontal) {
                ForEach([12, 11.5, 11, 10.5, 10, 9.5, 9] as [CGFloat], id: \.self) { size in
                    recordText(account, size: size).lineLimit(1).fixedSize()
                }
                recordText(account, size: 9).lineLimit(1).minimumScaleFactor(0.6)
            }
            // 승률은 전적 아랫줄에 따로 쓴다(전적이 길어도 빠지지 않는다)
            if account.total > 0 {
                (Text("승률 ").font(bodyFont(12)) + Text("\(account.winRate)%").font(bodyFont(12, .bold)).foregroundColor(.white))
                    .lineLimit(1).padding(.top, 1)
            }
            HStack(spacing: 3) {
                Text(snap.noteShort.isEmpty ? snap.fetchedAt : snap.noteShort)
                    .font(bodyFont(10, snap.noteShort.isEmpty ? .regular : .bold)).lineLimit(1).fixedSize()
                Spacer(minLength: 2)
                RefreshButton(size: 22, color: colors.ink)
            }
            .frame(height: changed ? 24 : nil)
            .padding(.trailing, -10)
        }
        .foregroundStyle(colors.ink)
        .padding(.top, changed ? (compact ? 5 : 7) : 14)
        .padding(.horizontal, changed ? 11 : 14)
        .padding(.bottom, 6)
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
                    ScoreRow(match: match, scoreSize: account.hasRankChange ? 42 : 50, myCrest: account.crest)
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

    // 큰 위젯에서는 등급·상태를 첫 줄에 두고 그 아래의 수치 바로 옆에 변동을 붙인다.
    private func changedHeader(_ colors: TierColors) -> some View {
        let showName = account.match == nil || account.tierText.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if showName { WidgetPicture(address: account.crest, size: 15) }
                NameTierLine(name: showName ? account.name : "", tier: shortTier(account.tierText), size: 12, logo: account.tierLogo)
                Spacer(minLength: 4)
                Lamp(account: account, colors: colors)
                Text(account.stripLabel).font(bodyFont(11, .bold)).lineLimit(1).fixedSize()
            }
            .frame(height: 15)
            ChangedRankValues(account: account, sizes: [30, 28, 26, 24, 22, 20, 18, 16], unitSize: 12,
                              deltaSize: 14, inline: true)
        }
        .foregroundStyle(colors.ink)
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(Band(colors: colors))
    }

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value).font(numFont(26)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(bodyFont(11)).foregroundStyle(Palette.mute)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }

    private func plainHeader(_ colors: TierColors) -> some View {
        Group {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    // 경기 중에는 감독명과 팀컬러 그림이 아래 점수 줄에 나오므로 여기서는 등급만 쓴다(등급이 없으면 감독명을 그대로 둔다)
                    let showName = account.match == nil || account.tierText.isEmpty
                    HStack(spacing: 4) {
                        if showName { WidgetPicture(address: account.crest, size: 15) }
                        NameTierLine(name: showName ? account.name : "", tier: shortTier(account.tierText), size: 12, logo: account.tierLogo)
                    }
                    .frame(height: 15)
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(account.score.isEmpty ? "-" : account.score).font(numFont(30)).foregroundStyle(.white)
                            .lineLimit(1).fixedSize()
                        if !account.score.isEmpty { Text("점").font(bodyFont(12, .bold)).fixedSize() }
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(spacing: 5) {
                        Lamp(account: account, colors: colors)
                        Text(account.stripLabel).font(bodyFont(11, .bold)).lineLimit(1)
                    }
                    .frame(height: 15)
                    // 순위도 점수와 같은 글자 크기
                    if !account.rank.isEmpty {
                        NumberUnit(number: rankNumber(account.rank), unit: "위", size: 30, unitSize: 12, numberColor: .white)
                    }
                }
                .fixedSize()
            }
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 16)
            .frame(height: 64)
            .background(Band(colors: colors))
        }
    }

    var body: some View {
        let colors = Palette.tier(account.tierKey)
        let wins = account.recent.filter { $0 == "W" }.count
        let draws = account.recent.filter { $0 == "D" }.count
        let losses = account.recent.filter { $0 == "L" }.count
        VStack(spacing: 0) {
            if account.hasRankChange { changedHeader(colors) } else { plainHeader(colors) }
            Spacer(minLength: 0)
            if let match = account.match {
                ScoreRow(match: match, scoreSize: 42, myCrest: account.crest)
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
                        if !match.phase.isEmpty {
                            Text(match.phase).font(bodyFont(10, .medium)).lineLimit(1)
                        } else if match.minuteLabel.isEmpty {
                            Text("경기 중").font(bodyFont(10, .medium)).lineLimit(1)
                        }
                        if !match.minuteLabel.isEmpty {
                            Text(match.minuteLabel).font(bodyFont(10, .medium)).lineLimit(1)
                        }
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

/// 네모 ②: 감독명 · 등급 / 랭킹 점수 · 순위 / 전적
struct LockRankView: View {
    let account: WidgetAccount?
    let needLogin: Bool

    /// 전적 · 승률 글: "12승 3무 5패 · 60%" (rate가 거짓이면 전적까지만)
    private func recordLabel(_ account: WidgetAccount, size: CGFloat, rate: Bool) -> Text {
        recordText(account, size: size, number: .primary)
            + Text(rate && account.total > 0 ? " · \(account.winRate)%" : "").font(bodyFont(size, .medium))
    }

    var body: some View {
        if let account = account {
            LockRankFrame(name: account.name, tier: shortTier(account.tierText), score: account.score, rank: rankNumber(account.rank),
                          record: { size, rate in recordLabel(account, size: size, rate: rate) }, changedAccount: account)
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
    var tier: String = ""       // 값이 있으면 감독명 뒤에 "· 등급 로고 등급"을 붙인다
    var logo: String = ""       // 등급 로고 주소
    var crest: String = ""      // 팀컬러 그림 주소 (감독명 앞)

    var body: some View {
        HStack(spacing: 5) {
            WidgetPicture(address: crest, size: 16)
            if tier.isEmpty {
                Text(left).font(bodyFont(12, .bold)).lineLimit(1)
            } else {
                NameTierLine(name: left, tier: tier, size: 12, logo: logo, logoSize: 18)
            }
            Spacer(minLength: 3)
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
            // 등급(점수 위) → 랭킹 점수와 순위(같은 크기, 한 줄)
            SmallTierRow(tier: manager.tierText, logo: manager.tierLogo, crest: manager.crest)
            if manager.rank.isEmpty {
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(manager.score.isEmpty ? "-" : manager.score)
                        .font(numFont(40)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    if !manager.score.isEmpty { Text("점").font(bodyFont(13, .bold)) }
                }
            } else {
                ScoreRankPair(score: manager.score, rank: manager.rank, sizes: [32, 30, 28, 26, 24, 22, 20], unitSize: 12, numberColor: .white)
            }
            Spacer(minLength: 0)
            // 시즌 전적 → 그 아랫줄에 승률 → 랭킹 기준 시각 · 새로고침
            if !manager.wins.isEmpty {
                FitLine(sizes: [12, 11.5, 11, 10.5, 10, 9.5, 9, 8.5]) { size, _ in seasonText(manager, size: size) }
            }
            if !manager.winRate.isEmpty {
                (Text("승률 ").font(bodyFont(12)) + Text(manager.winRate).font(bodyFont(12, .bold)).foregroundColor(.white))
                    .lineLimit(1).padding(.top, 1)
            }
            HStack(spacing: 3) {
                Text(manager.asOf).font(bodyFont(10)).lineLimit(1).fixedSize()
                Spacer(minLength: 2)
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
            ManagerStrip(left: manager.name, right: manager.modeLabel, colors: colors,
                         tier: shortTier(manager.tierText), logo: manager.tierLogo, crest: manager.crest)
            HStack(alignment: .center, spacing: 12) {
                // 왼쪽: 랭킹 점수 · 순위
                VStack(alignment: .leading, spacing: 0) {
                    if manager.rank.isEmpty {
                        HStack(alignment: .lastTextBaseline, spacing: 3) {
                            Text(manager.score.isEmpty ? "-" : manager.score).font(numFont(44)).lineLimit(1).minimumScaleFactor(0.6)
                            if !manager.score.isEmpty { Text("점").font(bodyFont(13, .bold)) }
                        }
                        .foregroundStyle(.white)
                    } else {
                        // 점수와 순위를 같은 크기로 한 줄
                        ScoreRankPair(score: manager.score, rank: manager.rank, sizes: [40, 38, 36, 34, 32, 30, 28, 26, 24], unitSize: 13,
                                      numberColor: .white, spread: false, gap: 12)
                            .foregroundStyle(.white)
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
                    HStack(spacing: 4) {
                        WidgetPicture(address: manager.crest, size: 15)
                        NameTierLine(name: manager.name, tier: shortTier(manager.tierText), size: 12, logo: manager.tierLogo)
                    }
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(manager.score.isEmpty ? "-" : manager.score).font(numFont(30)).foregroundStyle(.white)
                        if !manager.score.isEmpty { Text("점").font(bodyFont(12, .bold)) }
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(manager.modeLabel).font(bodyFont(11, .medium)).lineLimit(1)
                    if !manager.rank.isEmpty {
                        NumberUnit(number: manager.rank, unit: "위", size: 30, unitSize: 12, numberColor: .white)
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
            LockRankFrame(name: manager.name, tier: shortTier(manager.tierText), score: manager.score, rank: manager.rank,
                          record: manager.wins.isEmpty ? nil : { size, rate in
                              let n = { (value: String) in Text(value).font(bodyFont(size, .bold)).foregroundColor(.primary) }
                              let l = { (label: String) in Text(label).font(bodyFont(size)) }
                              return n(manager.wins) + l("승 ") + n(manager.draws) + l("무 ") + n(manager.losses) + l("패")
                                  + Text(rate && !manager.winRate.isEmpty ? " · \(manager.winRate)" : "").font(bodyFont(size, .medium))
                          })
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
