// خطوتك — © 0xF8D

import SwiftUI
import UIKit

struct ShareCardView: View {
    let steps: Int
    let goal: Int
    let level: Int
    let distanceKm: Double
    let date: Date

    private var progress: Double { min(Double(steps) / Double(max(goal, 1)), 1) }
    private var rank: Rank { Rank.of(level: level) }
    private var name: String { FriendStore.shared.trimmedName }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom, Palette.cardDeep],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(rank.primary.opacity(0.28)).frame(width: 320, height: 320).blur(radius: 100).offset(y: -60)
            Circle().fill(Palette.violet.opacity(0.25)).frame(width: 240, height: 240).blur(radius: 90).offset(x: 130, y: 230)

            VStack(spacing: 0) {
                HStack {
                    Text(L("خطوتك"))
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [Palette.cyan, Palette.blue], startPoint: .top, endPoint: .bottom))
                    Spacer()
                    Text(Fmt.dayMonth(date))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }

                Spacer(minLength: 0)

                // الحلقة
                ZStack {
                    Circle().stroke(Color.white.opacity(0.08), lineWidth: 18)
                    Circle()
                        .trim(from: 0, to: max(progress, 0.01))
                        .stroke(AngularGradient(colors: progress >= 1 ? Palette.ring + [Palette.ring[0]] : Palette.ring,
                                                center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(progress, 0.05))),
                                style: StrokeStyle(lineWidth: 18, lineCap: progress >= 1 ? .butt : .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: Palette.cyan.opacity(0.5), radius: 10)
                    VStack(spacing: 2) {
                        Text(Fmt.num(steps))
                            .font(.system(size: 46, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text(L("خطوة اليوم"))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    }
                    .padding(.horizontal, 26)
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(width: 210, height: 210)

                if steps >= goal {
                    Label(L("حققت هدفي"), systemImage: "checkmark.seal.fill")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.green)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Palette.green.opacity(0.12), in: Capsule())
                        .padding(.top, 14)
                }

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    RankGem(style: rank.gem, size: 46, effects: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name.isEmpty ? L("بطل خطوتك") : name)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(L("%1$@ · مستوى %2$@", "\(rank.title)", "\(Fmt.num(level))"))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(rank.primary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                HStack(spacing: 10) {
                    tile("location.fill", Fmt.dec(distanceKm), L("كم"))
                    tile("target", Fmt.thousands(goal), L("الهدف"))
                    tile("percent", Fmt.num(Int((Double(steps) / Double(max(goal, 1)) * 100).rounded())), L("من الهدف"))
                }
                .padding(.top, 10)

                Text("Saudi Made 🇸🇦")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .padding(.top, 12)
            }
            .padding(22)
        }
        .frame(width: 360, height: 600)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }

    private func tile(_ icon: String, _ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.cyan)
            Text(value)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct ShareSheetView: View {
    let card: ShareCardView
    @State var image: UIImage?

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 20) {
                Text(L("بطاقة المشاركة"))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 24)

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 480)
                        .shadow(color: Palette.violet.opacity(0.4), radius: 20)

                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview(L("خطوتك"), image: Image(uiImage: image))) {
                        Label(L("شارك"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
                    .padding(.horizontal, 24)
                } else {
                    ProgressView().tint(.white)
                    Spacer()
                }
                Spacer(minLength: 0)
            }
        }
        .onAppear { render() }
    }

    @MainActor
    private func render() {
        let renderer = ImageRenderer(content:
            card
                .environment(\.layoutDirection, AppLang.direction)
                .environment(\.locale, AppLang.locale)
        )
        renderer.scale = 3
        image = renderer.uiImage
    }
}
