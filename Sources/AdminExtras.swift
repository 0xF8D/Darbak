// خطوتك — © 0xF8D
//
// إضافات لوحة الأدمن: البلاغات، عرض سعر بلس، بلس مجاني لأحد، وتعديل تحديات الأسبوع والشهر.
// السيرفر: supabase/v5.sql

import SwiftUI
import UIKit

struct AdminExtras: Decodable {
    struct Report: Decodable, Identifiable {
        let id: Int
        let reason: String
        let group: String?
        let created: Double
        let target: String
        let targetName: String
        let reporterName: String
        let count: Int
    }

    let reports: [Report]
    let granted: [String]
    let hidden: [String]
    let plusOffer: Bool?
    let plusOfferText: String?
    let storeUrl: String?
    let challenges: [String: [String: Int]]?

    func isGranted(_ id: String) -> Bool { granted.contains { $0.lowercased() == id.lowercased() } }
    func isHidden(_ id: String) -> Bool { hidden.contains { $0.lowercased() == id.lowercased() } }
}

typealias AdminAction = (_ fn: String, _ params: [String: Any], _ done: String) async -> Void

// MARK: - سعر بلس

struct PlusAdminCard: View {
    let extras: AdminExtras
    let act: AdminAction
    @State private var offer = false
    @State private var text = ""
    @State private var store = ""
    @State private var filled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("سعر بلس", systemImage: "crown.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("الأسعار نفسها تتحدد في App Store Connect: منتج عادي (com.f8d.steps.plus) ومنتج عرض (com.f8d.steps.plus.offer). من هنا تختار أي واحد يطلع للناس.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: $offer) {
                Text("شغّل سعر العرض")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .tint(Palette.gold)
            InputField(title: "نص العرض (يطلع فوق السعر)", text: $text, placeholder: "مثلا: عرض الإطلاق 🔥")
            InputField(title: "رابط التطبيق في الآب ستور (للتحديث)", text: $store, placeholder: "https://apps.apple.com/app/id...")
            Button {
                hideKeyboard()
                Task {
                    await act("darbak_admin_set_plus_offer",
                              ["p_offer": offer, "p_text": text, "p_store": store],
                              offer ? "شغّلت العرض" : "انحفظ")
                }
            } label: {
                Label("حفظ", systemImage: "checkmark")
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.gold, Palette.orange]))
        }
        .padding(16)
        .glassCard(tint: Palette.gold)
        .onAppear {
            guard !filled else { return }
            filled = true
            offer = extras.plusOffer ?? false
            text = extras.plusOfferText ?? ""
            store = extras.storeUrl ?? ""
        }
    }
}

// MARK: - التحديات

struct ChallengesAdminCard: View {
    let extras: AdminExtras
    let act: AdminAction
    @EnvironmentObject var health: HealthStore
    @State private var month = false
    @State private var total = ""
    @State private var thr = ""
    @State private var days = ""
    @State private var big = ""
    @State private var xp = ""

    private var key: String {
        let cal = AppCalendar.local
        if month {
            let start = cal.dateInterval(of: .month, for: Date())?.start ?? Date()
            return ChallengeOverrides.monthKey(start)
        }
        let start = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return ChallengeOverrides.weekKey(start)
    }

    private var current: [String: Int] { extras.challenges?[key] ?? [:] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("تحديات الأسبوع والشهر", systemImage: "flag.checkered")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("تتحدد تلقائي لكل شخص حسب معدله. لو كتبت رقم هنا، يصير نفسه للكل في الفترة الحالية. اللي تخليه فاضي يبقى تلقائي.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text2)
                .fixedSize(horizontal: false, vertical: true)

            Picker("", selection: $month) {
                Text("هذا الأسبوع").tag(false)
                Text("هذا الشهر").tag(true)
            }
            .pickerStyle(.segmented)

            Text(current.isEmpty ? "الحين: تلقائي" : "الحين: معدّل من الأدمن")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(current.isEmpty ? Palette.text3 : Palette.orange)

            field("مجموع الخطوات", $total, "مثلا \(month ? "200000" : "50000")")
            HStack(spacing: 8) {
                field("خطوات اليوم", $thr, month ? "7000" : "8000")
                field("كم يوم", $days, month ? "20" : "4")
            }
            HStack(spacing: 8) {
                field("أكبر يوم", $big, month ? "20000" : "15000")
                field("XP لكل تحدي", $xp, month ? "400" : "150")
            }

            HStack(spacing: 10) {
                Button {
                    hideKeyboard()
                    let data = payload()
                    Task { await act("darbak_admin_set_challenges", ["p_key": key, "p_data": data], "انحفظت التحديات للكل") }
                } label: {
                    Label("حفظ للكل", systemImage: "checkmark")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                if !current.isEmpty {
                    Button {
                        clear()
                        Task { await act("darbak_admin_set_challenges", ["p_key": key, "p_data": [String: Int]()], "رجعت تلقائي") }
                    } label: {
                        Label("رجّعها تلقائي", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.pink))
                }
            }
        }
        .padding(16)
        .glassCard()
        .onAppear { fill() }
        .onChange(of: month) { _ in fill() }
    }

    private func field(_ title: String, _ text: Binding<String>, _ placeholder: String) -> some View {
        InputField(title: title, text: text, placeholder: placeholder, keyboard: .numberPad)
    }

    private func fill() {
        let c = current
        total = c["total"].map(String.init) ?? ""
        thr = c["thr"].map(String.init) ?? ""
        days = c["days"].map(String.init) ?? ""
        big = c["big"].map(String.init) ?? ""
        xp = c["xp"].map(String.init) ?? ""
    }

    private func clear() {
        total = ""; thr = ""; days = ""; big = ""; xp = ""
    }

    private func payload() -> [String: Int] {
        var out: [String: Int] = [:]
        func put(_ k: String, _ v: String, _ lo: Int, _ hi: Int) {
            let digits = v.filter(\.isASCII).filter(\.isNumber)
            if let n = Int(digits), n > 0 { out[k] = min(max(n, lo), hi) }
        }
        put("total", total, 1_000, 3_000_000)
        put("thr", thr, 500, 100_000)
        put("days", days, 1, 31)
        put("big", big, 1_000, 150_000)
        put("xp", xp, 1, 5_000)
        return out
    }
}

// MARK: - البلاغات

struct ReportsAdminList: View {
    let extras: AdminExtras
    let act: AdminAction

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "ar_SA")
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(extras.reports.isEmpty ? "ما فيه بلاغات ✓" : "\(Fmt.num(extras.reports.count)) بلاغ · الأحدث فوق")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
            ForEach(extras.reports) { r in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(r.targetName)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        if r.count > 1 {
                            Text("\(Fmt.num(r.count)) بلاغات")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.pink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Palette.pink.opacity(0.15), in: Capsule())
                        }
                        Spacer()
                        Text(Self.relative.localizedString(for: Date(timeIntervalSince1970: r.created), relativeTo: Date()))
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(Palette.text3)
                    }
                    Text("السبب: \(r.reason) · من: \(r.reporterName)\(r.group.map { " · قروب \($0)" } ?? "")")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    HStack(spacing: 8) {
                        Button("سمّه «مستخدم»") {
                            Task { await act("darbak_admin_rename", ["p_member": r.target, "p_name": "مستخدم"], "تغير اسمه") }
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.orange))
                        Button("اخفه من الصدارة") {
                            Task {
                                await act("darbak_admin_set_member", ["p_member": r.target, "p_field": "hidden", "p_value": true], "انخفى من الصدارة")
                                await act("darbak_admin_resolve_report", ["p_report": r.id], "تم")
                            }
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.pink))
                        Button("تجاهل") {
                            Task { await act("darbak_admin_resolve_report", ["p_report": r.id], "انشال البلاغ") }
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.text2))
                    }
                }
                .padding(12)
                .glassCard(radius: 16, tint: Palette.pink)
            }
        }
    }
}


// MARK: - منظور غير مشترك

struct PreviewFreeCard: View {
    @ObservedObject private var plus = PlusStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $plus.previewFree) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("👀 شوف التطبيق كغير مشترك")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("يقفل عليك ميزات بلس عشان تشوف وش يشوف المجاني. طفّه ويرجع لك بلس.")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Palette.gold)
        }
        .padding(16)
        .glassCard(tint: Palette.gold)
    }
}


// MARK: - وضع العرض (للتصوير)

struct DemoModeCard: View {
    @State private var on = DemoMode.on
    @State private var streak = String(DemoMode.streak)
    @State private var freezes = String(DemoMode.freezes)
    @State private var steps = Double(DemoMode.steps)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $on) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("📸 وضع العرض (للتصوير)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("يغير خطوات اليوم والسلسلة والتجميد عندك بس، عشان الصور. ما ينرسل للسيرفر، والناس يشوفون رقمك الحقيقي.")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Palette.orange)
            if on {
                VStack(alignment: .leading, spacing: 4) {
                    Text("خطوات اليوم: \(Fmt.num(Int(steps)))")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Slider(value: $steps, in: 0...25_000, step: 100)
                        .tint(Palette.cyan)
                    Text("صفر = خطواتك الحقيقية")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
                HStack(spacing: 8) {
                    InputField(title: "السلسلة 🔥", text: $streak, placeholder: "67", keyboard: .numberPad)
                    InputField(title: "التجميد ❄️", text: $freezes, placeholder: "4", keyboard: .numberPad)
                }
            }
        }
        .padding(16)
        .glassCard(tint: Palette.orange)
        .onChange(of: on) { _ in apply() }
        .onChange(of: streak) { _ in apply() }
        .onChange(of: freezes) { _ in apply() }
        .onChange(of: steps) { _ in apply() }
    }

    private func apply() {
        DemoMode.on = on
        DemoMode.streak = min(max(Int(streak.filter(\.isNumber)) ?? 0, 0), 5000)
        DemoMode.freezes = min(max(Int(freezes.filter(\.isNumber)) ?? 0, 0), 8)
        DemoMode.steps = Int(steps)
        HealthStore.shared.tick(force: true)
    }
}
