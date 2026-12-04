// خطوتك — © 0xF8D
//
// ويدجت القروب (لمشتركين بلس): ترتيبك اليوم، وكم باقي لك على اللي قدامك.

import WidgetKit
import SwiftUI

struct GroupEntry: TimelineEntry {
    let date: Date
    let snap: GroupSnapshot?
}

struct GroupProvider: TimelineProvider {
    func placeholder(in context: Context) -> GroupEntry { GroupEntry(date: Date(), snap: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (GroupEntry) -> Void) {
        completion(GroupEntry(date: Date(), snap: context.isPreview ? .placeholder : GroupSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GroupEntry>) -> Void) {
        let now = Date()
        completion(Timeline(entries: [GroupEntry(date: now, snap: GroupSnapshot.load())],
                            policy: .after(now.addingTimeInterval(15 * 60))))
    }
}

struct GroupWidget: Widget {
    let kind = "DarbakGroup"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GroupProvider()) { entry in
            GroupWidgetView(entry: entry)
        }
        .configurationDisplayName(L("ترتيبك في القروب"))
        .description(L("مركزك اليوم وكم باقي لك على اللي قدامك (خطوتك بلس)"))
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

struct GroupWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: GroupEntry

    private var isAccessory: Bool { family == .accessoryRectangular || family == .accessoryInline }

    var body: some View {
        if #available(iOS 17.0, *) {
            content
                .environment(\.layoutDirection, AppLang.direction)
                .containerBackground(for: .widget) { background }
        } else if isAccessory {
            content.environment(\.layoutDirection, AppLang.direction)
        } else {
            ZStack {
                background
                content.padding(14)
            }
            .environment(\.layoutDirection, AppLang.direction)
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(Palette.gold.opacity(0.22))
                .frame(width: 150, height: 150)
                .blur(radius: 50)
                .offset(x: 60, y: -60)
        }
    }

    private var line: String {
        guard let s = entry.snap, s.plus else { return L("للمشتركين في خطوتك بلس") }
        if s.myRank == 1 {
            if let b = s.behindName { return L("أنت الأول 👑 قدام %1$@ بـ %2$@", "\(b)", "\(Fmt.num(s.behindGap))") }
            return L("أنت الأول 👑")
        }
        if let a = s.aheadName { return L("باقي لك %1$@ على %2$@", "\(Fmt.num(s.gap))", "\(a)") }
        return L("مركزك %1$@", "\(Fmt.num(s.myRank))")
    }

    @ViewBuilder
    private var content: some View {
        let s = entry.snap
        let ok = s?.plus == true
        switch family {
        case .accessoryInline:
            Text(ok ? L("🏆 %1$@ من %2$@ · %3$@", "\(Fmt.num(s?.myRank ?? 0))", "\(Fmt.num(s?.count ?? 0))", "\(line)") : L("خطوتك بلس"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: "person.3.fill")
                    Text(ok ? (s?.groupName ?? L("القروب")) : L("القروب"))
                        .lineLimit(1)
                }
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                if ok, let s {
                    Text(L("المركز %1$@ من %2$@", "\(Fmt.num(s.myRank))", "\(Fmt.num(s.count))"))
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                }
                Text(line)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .widgetAccentable()
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "crown.fill")
                        .foregroundStyle(Palette.gold)
                    Text(ok ? (s?.groupName ?? L("القروب")) : L("خطوتك بلس"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if ok, let s {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("#\(Fmt.num(s.myRank))")
                            .font(.system(size: 38, weight: .heavy, design: .rounded))
                            .foregroundStyle(s.myRank == 1 ? Palette.gold : .white)
                        Text(L("من %1$@", "\(Fmt.num(s.count))"))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    }
                    Text(L("%1$@ خطوة", "\(Fmt.num(s.mySteps))"))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                }
                Text(line)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(ok ? Palette.text2 : Palette.gold)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
