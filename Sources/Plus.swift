// خطوتك — © 0xF8D
//
// «خطوتك بلس»: ينشئ لين ٣ قروبات (كل قروب لين ٥٠ شخص)، ويسوي تحديات، ويطلع حوله إطار ذهبي.
// حاليا تجريبي: يتفعل بضغطة بدون دفع. لما ينزل على الآب ستور يصير شراء مرة وحدة.

import SwiftUI

final class PlusStore: ObservableObject {
    static let shared = PlusStore()

    static let price = "١٩٫٩٩ ر.س"
    static let maxGroups = 3
    static let maxMembers = 50

    @Published private(set) var active: Bool

    init() {
        active = UserDefaults.standard.bool(forKey: "plusActive")
    }

    /// تجريبي: بدون دفع
    func activate() {
        set(true)
        Haptics.success()
    }

    func deactivate() {
        set(false)
    }

    private func set(_ v: Bool) {
        active = v
        UserDefaults.standard.set(v, forKey: "plusActive")
        FriendStore.shared.plusChanged()
        ThemeStore.shared.plusChanged()
    }
}

// MARK: - صفحة الاشتراك

struct PlusView: View {
    @ObservedObject private var plus = PlusStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var glow = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Palette.text2)
                                .frame(width: 34, height: 34)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                    }
                    .padding(.top, 14)

                    ZStack {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(LinearGradient(colors: [Palette.goldLight, Palette.gold, Palette.goldDeep],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 96, height: 96)
                            .shadow(color: Palette.gold.opacity(glow ? 0.8 : 0.4), radius: glow ? 34 : 18)
                        Image(systemName: "crown.fill")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(Color(hex: 0x3A2600))
                    }
                    .padding(.top, 4)

                    HStack(spacing: 8) {
                        Text("خطوتك")
                            .foregroundStyle(.white)
                        Text("بلس")
                            .foregroundStyle(LinearGradient(colors: [Palette.goldLight, Palette.gold],
                                                            startPoint: .top, endPoint: .bottom))
                    }
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .padding(.top, 16)

                    Text(plus.active ? "مفعّل عندك ✓" : "سوّ قروبك وتحدى أخوياك")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(plus.active ? Palette.green : Palette.text2)
                        .padding(.top, 4)

                    VStack(spacing: 0) {
                        feature("person.3.fill", "أنشئ لين ٣ قروبات", "كل قروب لين ٥٠ شخص، ودخولهم مجاني")
                        feature("flag.checkered", "تحديات على كيفك", "خطوات، طوابق، مسافة، أو أيام الهدف، وبالمدة اللي تبيها")
                        feature("lock.shield.fill", "قروب خاص", "محد يدخل إلا لما توافق عليه")
                        feature("person.badge.key.fill", "مشرفين", "تعطي أحد إشراف يقبل الطلبات معك")
                        feature("bell.badge.fill", "«تعداك فلان»", "يوصلك تنبيه لو أحد سبقك اليوم أو في التحدي")
                        feature("figure.walk.motion", "خله يمشي 👊", "ترسل لأحد في القروب «قم امشِ» ويوصله تنبيه")
                        feature("rectangle.on.rectangle", "ويدجت القروب", "على شاشة القفل: مركزك وكم باقي لك على اللي قدامك")
                        feature("paintpalette.fill", "ثيمات", "ليلي، ذهبي، ياقوتي، وزمردي")
                        feature("sparkles", "هالة ذهبية", "حول صورتك في كل القروبات، والكل يعرف إنك داعم", last: true)
                    }
                    .padding(.horizontal, 16)
                    .glassCard(tint: Palette.gold)
                    .padding(.top, 22)

                    if plus.active {
                        Button {
                            plus.deactivate()
                        } label: {
                            Text("إلغاء التفعيل (تجريبي)")
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.pink))
                        .padding(.top, 22)
                    } else {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(PlusStore.price)
                                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Palette.gold)
                                Text("مرة وحدة · مدى الحياة")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Palette.text2)
                            }
                            Spacer()
                            Text("بدون اشتراك شهري")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: 0x3A2600))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Palette.gold, in: Capsule())
                        }
                        .padding(16)
                        .background(Palette.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.gold, lineWidth: 1.5))
                        .padding(.top, 20)

                        Button {
                            plus.activate()
                        } label: {
                            Label("فعّل بلس", systemImage: "crown.fill")
                        }
                        .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))
                        .padding(.top, 14)

                        Text("نسخة تجريبية: يتفعل بدون دفع")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text3)
                            .padding(.top, 10)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .screenWidth()
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private func feature(_ icon: String, _ title: String, _ sub: String, last: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.gold)
                .frame(width: 38, height: 38)
                .background(Palette.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(sub)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
        }
    }
}
