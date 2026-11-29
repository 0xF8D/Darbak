// خطوتك — © 0xF8D
//
// التحديث بالخلفية (بدون ما تفتح التطبيق):
// ١) «صحتي» توقظ التطبيق كل ما تنحفظ خطوات جديدة (كل ساعة تقريبا) ← نرسل أرقامك للقروب.
//    لازم نسجل المراقبة أول ما يشتغل التطبيق (حتى لو iOS شغله بالخلفية)، عشان كذا هنا.
// ٢) Background App Refresh (iOS يقرر متى).

import UIKit

final class BackgroundSync {
    static let shared = BackgroundSync()

    private var lastRun = Date.distantPast
    private var task: UIBackgroundTaskIdentifier = .invalid

    /// أول ما يشتغل التطبيق (حتى بالخلفية)
    func launch() {
        HealthStore.shared.startBackgroundObserver()
    }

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
