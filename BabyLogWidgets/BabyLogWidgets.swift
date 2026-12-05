import SwiftUI
import WidgetKit

private struct ShortcutEntry: TimelineEntry {
    let date: Date
}

private struct ShortcutProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShortcutEntry { ShortcutEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (ShortcutEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShortcutEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

@main
struct BabyLogWidgets: WidgetBundle {
    var body: some Widget {
        QuickFeedWidget()
        CareShortcutsWidget()
        LockShortcutWidget()
    }
}

private struct QuickFeedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BabyLog.QuickFeed", provider: ShortcutProvider()) { _ in
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "moon.stars.fill").font(.title2).accessibilityHidden(true)
                Spacer(minLength: 4)
                Text(L.t("app.name")).font(.caption)
                Text(L.t("widget.quick")).font(.headline)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(Color(red: 0.08, green: 0.21, blue: 0.16))
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.71, green: 0.89, blue: 0.8), .white],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .widgetURL(WidgetRoute.quickFeed.url)
        }
        .configurationDisplayName(L.t("widget.quick"))
        .description(L.t("widget.quickDescription"))
        .supportedFamilies([.systemSmall])
    }
}

private struct CareShortcutsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BabyLog.CareShortcuts", provider: ShortcutProvider()) { _ in
            VStack(alignment: .leading, spacing: 12) {
                Text(L.t("widget.expanded")).font(.subheadline.bold())
                HStack(spacing: 6) {
                    shortcut(L.t("home.feed"), symbol: "drop.fill", route: .expandedFeed)
                    shortcut(L.t("home.diaper"), symbol: "heart.fill", route: .expandedDiaper)
                    shortcut(L.t("kind.mom"), symbol: "pills.fill", route: .expandedMom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(Color(red: 0.08, green: 0.21, blue: 0.16))
            .containerBackground(for: .widget) { Color(red: 0.78, green: 0.91, blue: 0.85) }
            .widgetURL(WidgetRoute.expandedFeed.url)
        }
        .configurationDisplayName(L.t("widget.expanded"))
        .description(L.t("widget.premiumDescription"))
        .supportedFamilies([.systemMedium, .systemLarge])
    }

    private func shortcut(_ title: String, symbol: String, route: WidgetRoute) -> some View {
        Link(destination: route.url) {
            VStack(spacing: 5) {
                Image(systemName: symbol).accessibilityHidden(true)
                Text(title).font(.caption2.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 49)
            .multilineTextAlignment(.center)
            .background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct LockShortcutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BabyLog.LockShortcut", provider: ShortcutProvider()) { _ in
            LockShortcutView()
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(WidgetRoute.lockDiaper.url)
        }
        .configurationDisplayName(L.t("widget.lock"))
        .description(L.t("widget.premiumDescription"))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct LockShortcutView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "heart.fill")
            }
            .accessibilityLabel(L.t("home.diaper"))
        } else {
            Label(L.t("home.diaper"), systemImage: "heart.fill")
                .font(.headline)
        }
    }
}
