import SwiftUI
import WidgetKit

struct ResurfaceEntry: TimelineEntry {
    let date: Date
    let capture: SharedCapture?
    let link: URL?
    let inboxCount: Int
}

struct ResurfaceProvider: TimelineProvider {
    func placeholder(in context: Context) -> ResurfaceEntry { ResurfaceEntry(date: Date(), capture: nil, link: nil, inboxCount: 0) }
    func getSnapshot(in context: Context, completion: @escaping (ResurfaceEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ResurfaceEntry>) -> Void) {
        let now = Date()
        completion(Timeline(entries: [entry(at: now)], policy: .after(now.addingTimeInterval(3 * 3600))))
    }
    private func entry(at date: Date) -> ResurfaceEntry {
        let file = WidgetSnapshot.groupFile ?? WidgetSnapshot.fallback
        guard let shared = try? WidgetSnapshot.read(from: file), !shared.captures.isEmpty else {
            return ResurfaceEntry(date: date, capture: nil, link: nil, inboxCount: 0)
        }
        let slot = Int(date.timeIntervalSince1970 / (3 * 3600))
        let capture = shared.captures[slot % shared.captures.count]
        return ResurfaceEntry(date: date, capture: capture, link: shared.link(for: capture), inboxCount: shared.inboxCount)
    }
}

struct ResurfaceWidgetView: View {
    let entry: ResurfaceEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Resurface", systemImage: "sparkles").font(.caption).foregroundStyle(.secondary)
            Spacer()
            if let capture = entry.capture {
                Text(capture.title).font(.headline).lineLimit(3)
                Text(capture.createdAt, style: .relative).font(.caption).foregroundStyle(.secondary)
            } else { Text("Nothing to resurface yet").font(.headline) }
            Spacer()
            Text(entry.inboxCount == 0 ? "Inbox clear" : "Inbox: \(entry.inboxCount)").font(.caption)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.background, for: .widget)
        .widgetURL(entry.link)
        .privacySensitive()
    }
}

@main
struct ResurfaceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: ResurfaceProvider()) { ResurfaceWidgetView(entry: $0) }
            .configurationDisplayName("Resurface")
            .description("Rediscover a capture from your library.")
            .supportedFamilies([.systemMedium, .systemLarge])
    }
}
