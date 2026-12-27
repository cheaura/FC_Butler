import Foundation
import UIKit

// 위젯이 쓰는 값 (2026-12-23)
//   서버 상태 조회(/api/user/dashboard/status?lite=1)를 위젯이 직접 불러 와 앱 그룹 저장소에 두고,
//   계정별 화면 값(WidgetAccount)으로 바꿔 그린다. 로그인 토큰은 앱이 앱 그룹 저장소에 넣어 준다.
//
// 매크로 계정이 아닐 때 (2026-12-24)
//   매크로 상태는 매크로 계정에만 있다. 로그인하지 않았거나 앱에서 가입한 계정이면
//   감독명 조회(/api/user/lookup/manager, 로그인 없이 됨)로 넥슨 랭킹 값을 받아 감독명 랭킹(WidgetManager)을 그린다.
//   보여 줄 감독은 앱 검색 화면에서 지정한 감독, 지정하지 않았으면 앱에서 가입한 계정의 아이디(= 감독명)다.

/// 경기 중일 때의 값
struct WidgetMatch {
    var phase: String
    var clock: String
    var minute: Double
    var myName: String
    var oppName: String
    var myScore: Int
    var oppScore: Int
    var myGoalMinutes: [Double]
    var oppGoalMinutes: [Double]
    var myCrest = ""            // 옛 매크로·위젯 예시에는 경기 중 그림 주소가 없다
    var oppCrest = ""           // 상대 그림은 이번 경기에서 받은 값만 쓴다

    /// 실제 00:00은 0분으로 표시하고, 시계를 못 읽은 경우에는 분을 생략한다.
    var minuteLabel: String { clock.isEmpty ? "" : "\(Int(minute))분" }
}

/// 직전 경기 한 줄 (예: 3 : 1 승)
struct WidgetLastMatch {
    var score: String
    var result: String
}

/// 계정 하나의 화면 값
struct WidgetAccount {
    var name: String
    var tierKey: String
    var tierText: String
    var score: String           // 쉼표가 들어간 랭킹 점수 (없으면 빈 글자)
    var rank: String            // "2,775위" (순위가 없는 등급은 빈 글자)
    var online: Bool
    var running: Bool           // 지금 돌고 있는지 (점 표시)
    var match: WidgetMatch?     // 경기 중이면 값이 있다
    var stateTitle: String      // 경기 중이 아닐 때의 제목 (매칭 대기 중 · 일시정지 · 꺼져 있음 …)
    var stateSub: String
    var lastMatch: WidgetLastMatch?
    var wins: Int
    var draws: Int
    var losses: Int
    var recent: [Character]     // 최근 20경기: W D L (오래된 것부터)
    var scoreDelta: Int? = nil  // 직전 한 경기의 랭킹 점수 변동. 미확인과 0을 구분한다.
    var rankDelta: Int? = nil   // 순위는 매크로가 이미 상승을 양수로 바꿔 보낸다.
    var tierLogo = ""           // 등급 로고 그림 주소 (없으면 빈 글자 — 글자만 그린다)
    var crest = ""              // 팀컬러 그림 주소 (넥슨 랭킹 1만 위 안일 때만 있다)

    var total: Int { wins + draws + losses }
    var winRate: Int { total > 0 ? Int((Double(wins) * 100 / Double(total)).rounded()) : 0 }

    /// 띠·작은 위젯에 쓰는 짧은 상태 글자
    var shortState: String {
        if !online { return "꺼짐" }
        if match != nil { return "경기 중" }
        if stateTitle == "일시정지" { return "일시정지" }
        return running ? "실행 중" : "대기"
    }

    /// 띠에 쓰는 상태 글자 (예: 경기 중 · 후반 71분)
    var stripLabel: String {
        guard let match = match else { return shortState }
        let detail = [match.phase, match.minuteLabel].filter { !$0.isEmpty }.joined(separator: " ")
        return detail.isEmpty ? "경기 중" : "경기 중 · " + detail
    }
}

/// 감독명 랭킹이 어떤 상태인지
enum ManagerState {
    case ranked      // 랭킹 안 — 값이 다 있다
    case out         // 랭킹 1만 위 밖 (감독은 있음)
    case notFound    // 그런 감독명이 없음
    case empty       // 보여 줄 감독을 아직 지정하지 않음
    case pending     // 지정했지만 아직 값을 받지 못함
}

/// 감독명 랭킹의 화면 값 (매크로 계정이 아닐 때)
struct WidgetManager {
    var name: String
    var modeLabel: String       // 감독모드 · 1vs1 · 2vs2
    var state: ManagerState
    var tierKey = "기타"
    var tierText = ""
    var score = ""              // 쉼표가 들어간 랭킹 점수
    var rank = ""               // "3,215" ('위'는 그릴 때 붙인다)
    var winRate = ""            // "48.8%"
    var topPct: Double?         // 랭커 가운데 승률 상위 몇 %인지 (없으면 nil)
    var pool = 0                // 그 비율을 낸 랭커 수
    var wins = ""               // 시즌 전적 (쉼표가 들어간 글자)
    var draws = ""
    var losses = ""
    var price = ""              // 구단 가치
    var teamColor = ""
    var formation = ""
    var bestTier = ""           // 최고 등급 "슈퍼 챔피언스 · 2026-12-08"
    var asOf = ""               // 넥슨 랭킹 기준 시각 "22시"
    var tierLogo = ""           // 등급 로고 그림 주소
    var crest = ""              // 팀컬러 그림 주소 (랭킹 1만 위 안일 때만 있다)
    var key = ""                // 어느 감독·모드인지 ("manager|감독명") — 위젯 편집에서 고른 감독을 찾는 데 쓴다

    /// 승률 숫자 (48.8% → 48.8). 읽지 못하면 nil.
    var winRateValue: Double? {
        Double(winRate.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
    }

    /// 상위 % 글자 — 앱 검색 화면과 같은 값이 보이도록 소수 둘째 자리까지 두고 끝의 0만 뗀다 (0.85, 8.2, 44)
    var topPctText: String {
        guard let pct = topPct else { return "" }
        var text = String(format: "%.2f", pct)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// 위젯 고르는 화면에 보이는 예시
    static let sample = WidgetManager(
        name: "감독명", modeLabel: "감독모드", state: .ranked, tierKey: "챔피언스", tierText: "챔피언스",
        score: "4,215", rank: "3,215", winRate: "48.8%", topPct: 8.2, pool: 10000,
        wins: "2,800", draws: "364", losses: "2,568", price: "354억 3,365만", teamColor: "아스널 (11명)",
        formation: "4-1-2-3", bestTier: "슈퍼 챔피언스 · 2026-12-08", asOf: "22시")
}

/// 위젯 전체가 쓰는 값
struct WidgetSnapshot {
    var accounts: [WidgetAccount]
    var fetchedAt: String       // "21:40" (받은 적이 없으면 빈 글자)
    var needLogin: Bool
    var managers: [WidgetManager] = []   // 값이 있으면 매크로 계정이 아니다 — 감독명 랭킹을 그린다 (지정한 순서)
    /// 새로고침을 누른 직후 잠깐 보이는 안내: "21:40:07 확인" 또는 "받지 못했습니다" (평소에는 빈 글자 — 받은 시각을 그린다)
    var note: String = ""
    var noteShort: String = ""           // 작은 위젯용 짧은 글자: "21:40:07" 또는 "받지 못함"

    /// 이 화면 값이 쓰는 그림 주소들 (등급 로고 · 팀컬러 그림)
    var pictureAddresses: [String] {
        let accountImages = accounts.flatMap { [$0.tierLogo, $0.crest, $0.match?.oppCrest ?? ""] }
        return (accountImages + managers.flatMap { [$0.tierLogo, $0.crest] }).filter { !$0.isEmpty }
    }

    /// 위젯 편집에서 고른 감독(키)을 찾는다. 고르지 않았거나 그 감독이 없으면 맨 앞 감독. 매크로 계정이면 nil.
    func manager(picked key: String?) -> WidgetManager? {
        if let key = key, let found = managers.first(where: { $0.key == key }) { return found }
        return managers.first
    }

    /// 넘겨 볼 수 있는 것들의 이름 — 감독명 랭킹이면 감독 키, 매크로 계정이면 계정 이름 (보이는 순서)
    var switchKeys: [String] {
        managers.isEmpty ? accounts.map { $0.name } : managers.map { $0.key }.filter { !$0.isEmpty }
    }

    /// 위젯 편집에서 고른 것([picked], 없으면 맨 앞)에서 [shift]칸 넘긴 자리와 그 이름. 넘겨 볼 것이 둘 이상일 때만 값이 있다.
    func switched(picked: String?, shift: Int) -> (index: Int, key: String)? {
        let keys = switchKeys
        guard keys.count > 1 else { return nil }
        let start = picked.flatMap { keys.firstIndex(of: $0) } ?? 0
        let index = (start + max(0, shift)) % keys.count
        return (index, keys[index])
    }

    /// 고른 계정(이름)을 찾는다. 고르지 않았거나 그 계정이 없으면 주 계정(맨 앞).
    func account(named name: String?) -> WidgetAccount? {
        if let name = name, let found = accounts.first(where: { $0.name == name }) { return found }
        return accounts.first
    }

    /// 위젯 고르는 화면에 보이는 예시
    static let sample = WidgetSnapshot(
        accounts: [
            WidgetAccount(
                name: "감독명", tierKey: "챔피언스", tierText: "챔피언스", score: "2,775", rank: "4,208위",
                online: true, running: true,
                match: WidgetMatch(phase: "후반", clock: "71:12", minute: 71.2, myName: "감독명", oppName: "상대",
                                   myScore: 2, oppScore: 1, myGoalMinutes: [23, 64.5], oppGoalMinutes: [41]),
                stateTitle: "", stateSub: "", lastMatch: nil, wins: 12, draws: 3, losses: 5,
                recent: Array("WLWDWWLWDLWWWDLWWLDW"))
        ],
        fetchedAt: "21:40", needLogin: false)
}

/// 위젯에 그리는 그림(등급 로고 · 팀컬러 그림) 보관함 (2026-12-24).
/// 위젯 화면은 그리는 순간에 그림을 내려받을 수 없어서, 값을 받을 때 미리 내려받아 파일로 두고 그릴 때는 파일만 읽는다.
enum WidgetImages {
    private static var folder: URL? {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetStore.groupId)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        guard let dir = base?.appendingPathComponent("widget_images", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 그림 주소 → 보관 파일 (주소의 글자·숫자만 남겨 파일 이름으로 쓴다)
    private static func file(_ address: String) -> URL? {
        guard !address.isEmpty, let dir = folder else { return nil }
        let name = address.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "_" }.joined()
        return dir.appendingPathComponent(String(name.suffix(120)))
    }

    /// 매크로와 같은 넥슨 그림 주소만 받는다. 잘못된 값이거나 그림 경로가 없으면 글자만 그린다.
    static func secure(_ address: String) -> String {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              var parts = URLComponents(string: value.hasPrefix("//") ? "https:" + value : value),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = parts.host?.lowercased(), parts.user == nil, parts.password == nil,
              parts.port == nil || parts.port == 443, parts.path.count > 1,
              host == "nexon.com" || host.hasSuffix(".nexon.com") || host.hasSuffix(".nexon.co.kr")
                || host.hasSuffix(".nexoncdn.co.kr") else { return "" }
        parts.scheme = "https"
        parts.host = host
        parts.fragment = nil
        return parts.url?.absoluteString ?? ""
    }

    /// 보관해 둔 그림. 아직 내려받지 못했으면 nil — 그 자리는 그림 없이 그린다.
    static func image(_ address: String) -> UIImage? {
        guard let path = file(address)?.path, FileManager.default.fileExists(atPath: path) else { return nil }
        return UIImage(contentsOfFile: path)
    }

    static func save(_ data: Data, for address: String) {
        guard let target = file(address) else { return }
        try? data.write(to: target, options: .atomic)
    }

    /// 아직 없는 그림만 내려받아 둔다. 받지 못한 그림은 다음 조회 때 다시 받는다.
    static func fetch(_ addresses: [String]) async {
        // 여러 계정에 같은 팀이 있어도 한 번만 받고, 파일이 깨진 경우에는 다음 조회에서 다시 받는다.
        let missing = Set(addresses).filter { !$0.isEmpty && image($0) == nil }
        if missing.isEmpty { return }
        await withTaskGroup(of: Void.self) { group in
            for address in missing {
                group.addTask {
                    guard let url = URL(string: address), url.scheme == "https" else { return }
                    let request = URLRequest(url: url, timeoutInterval: 6)
                    guard let (data, response) = try? await URLSession.shared.data(for: request),
                          (response as? HTTPURLResponse)?.statusCode == 200,
                          data.count < 400_000, UIImage(data: data) != nil else { return }
                    save(data, for: address)
                }
            }
        }
    }
}

enum WidgetStore {
    static let groupId = "group.com.panenka9.app"
    static let tokenKey = "auth_token"          // 앱이 넣어 주는 로그인 토큰
    private static let jsonKey = "status_json"
    private static let timeKey = "fetched_at"
    private static let stampKey = "fetched_stamp"
    private static let triedKey = "tried_stamp"           // 마지막으로 서버에 물어본 때(받지 못했어도 적는다)
    private static let noteKey = "refresh_note"           // 새로고침을 누른 결과 안내 글자
    private static let noteShortKey = "refresh_note_short"
    private static let noteUntilKey = "refresh_note_until"   // 그 안내를 보여 줄 마지막 시각
    private static let needLoginKey = "need_login"
    private static let accountTypeKey = "account_type"   // 앱이 넣어 주는 계정 종류 (macro / public)
    private static let usernameKey = "username"         // 앱이 넣어 주는 아이디
    private static let pickedKey = "widget_manager"     // 앱 검색 화면에서 지정한 "위젯에 보일 감독" [{name, mode}, …]
    private static let managersJsonKey = "managers_json"   // 감독별 조회 값 {"모드|감독명": 응답 본문}
    private static let managersForKey = "managers_for"     // 그 값을 받을 때의 감독 목록 (키를 줄바꿈으로 이은 글자)
    private static let maxManagers = 3                     // 지정할 수 있는 감독 수 (앱의 WidgetManagerStore.maxCount와 같게)
    private static let crestsKey = "crests_json"           // 매크로 계정의 팀컬러 그림 주소 {"감독명": {"url": 주소, "until": 다시 물어볼 때}}
    private static let debugUrlKey = "debug_base_url"   // 시험용 빌드에서만 쓰는 다른 서버 주소
    private static let baseUrl = "https://api.panenka9.com"
    private static let tierKeys = ["슈퍼챔피언스", "챔피언스", "마스터", "월드클래스", "프로", "챌린저"]
    static let modeLabels = ["manager": "감독모드", "1vs1": "1vs1", "2vs2": "2vs2"]
    // 넥슨 등급 그림 번호(ico_rank0~20) 순서의 등급 이름 — 앱의 lib/utils/tier_names.dart와 같은 표
    private static let tierOrder = [
        "슈퍼 챔피언스", "챔피언스", "슈퍼 챌린지", "챌린저1", "챌린저2", "챌린저3", "마스터1", "마스터2", "마스터3",
        "월드클래스1", "월드클래스2", "월드클래스3", "프로1", "프로2", "프로3", "세미프로1", "세미프로2", "세미프로3",
        "유망주1", "유망주2", "유망주3",
    ]

    static var defaults: UserDefaults? { UserDefaults(suiteName: groupId) }

    /// 위젯에 보여 줄 감독
    struct Target {
        var name: String
        var mode: String
        var key: String { mode + "|" + name }
    }

    /// 매크로 계정으로 로그인해 있는지. 아니면(로그인 안 함 · 앱에서 가입한 계정) 감독명 랭킹을 보여 준다.
    static func isMacro(_ defaults: UserDefaults) -> Bool {
        let token = defaults.string(forKey: tokenKey) ?? ""
        return !token.isEmpty && defaults.string(forKey: accountTypeKey) != "public"
    }

    /// 보여 줄 감독들: 앱에서 지정한 감독(최대 3명, 지정한 순서), 없으면 앱에서 가입한 계정의 아이디(= 감독명). 둘 다 없으면 빈 목록.
    static func targets(_ defaults: UserDefaults) -> [Target] {
        var out: [Target] = []
        if let raw = defaults.string(forKey: pickedKey), let data = raw.data(using: .utf8),
           let decoded = try? JSONSerialization.jsonObject(with: data) {
            // 목록([{name, mode}, …]) — 한 명만 저장하던 모양({name, mode})도 읽는다
            let items = (decoded as? [[String: Any]]) ?? ((decoded as? [String: Any]).map { [$0] } ?? [])
            for item in items {
                let name = text(item["name"]).trimmingCharacters(in: .whitespaces)
                let mode = modeLabels[text(item["mode"])] != nil ? text(item["mode"]) : "manager"
                if name.isEmpty || out.contains(where: { $0.name == name && $0.mode == mode }) { continue }
                out.append(Target(name: name, mode: mode))
                if out.count >= maxManagers { break }
            }
        }
        if out.isEmpty {
            let token = defaults.string(forKey: tokenKey) ?? ""
            let username = (defaults.string(forKey: usernameKey) ?? "").trimmingCharacters(in: .whitespaces)
            if !token.isEmpty && !username.isEmpty { out.append(Target(name: username, mode: "manager")) }
        }
        return out
    }

    /// 저장해 둔 감독별 조회 값 {"모드|감독명": 응답 본문}
    private static func savedManagers(_ defaults: UserDefaults) -> [String: String] {
        guard let raw = defaults.string(forKey: managersJsonKey), let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return [:] }
        return object
    }

    /// 등급 이름 → 넥슨 등급 로고 주소. 감독모드용은 'MANAGER' 띠가 있는 그림, 1vs1·2vs2용은 띠가 없는 그림(앱 전적 목록과 같은 규칙).
    /// 표에 없는 이름(배치 경기 등)은 빈 글자.
    static func tierLogoAddress(_ tierText: String, managerBand: Bool) -> String {
        let clean = shortTier(tierText).replacingOccurrences(of: " ", with: "")
        guard !clean.isEmpty,
              let index = tierOrder.firstIndex(where: { $0.replacingOccurrences(of: " ", with: "") == clean }) else { return "" }
        return "https://ssl.nexon.com/s2/game/fo4/obt/rank/large/update_2026/ico_rank\(index)\(managerBand ? "_m" : "").png"
    }

    /// 저장해 둔 매크로 계정의 팀컬러 그림 주소 {"감독명": (주소, 다시 물어볼 때)}
    private static func savedCrests(_ defaults: UserDefaults) -> [String: (url: String, until: Double)] {
        guard let raw = defaults.string(forKey: crestsKey), let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else { return [:] }
        return object.mapValues { (text($0["url"]), ($0["until"] as? NSNumber)?.doubleValue ?? 0) }
    }

    /// 내 팀컬러는 경기 중 받은 값을 우선하고, 없는 계정만 감독명 조회로 알아 둔다.
    /// 조회 한 번마다 서버가 넥슨 랭킹을 읽으므로 6시간에 한 번만 묻고, 받지 못했으면 30분 뒤에 다시 묻는다.
    private static func refreshCrests(_ defaults: UserDefaults, accounts: [WidgetAccount], base: String, token: String) async {
        let names = accounts.map { $0.name }
        var saved = savedCrests(defaults).filter { names.contains($0.key) }
        let now = Date().timeIntervalSince1970
        var changed = false
        for account in accounts where !account.name.isEmpty {
            if let address = account.match?.myCrest, !address.isEmpty,
               saved[account.name]?.url != address || (saved[account.name]?.until ?? 0) < now {
                saved[account.name] = (address, now + 6 * 3600)
                changed = true
            }
        }
        let due = Array(names.filter { !$0.isEmpty && (saved[$0]?.until ?? 0) < now }.prefix(4))
        if due.isEmpty && !changed { return }
        await withTaskGroup(of: (String, String?).self) { group in
            for name in due {
                group.addTask { (name, await fetchOneManager(Target(name: name, mode: "manager"), base: base, token: token)) }
            }
            for await (name, body) in group {
                if let body = body, let data = body.data(using: .utf8),
                   let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    // 랭킹 1만 위 밖이면 그림 주소가 없다 → 빈 글자로 적어 둔다
                    let address = WidgetImages.secure(text((root["data"] as? [String: Any])?["team_color_img"]))
                    saved[name] = (address, now + 6 * 3600)
                } else {
                    saved[name] = (saved[name]?.url ?? "", now + 1800)
                }
            }
        }
        let object = saved.mapValues { ["url": $0.url, "until": $0.until] as [String: Any] }
        if let data = try? JSONSerialization.data(withJSONObject: object) {
            defaults.set(String(data: data, encoding: .utf8), forKey: crestsKey)
        }
    }

    static func tierKey(_ tierText: String) -> String {
        let clean = tierText.replacingOccurrences(of: " ", with: "")
        return tierKeys.first(where: { clean.contains($0) }) ?? "기타"
    }

    // ── 위젯 안에서 다음 계정 · 감독으로 넘기기 (2026-12-24) ──
    // 위젯마다(자리 이름 slot) 몇 칸 넘겼는지를 적어 둔다. 자리 이름은 "위젯 편집에서 고른 것#크기"라서
    // 편집에서 다른 계정을 고르면 넘긴 칸 수는 0부터 다시 센다.
    private static let shiftPrefix = "widget_shift_"
    private static let switchedKey = "widget_switched_at"

    /// 이 위젯이 넘긴 칸 수
    static func shift(slot: String) -> Int {
        max(0, defaults?.integer(forKey: shiftPrefix + slot) ?? 0)
    }

    /// 한 칸 넘긴다 (다음 계정 버튼). 넘긴 직후에는 서버에 다시 묻지 않고 저장해 둔 값으로 바로 그리게 시각을 적어 둔다.
    static func advance(slot: String) {
        guard let defaults = defaults else { return }
        defaults.set((shift(slot: slot) + 1) % 600, forKey: shiftPrefix + slot)
        defaults.set(Date().timeIntervalSince1970, forKey: switchedKey)
    }

    /// 방금(3초 안에) 다음 계정 버튼을 눌렀는가
    static var switchedJustNow: Bool {
        guard let defaults = defaults else { return false }
        return Date().timeIntervalSince1970 - defaults.double(forKey: switchedKey) < 3
    }

    /// 다음 조회에서는 저장해 둔 값을 쓰지 않고 새로 받는다 (새로고침 버튼)
    static func invalidate() {
        defaults?.set(0, forKey: stampKey)
        defaults?.set(0, forKey: triedKey)
    }

    /// 새로고침 버튼을 눌렀을 때: 그 자리에서 서버에 묻고, 결과 안내("21:40:07 확인" / "받지 못했습니다")를 잠깐 보이게 적어 둔다.
    /// 전에는 값이 그대로이거나 받지 못하면 화면이 전혀 안 바뀌어 눌러도 안 되는 것처럼 보였다(2026-12-24 실측).
    static func refreshByUser() async {
        guard let defaults = defaults else { return }
        invalidate()
        let before = Date().timeIntervalSince1970
        _ = await refresh()
        let received = defaults.double(forKey: stampKey) >= before
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "HH:mm:ss"
        let clock = formatter.string(from: Date())
        defaults.set(received ? clock + " 확인" : "받지 못했습니다", forKey: noteKey)
        defaults.set(received ? clock : "받지 못함", forKey: noteShortKey)
        defaults.set(Date().timeIntervalSince1970 + 6, forKey: noteUntilKey)
    }

    /// 지금 보여 줄 새로고침 안내 (없으면 nil). until: 안내를 거둘 시각
    static func activeNote() -> (text: String, short: String, until: Date)? {
        guard let defaults = defaults else { return nil }
        let until = defaults.double(forKey: noteUntilKey)
        guard until > Date().timeIntervalSince1970, let text = defaults.string(forKey: noteKey), !text.isEmpty else { return nil }
        return (text, defaults.string(forKey: noteShortKey) ?? text, Date(timeIntervalSince1970: until))
    }

    /// 서버에서 지금 값을 받아 저장한 뒤 화면 값으로 돌려준다. 받지 못하면 저장해 둔 값을 돌려준다.
    /// 위젯 여러 개가 한꺼번에 불러도 서버에는 한 번만 묻도록, 방금(5초 안에) 받은 값은 그대로 쓴다.
    static func refresh() async -> WidgetSnapshot {
        guard let defaults = defaults else { return WidgetSnapshot(accounts: [], fetchedAt: "", needLogin: true) }
        if !isMacro(defaults) { return await refreshManager(defaults) }
        let token = defaults.string(forKey: tokenKey) ?? ""
        if token.isEmpty {
            defaults.set(true, forKey: needLoginKey)
            return load()
        }
        if Date().timeIntervalSince1970 - defaults.double(forKey: stampKey) < 5 { return load() }
        // 방금(5초 안에) 물어봤는데 받지 못했으면 다시 묻지 않는다 — 전에는 받지 못한 순간 놓인 위젯 수만큼 한꺼번에 물었다(실측 8건)
        if Date().timeIntervalSince1970 - defaults.double(forKey: triedKey) < 5 { return load() }
        defaults.set(Date().timeIntervalSince1970, forKey: triedKey)
        var base = baseUrl
        #if DEBUG
        if let other = defaults.string(forKey: debugUrlKey), !other.isEmpty { base = other }
        #endif
        guard let url = URL(string: base + "/api/user/dashboard/status?lite=1") else { return load() }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 {
                defaults.set(true, forKey: needLoginKey)
            } else if code == 200,
                      let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      (object["success"] as? Bool) == true {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "ko_KR")
                formatter.dateFormat = "HH:mm"
                defaults.set(String(data: data, encoding: .utf8), forKey: jsonKey)
                defaults.set(formatter.string(from: Date()), forKey: timeKey)
                defaults.set(Date().timeIntervalSince1970, forKey: stampKey)
                defaults.set(false, forKey: needLoginKey)
            }
        } catch {
            // 연결 실패 — 예전 값과 예전 시각을 그대로 둔다
        }
        // 오래 기다리다 받지 못한 경우에도 곧바로 다시 묻지 않도록, 끝난 때를 다시 적는다
        defaults.set(Date().timeIntervalSince1970, forKey: triedKey)
        if !defaults.bool(forKey: needLoginKey) {
            let accounts = parseAccounts(defaults.string(forKey: jsonKey))
            await refreshCrests(defaults, accounts: accounts, base: base, token: token)
        }
        let snap = load()
        await WidgetImages.fetch(snap.pictureAddresses)
        return snap
    }

    /// 감독명 랭킹 받기 (매크로 계정이 아닐 때). 지정한 감독이 여럿이면 한꺼번에 묻는다.
    /// 방금(5초 안에) 같은 감독들로 받은 값은 그대로 쓴다. 받지 못한 감독은 예전 값을 그대로 두고, 지정에서 빠진 감독의 값은 버린다.
    private static func refreshManager(_ defaults: UserDefaults) async -> WidgetSnapshot {
        let targets = targets(defaults)
        if targets.isEmpty { return load() }
        let listKey = targets.map { $0.key }.joined(separator: "\n")
        let fresh = Date().timeIntervalSince1970 - defaults.double(forKey: stampKey) < 5
        if fresh && defaults.string(forKey: managersForKey) == listKey { return load() }
        var base = baseUrl
        #if DEBUG
        if let other = defaults.string(forKey: debugUrlKey), !other.isEmpty { base = other }
        #endif
        let token = defaults.string(forKey: tokenKey) ?? ""
        let server = base
        var bodies: [String: String] = [:]
        await withTaskGroup(of: (String, String?).self) { group in
            for target in targets {
                group.addTask { (target.key, await fetchOneManager(target, base: server, token: token)) }
            }
            for await (key, body) in group {
                if let body = body { bodies[key] = body }
            }
        }
        let old = savedManagers(defaults)
        var merged: [String: String] = [:]
        for target in targets {
            if let body = bodies[target.key] ?? old[target.key] { merged[target.key] = body }
        }
        if let data = try? JSONSerialization.data(withJSONObject: merged) {
            defaults.set(String(data: data, encoding: .utf8), forKey: managersJsonKey)
        }
        if !bodies.isEmpty {
            defaults.set(listKey, forKey: managersForKey)
            defaults.set(Date().timeIntervalSince1970, forKey: stampKey)
        }
        let snap = load()
        await WidgetImages.fetch(snap.pictureAddresses)
        return snap
    }

    /// 감독 한 명의 랭킹 응답 본문. 받지 못했으면 nil.
    private static func fetchOneManager(_ target: Target, base: String, token: String) async -> String? {
        guard var parts = URLComponents(string: base + "/api/user/lookup/manager") else { return nil }
        parts.queryItems = [URLQueryItem(name: "name", value: target.name), URLQueryItem(name: "mode", value: target.mode)]
        // 감독명에 '+'가 있으면 서버가 빈칸으로 읽으므로 따로 바꿔 준다
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 9)
        if !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if (response as? HTTPURLResponse)?.statusCode == 200,
               let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               (object["success"] as? Bool) == true {
                return String(data: data, encoding: .utf8)
            }
        } catch {
            // 연결 실패 — 예전 값을 그대로 둔다
        }
        return nil
    }

    /// 저장해 둔 값을 화면 값으로 바꾼다 (주 계정이 맨 앞)
    static func load() -> WidgetSnapshot {
        guard let defaults = defaults else { return WidgetSnapshot(accounts: [], fetchedAt: "", needLogin: true) }
        if !isMacro(defaults) {
            let saved = savedManagers(defaults)
            var managers = targets(defaults).map { target -> WidgetManager in
                var manager = parseManager(saved[target.key], target)
                    ?? WidgetManager(name: target.name, modeLabel: modeLabels[target.mode] ?? "", state: .pending)
                manager.key = target.key
                return manager
            }
            // 지정한 감독이 없으면 "감독을 지정해 주세요" 한 장
            if managers.isEmpty { managers = [WidgetManager(name: "", modeLabel: "", state: .empty)] }
            return WidgetSnapshot(accounts: [], fetchedAt: "", needLogin: false, managers: managers)
        }
        let token = defaults.string(forKey: tokenKey) ?? ""
        let needLogin = defaults.bool(forKey: needLoginKey) || token.isEmpty
        let accounts = needLogin ? [] : parseAccounts(defaults.string(forKey: jsonKey))
        return WidgetSnapshot(accounts: accounts, fetchedAt: defaults.string(forKey: timeKey) ?? "", needLogin: needLogin)
    }

    /// 감독명 조회 응답을 화면 값으로 바꾼다. 읽지 못하면 nil.
    static func parseManager(_ body: String?, _ target: Target) -> WidgetManager? {
        guard let body = body, let data = body.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var manager = WidgetManager(name: target.name, modeLabel: modeLabels[target.mode] ?? "", state: .ranked)
        let dateInfo = text(root["date_info"])
        if let range = dateInfo.range(of: "\\d{1,2}시", options: .regularExpression) {
            manager.asOf = String(Int(dateInfo[range].dropLast()) ?? 0) + "시"
        }
        // 최고 등급: 지금 보는 모드의 것 (2vs2는 넥슨이 주지 않는다)
        if let best = (root["max_division"] as? [String: Any])?[target.mode] as? [String: Any] {
            let tier = text(best["tier"])
            let date = text(best["date"])
            if !tier.isEmpty { manager.bestTier = date.isEmpty ? tier : tier + " · " + date }
        }
        if (root["found"] as? Bool) != true {
            manager.state = (root["api_found"] as? Bool) == true ? .out : .notFound
            return manager
        }
        let d = (root["data"] as? [String: Any]) ?? [:]
        let field = { (key: String) in text(d[key]).trimmingCharacters(in: .whitespaces) }
        // 등급 이름은 그림 번호에서 다시 구한다 (서버 글자는 옛 표 때문에 틀릴 때가 있다 — 앱과 같은 방식)
        var tierText = field("tier") == "티어 정보 없음" ? "" : field("tier")
        let iconFile = field("tier_icon").split(separator: "/").last.map(String.init) ?? ""
        if let range = iconFile.range(of: "ico_rank\\d+", options: .regularExpression),
           let index = Int(iconFile[range].dropFirst("ico_rank".count)), tierOrder.indices.contains(index) {
            tierText = tierOrder[index]
        }
        let record = field("wdl").split(separator: "|").map { number(String($0)) }
        manager.tierText = tierText
        manager.tierKey = tierKey(tierText)
        manager.score = number(d["score"])
        manager.rank = number(d["rank"])
        manager.winRate = field("win_rate")
        manager.topPct = (d["win_rate_top_pct"] as? NSNumber)?.doubleValue
        manager.pool = (d["win_rate_pool"] as? NSNumber)?.intValue ?? 0
        manager.wins = record.count > 0 ? record[0] : ""
        manager.draws = record.count > 1 ? record[1] : ""
        manager.losses = record.count > 2 ? record[2] : ""
        manager.price = field("price")
        manager.teamColor = field("team_color")
        manager.tierLogo = tierLogoAddress(tierText, managerBand: target.mode == "manager")
        manager.crest = WidgetImages.secure(field("team_color_img"))
        manager.formation = field("formation")
        return manager
    }

    static func parseAccounts(_ body: String?) -> [WidgetAccount] {
        guard let body = body, let data = body.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = object["accounts"] as? [[String: Any]] else { return [] }
        let crests = defaults.map(savedCrests) ?? [:]
        let parsed = list.map { item -> (Bool, WidgetAccount) in
            var account = parseAccount(item)
            account.tierLogo = tierLogoAddress(account.tierText, managerBand: true)   // 매크로는 감독모드
            let liveCrest = account.match?.myCrest ?? ""
            account.crest = liveCrest.isEmpty ? WidgetImages.secure(crests[account.name]?.url ?? "") : liveCrest
            return ((item["is_primary"] as? Bool) ?? false, account)
        }
        return parsed.filter { $0.0 }.map { $0.1 } + parsed.filter { !$0.0 }.map { $0.1 }
    }

    private static func text(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return ""
    }

    private static func number(_ value: Any?) -> String {
        let raw = text(value).replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        guard let n = Double(raw) else { return "" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: n.rounded())) ?? ""
    }

    // 매크로가 보내는 정수와 단위가 붙은 글자를 함께 읽는다. 소수는 반올림해 다른 경기와 맞추지 않는다.
    private static func rankValue(_ value: Any?, unit: Character) -> String {
        if let n = value as? NSNumber, String(cString: n.objCType) == "c" { return "" }
        var raw = text(value).trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.last == unit { raw.removeLast() }
        raw = raw.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        guard let n = Int(raw), n > 0 else { return "" }
        return n.formatted(.number.locale(Locale(identifier: "ko_KR")))
    }

    // 점수와 순위는 따로 갱신된다. 이번 표시값과 짝이 맞는 쪽만 직전 경기 변동을 쓴다.
    private static func rankDelta(_ view: [String: Any]?, field: String, value: String) -> Int? {
        guard let view = view, (view["placement"] as? Bool) != true,
              field != "rank" || (view["show_rank"] as? Bool) == true,
              let current = Int(value.replacingOccurrences(of: ",", with: "")), current > 0,
              let after = view[field + "_after"] as? NSNumber,
              let delta = view[field + "_delta"] as? NSNumber,
              // JSON의 true/false도 NSNumber로 변환되므로 숫자로 받지 않는다.
              String(cString: after.objCType) != "c", String(cString: delta.objCType) != "c",
              Int(after.stringValue) == current else { return nil }
        return Int(delta.stringValue)
    }

    private static func doubles(_ value: Any?) -> [Double] {
        (value as? [Any])?.compactMap { ($0 as? NSNumber)?.doubleValue } ?? []
    }

    private static func validClock(_ value: String) -> Bool {
        value.range(of: "^[0-9]{1,3}:[0-5][0-9]$", options: .regularExpression) != nil
    }

    private static func minuteOf(_ clock: String) -> Double {
        let parts = clock.split(separator: ":")
        let minutes = Double(parts.first ?? "0") ?? 0
        let seconds = parts.count > 1 ? (Double(parts[1]) ?? 0) : 0
        return minutes + seconds / 60
    }

    private static func parseAccount(_ a: [String: Any]) -> WidgetAccount {
        let name = text(a["username"])
        var tierText = text(a["tier"])
        if tierText == "-" { tierText = "" }
        let online = text(a["status"]) == "online"
        let view = online ? a["live_view"] as? [String: Any] : nil
        let placement = (view?["placement"] as? Bool) == true
        // 배치 경기 진행 중에는 등급·랭킹 점수·순위가 아직 없다 → 등급 자리에 '배치 경기'라고 쓴다(매크로 미니모드와 같은 표기)
        if placement { tierText = "배치 경기" }
        let mode = text(a["mode"])
        let ingameTime = text(a["ingame_time"])
        let clockOk = validClock(ingameTime)
        let isPenalty = ingameTime == "승부차기중"

        let record = text(a["record"]).split(separator: "-").map { Int($0) ?? 0 }
        let wins = record.count > 0 ? record[0] : 0
        let draws = record.count > 1 ? record[1] : 0
        let losses = record.count > 2 ? record[2] : 0

        var recent: [Character] = []
        for raw in (a["recent_results"] as? [Any]) ?? [] {
            let value = (raw as? [String: Any]).map { text($0["result"]) } ?? text(raw)
            switch value {
            case "WIN": recent.append("W")
            case "DRAW": recent.append("D")
            case "LOSE": recent.append("L")
            default: break
            }
        }

        let score = placement ? "" : rankValue(a["score"], unit: "점")
        let rankNumber = placement || (view?["show_rank"] as? Bool) == false ? "" : rankValue(a["rank"], unit: "위")
        let rank = rankNumber.isEmpty ? "" : rankNumber + "위"

        var match: WidgetMatch?
        var title = ""
        var sub = ""
        var running = online && !mode.isEmpty && mode != "stopped" && mode != "정지"
        var lastMatch: WidgetLastMatch?

        func intOf(_ key: String, _ fallback: Int) -> Int { (a[key] as? NSNumber)?.intValue ?? fallback }

        if let view = view {
            // 직전 경기 줄 (상태 판의 줄 목록에서 찾는다)
            for row in (view["rows"] as? [[String: Any]]) ?? [] where text(row["label"]).contains("직전") && !text(row["score"]).isEmpty {
                lastMatch = WidgetLastMatch(score: text(row["score"]), result: text(row["result"]))
            }
            if (view["in_match"] as? Bool) == true {
                var phase = text(view["phase"])
                let penalty = isPenalty || phase == "승부차기"
                if penalty { phase = "승부차기" }
                let rawClock = clockOk ? ingameTime : text(view["clock"])
                let clock = !penalty && validClock(rawClock) ? rawClock : ""
                let minute = penalty ? 120.0 : minuteOf(clock)
                let myName = text(view["my_name"]).trimmingCharacters(in: .whitespacesAndNewlines)
                let oppName = text(view["opp_name"]).trimmingCharacters(in: .whitespacesAndNewlines)
                match = WidgetMatch(
                    phase: phase, clock: clock, minute: minute,
                    myName: myName.isEmpty ? name : myName, oppName: oppName,
                    myScore: intOf("ingame_my_score", (view["my_score"] as? NSNumber)?.intValue ?? 0),
                    oppScore: intOf("ingame_opp_score", (view["opp_score"] as? NSNumber)?.intValue ?? 0),
                    myGoalMinutes: doubles(view["my_goal_minutes"]), oppGoalMinutes: doubles(view["opp_goal_minutes"]),
                    myCrest: WidgetImages.secure(text(view["my_icon"])),
                    oppCrest: WidgetImages.secure(text(view["opp_icon"])))
                running = true
            } else {
                title = text(view["title"])
                sub = text(view["sub"])
                running = text(view["dot"]) == "run"
            }
        } else if online && (clockOk || isPenalty) {
            // 옛 매크로: 시간·점수만 온다
            match = WidgetMatch(
                phase: isPenalty ? "승부차기" : "", clock: isPenalty ? "" : ingameTime,
                minute: isPenalty ? 120 : minuteOf(ingameTime), myName: name, oppName: "",
                myScore: intOf("ingame_my_score", 0), oppScore: intOf("ingame_opp_score", 0),
                myGoalMinutes: [], oppGoalMinutes: [])
            running = true
        } else if online && ingameTime == "매칭대기중" {
            title = "매칭 대기 중"; running = true
        }

        if !online {
            title = "꺼져 있음"
            let ago = text(a["time_ago"])
            sub = (!ago.isEmpty && ago != "알 수 없음") ? "마지막 활동 " + ago : ""
            running = false
        } else if match == nil && title.isEmpty {
            title = running ? "실행 중" : "대기"
        }

        return WidgetAccount(
            name: name, tierKey: tierKey(tierText), tierText: tierText, score: score, rank: rank,
            online: online, running: running, match: match, stateTitle: title, stateSub: sub, lastMatch: lastMatch,
            wins: wins, draws: draws, losses: losses, recent: Array(recent.suffix(20)),
            scoreDelta: rankDelta(view, field: "score", value: score),
            rankDelta: rankDelta(view, field: "rank", value: rankNumber))
    }
}
