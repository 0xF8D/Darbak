// خطوتك — © 0xF8D
//
// التحديث بالخلفية (بدون ما تفتح التطبيق):
// ١) «صحتي» توقظ التطبيق كل ما تنحفظ خطوات جديدة (كل ساعة تقريبا) ← نرسل أرقامك للقروب.
//    لازم نسجل المراقبة أول ما يشتغل التطبيق (حتى لو iOS شغله بالخلفية)، عشان كذا هنا.
// ٢) «التحديث التلقائي» (اختياري): iOS يوقظ التطبيق لما تتحرك مسافة (تقريبا ٥٠٠ متر)،
//    فنحدث خطواتك وأنت تمشي حتى لو التطبيق مقفول. ما نحفظ موقعك ولا نرسله، ياخذ بطارية قليلة جدا.
// ٣) Background App Refresh (iOS يقرر متى).

import CoreLocation
import UIKit

final class BackgroundSync: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = BackgroundSync()

    private let manager = CLLocationManager()
    private var lastRun = Date.distantPast
    private var task: UIBackgroundTaskIdentifier = .invalid

    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "autoSync")
            apply()
        }
    }
    @Published private(set) var status: CLAuthorizationStatus

    override init() {
        enabled = UserDefaults.standard.bool(forKey: "autoSync")
        status = CLLocationManager().authorizationStatus
        super.init()
        manager.delegate = self
        manager.pausesLocationUpdatesAutomatically = true
    }

    /// أول ما يشتغل التطبيق (حتى بالخلفية)
    func launch() {
        HealthStore.shared.startBackgroundObserver()
        apply()
    }

    var needsAlways: Bool { enabled && status != .authorizedAlways }

    private func apply() {
        guard CLLocationManager.significantLocationChangeMonitoringAvailable() else { return }
        if enabled {
            switch manager.authorizationStatus {
            case .notDetermined:
                manager.requestAlwaysAuthorization()
            case .authorizedWhenInUse:
                // نطلب «دايما» (iOS يسأل مرة وحدة بس)
                manager.requestAlwaysAuthorization()
                manager.startMonitoringSignificantLocationChanges()
            case .authorizedAlways:
                manager.startMonitoringSignificantLocationChanges()
            default:
                break
            }
        } else {
            manager.stopMonitoringSignificantLocationChanges()
        }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        DispatchQueue.main.async {
            self.status = m.authorizationStatus
            if self.enabled, m.authorizationStatus == .authorizedAlways || m.authorizationStatus == .authorizedWhenInUse {
                m.startMonitoringSignificantLocationChanges()
            }
        }
    }

    /// iOS صحّى التطبيق لأنك تحركت: نحدث خطواتك ونرسلها (ما نستخدم الموقع نفسه)
    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        wake()
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}

    /// تحديث بالخلفية (مرة كل ٥ دقايق بالكثير)
    func wake() {
        guard Date().timeIntervalSince(lastRun) > 5 * 60 else { return }
        lastRun = Date()
        if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
        task = UIApplication.shared.beginBackgroundTask(withName: "darbak.wake") { [weak self] in
            self?.finish()
        }
        Task {
            await HealthStore.shared.backgroundRefresh()
            await MainActor.run { self.finish() }
        }
    }

    private func finish() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
