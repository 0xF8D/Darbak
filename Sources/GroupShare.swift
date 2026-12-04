// خطوتك — © 0xF8D
//
// سجل الأبطال، وبطاقة دعوة القروب (صورة فيها الكود).

import SwiftUI
import UIKit

// MARK: - سجل الأبطال

struct HistorySheet: View {
    @EnvironmentObject var friends: FriendStore
    let group: CloudGroup
    @State private var items: [HistoryItem]?
    @State private var loading = true

    private struct Champ: Identifiable {
        let id: String
        let name: String
        let level: Int
        let plus: Bool
        let wins: Int
    }

    private var champs: [Champ] {
        var counts: [String: (HistoryItem, Int)] = [:]
        for h in items ?? [] {
            guard let w = h.winner?.lowercased() else { continue }
            counts[w] = (counts[w]?.0 ?? h, (counts[w]?.1 ?? 0) + 1)
        }
        return counts.map { k, v in
            Champ(id: k, name: v.0.winnerName ?? "", level: v.0.winnerLevel ?? 1, plus: v.0.winnerPlus ?? false, wins: v.1)
        }
        .sorted { $0.wins > $1.wins }
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("سجل الأبطال 🏆"))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(group.name)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    }
                    .padding(.top, 22)

                    if loading {
                        ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 40)
                    } else if (items ?? []).isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "trophy")
                                .font(.system(size: 40, weight: .bold))
                                .foregroundStyle(Palette.gold.opacity(0.6))
                            Text(L("ما خلص أي تحدي للحين"))
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(L("أول ما يخلص تحدي، الفايز يطلع هنا"))
                                .font(.system(size: 13, design: .rounded))
                                .foregroundStyle(Palette.text2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                    } else {
                        podium
                        Text(L("كل التحديات"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.top, 6)
                        ForEach(items ?? []) { h in
                            row(h)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .screenWidth()
            }
        }
        .task {
            items = await friends.history(for: group)
            loading = false
        }
    }

    private var podium: some View {
        let list = Array(champs.prefix(3))
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(Array([1, 0, 2].enumerated()), id: \.offset) { _, i in
                if i < list.count {
                    let c = list[i]
                    VStack(spacing: 6) {
                        if i == 0 {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(Palette.gold)
                        }
                        MemberAvatar(name: c.name, level: c.level, plus: c.plus, size: i == 0 ? 64 : 50)
                        Text(c.name)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(L("%1$@ فوز", "\(Fmt.num(c.wins))"))
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(i == 0 ? Palette.gold : Palette.text2)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: i == 0 ? [Palette.goldLight, Palette.goldDeep] : [Palette.card, Palette.cardDeep],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: i == 0 ? 54 : (i == 1 ? 38 : 28))
                            .overlay(Text(Fmt.num(i + 1))
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(i == 0 ? Color(hex: 0x3A2600) : .white))
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
        }
        .padding(16)
        .glassCard(tint: Palette.gold)
    }

    private func row(_ h: HistoryItem) -> some View {
        let m = ChallengeMetric(rawValue: h.metric) ?? .steps
        let display = m == .distance ? h.target / 1000 : h.target
        let title = h.kind == "race" ? L("سباق %1$@", "\(m.phrase(display))") : L("الأعلى %1$@", "\(m.title)")
        return HStack(spacing: 12) {
            Image(systemName: m.icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.pink)
                .frame(width: 38, height: 38)
                .background(Palette.pink.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(dates(h))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Palette.text3)
            }
            Spacer()
            if let name = h.winnerName {
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(name)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.gold)
                            .lineLimit(1)
                        MemberAvatar(name: name, level: h.winnerLevel ?? 1, plus: h.winnerPlus ?? false, size: 28)
                    }
                    if let t = h.total {
                        Text("\(m.format(t)) \(m.unit)")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    }
                }
            } else {
                Text(L("ما فاز أحد"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text3)
            }
        }
        .padding(12)
        .glassCard(radius: 16)
    }

    private func dates(_ h: HistoryItem) -> String {
        guard let s = FriendStore.dayKey(h.start), let e = FriendStore.dayKey(h.end) else { return "" }
        return s == e ? Fmt.dayMonth(s) : "\(Fmt.dayMonth(s)) ← \(Fmt.dayMonth(e))"
    }
}

// MARK: - بطاقة دعوة القروب

struct InviteCardView: View {
    let groupName: String
    let code: String
    let inviter: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom, Palette.cardDeep],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(Palette.cyan.opacity(0.28)).frame(width: 300, height: 300).blur(radius: 90).offset(x: -110, y: -200)
            Circle().fill(Palette.pink.opacity(0.25)).frame(width: 260, height: 260).blur(radius: 90).offset(x: 130, y: 220)

            VStack(spacing: 0) {
                HStack {
                    Text(L("خطوتك"))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                    Spacer()
                    Image(systemName: "figure.walk")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Palette.cyan)
                }

                Spacer(minLength: 0)

                Image(systemName: "person.3.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.violet], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Palette.cyan.opacity(0.6), radius: 16)

                Text(L("%1$@ يتحداك 🔥", "\(inviter)"))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .padding(.top, 14)
                Text(groupName)
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 2)

                Text(L("كود القروب"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .padding(.top, 22)
                HStack(spacing: 5) {
                    ForEach(Array(code.enumerated()), id: \.offset) { _, ch in
                        Text(String(ch))
                            .font(.system(size: 24, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Palette.cyan)
                            .frame(width: 34, height: 46)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.cyan.opacity(0.45), lineWidth: 1))
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.top, 8)

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 8) {
                    step(1, L("حمّل خطوتك"))
                    step(2, L("افتح «القروب» واضغط ＋"))
                    step(3, L("حط الكود وادخل"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text("Saudi Made 🇸🇦")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .padding(.top, 12)
            }
            .padding(24)
        }
        .frame(width: 360, height: 600)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(spacing: 10) {
            Text(Fmt.num(n))
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.bgTop)
                .frame(width: 22, height: 22)
                .background(Palette.cyan, in: Circle())
            Text(t)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
    }
}

struct InviteShareView: View {
    @EnvironmentObject var friends: FriendStore
    let group: CloudGroup
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 18) {
                Text(L("ادعُ أخوياك"))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 24)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 440)
                        .shadow(color: Palette.cyan.opacity(0.35), radius: 20)
                    ShareLink(item: Image(uiImage: image),
                              subject: Text(L("خطوتك")),
                              message: Text(FriendStore.inviteText(group)),
                              preview: SharePreview(L("قروب %1$@", "\(group.name)"), image: Image(uiImage: image))) {
                        Label(L("أرسل الدعوة"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
                    .padding(.horizontal, 24)
                    Button {
                        UIPasteboard.general.string = group.code
                        Haptics.tap()
                        friends.toast = L("نسخت الكود ✓")
                    } label: {
                        Label(L("انسخ الكود بس"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                } else {
                    ProgressView().tint(.white)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
        }
        .onAppear { render() }
    }

    @MainActor
    private func render() {
        let card = InviteCardView(groupName: group.name, code: group.code, inviter: friends.trimmedName)
            .environment(\.layoutDirection, AppLang.direction)
            .environment(\.locale, AppLang.locale)
        let r = ImageRenderer(content: card)
        r.scale = 3
        image = r.uiImage
    }
}
