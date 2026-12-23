import Flutter
import UIKit
import UserNotifications
import FirebaseMessaging
import WidgetKit

// Flutter 3.35+ 새 형식(FlutterImplicitEngineDelegate). 맥 빌드 도구가 자동 이관한 형식과 동일하게 맞춤 (2026-09-05).
// 플러그인 등록과 메서드 채널 생성은 didInitializeImplicitFlutterEngine에서 한다
// (UIScene 수명주기에서는 didFinishLaunching 시점에 window가 nil이라 옛 방식은 충돌 위험).
//
// APNs 등록 보강 (1.0.9+12 실기: 30초 동안 등록 성공/실패 콜백이 하나도 오지 않음 = '요청이 나가지 않았거나 응답이 없음'):
//  - firebase_messaging 플러그인은 UIApplicationDidFinishLaunchingNotification 관찰자 안에서만
//    registerForRemoteNotifications()와 앱 대리자 등록을 수행한다. 그 시점을 놓치면 등록이 영영 안 된다.
//    → 여기서 직접 registerForRemoteNotifications()를 호출한다(여러 번 불러도 무해).
//  - 토큰이 오면 Firebase Messaging에 직접 넘긴다(플러그인 대리자 등록이 빠졌어도 FCM 토큰 발급 가능).
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // APNs 등록 결과를 Dart(FCMService)에 알리기 위한 채널
  // Dart가 물어보면(getApnsStatus) 돌려주며, 결과가 오면 바로 밀어 넣는다(apnsStatus).
  private var apnsStatus: [String: Any] = ["state": "pending"]
  private var apnsChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // APNs 등록을 직접 요청 — 알림 권한과 무관하게 기기 토큰이 발급되며, 실패 시 didFail 콜백으로 이유가 온다
    application.registerForRemoteNotifications()
    apnsStatus["requested"] = true
    apnsStatus["requestedAt"] = ISO8601DateFormatter().string(from: Date())
    // 앱 활성화 알림을 NotificationCenter로 관찰 (2026-09-12): UIScene 수명주기(새 Flutter iOS 구조)에서는
    // 앱 대리자의 applicationDidBecomeActive가 호출되지 않아 09-11의 오버라이드 방식이 동작하지 않았음(TestFlight 실기).
    NotificationCenter.default.addObserver(
      self, selector: #selector(clearBadge),
      name: UIApplication.didBecomeActiveNotification, object: nil)
    clearBadge()
    // 홈·잠금 화면 위젯 (2026-12-23): 앱을 열 때와 나갈 때 로그인 토큰을 위젯에 건네고 위젯을 다시 그리게 한다
    NotificationCenter.default.addObserver(
      self, selector: #selector(syncWidget),
      name: UIApplication.didBecomeActiveNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(syncWidget),
      name: UIApplication.willResignActiveNotification, object: nil)
    return ok
  }

  // 위젯은 앱의 저장소를 읽지 못한다. 앱 그룹 저장소에 로그인 토큰을 복사해 두면 위젯이 그 토큰으로 서버에 묻는다.
  // 매크로 계정이 아니면 위젯은 감독명 랭킹을 보여 준다(2026-12-24) — 그래서 계정 종류 · 아이디 ·
  // 앱 검색 화면에서 지정한 "위젯에 보일 감독"도 함께 건넨다. 하나라도 바뀌면 위젯이 새 값을 받게 한다.
  @objc private func syncWidget() {
    guard let shared = UserDefaults(suiteName: "group.com.panenka9.app") else { return }
    var changed = false
    let token = UserDefaults.standard.string(forKey: "flutter.auth_token")
    if shared.string(forKey: "auth_token") != token {
      if let token = token, !token.isEmpty {
        shared.set(token, forKey: "auth_token")
        shared.set(false, forKey: "need_login")
      } else {
        shared.removeObject(forKey: "auth_token")
      }
      changed = true
    }
    // 앱 저장소의 값 이름 → 앱 그룹 저장소의 값 이름
    let copies = [
      ("flutter.account_type", "account_type"),
      ("flutter.username", "username"),
      ("flutter.widget_manager_v1", "widget_manager"),
    ]
    for (from, to) in copies {
      let value = UserDefaults.standard.string(forKey: from)
      if shared.string(forKey: to) != value {
        if let value = value, !value.isEmpty {
          shared.set(value, forKey: to)
        } else {
          shared.removeObject(forKey: to)
        }
        changed = true
      }
    }
    if changed { shared.set(0, forKey: "fetched_stamp") }
    WidgetCenter.shared.reloadAllTimelines()
  }

  // 아이콘 뱃지를 0으로. 앱 활성화(관찰자)·Dart 요청(채널 clearBadge)·구 방식 콜백 세 경로에서 호출된다.
  // 미확인 건수 추적이 없으므로 "앱을 열면 확인한 것"으로 간주한다. 두 API를 모두 써서 iOS 버전 차이를 흡수.
  @objc private func clearBadge() {
    UIApplication.shared.applicationIconBadgeNumber = 0
    if #available(iOS 16.0, *) {
      UNUserNotificationCenter.current().setBadgeCount(0) { error in
        if let error = error {
          NSLog("[BADGE] setBadgeCount(0) 실패: \(error.localizedDescription)")
        }
      }
    }
  }

  // 구 수명주기(UIScene 미사용)에서는 이 콜백도 온다 — 관찰자와 중복 호출돼도 무해
  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    clearBadge()
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "panenka/apns",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      if call.method == "getApnsStatus" {
        result(self?.apnsStatus ?? ["state": "unknown"])
      } else if call.method == "clearBadge" {
        // Dart 쪽 수명주기(resumed)에서 요청 — 네이티브 활성화 콜백이 안 오는 구조의 예비 경로
        self?.clearBadge()
        result(true)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    apnsChannel = channel
  }

  // APNs 등록 성공 — Firebase Messaging에 직접 전달 + super(플러그인 대리자 체인)도 유지
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    Messaging.messaging().apnsToken = deviceToken
    apnsStatus["state"] = "registered"
    apnsStatus["tokenLength"] = deviceToken.count
    apnsStatus["registeredAt"] = ISO8601DateFormatter().string(from: Date())
    apnsChannel?.invokeMethod("apnsStatus", arguments: apnsStatus)
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  // APNs 등록 실패 — 원인 문구(예: no valid 'aps-environment' entitlement string found)를 Dart로 전달
  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    let ns = error as NSError
    apnsStatus["state"] = "failed"
    apnsStatus["error"] = "\(ns.domain) \(ns.code): \(ns.localizedDescription)"
    apnsChannel?.invokeMethod("apnsStatus", arguments: apnsStatus)
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
}
