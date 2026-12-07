import AppKit
import SwiftUI
import WidgetKit

struct CaptureHighlightsEntry: TimelineEntry {
    let date: Date
    let capture: SharedCapture?
    let link: URL?
    let inboxCount: Int
}

struct CaptureHighlightsProvider: TimelineProvider {
    func placeholder(in context: Context) -> CaptureHighlightsEntry { CaptureHighlightsEntry(date: Date(), capture: nil, link: nil, inboxCount: 0) }
    func getSnapshot(in context: Context, completion: @escaping (CaptureHighlightsEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date(), snapshot: readSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CaptureHighlightsEntry>) -> Void) {
        let snapshot = readSnapshot()
        let now = Date()
        var next = WidgetSnapshot.nextSlot(after: now)
        var entries = [entry(at: now, snapshot: snapshot)]
        for _ in 0..<7 {
            entries.append(entry(at: next, snapshot: snapshot))
            next = next.addingTimeInterval(WidgetSnapshot.slotDuration)
        }
        completion(Timeline(entries: entries, policy: .after(next)))
    }

    private func readSnapshot() -> WidgetSnapshot? {
        try? WidgetSnapshot.read(from: WidgetSnapshot.groupFile ?? WidgetSnapshot.fallback)
    }

    private func entry(at date: Date, snapshot: WidgetSnapshot?) -> CaptureHighlightsEntry {
        let capture = snapshot?.capture(at: date)
        return CaptureHighlightsEntry(date: date, capture: capture, link: capture.flatMap { snapshot?.link(for: $0) },
                              inboxCount: snapshot?.inboxCount ?? 0)
    }
}

struct CaptureHighlightsWidgetView: View {
    let entry: CaptureHighlightsEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let capture = entry.capture {
                if let data = capture.coverJPEG, let cover = NSImage(data: data) {
                    GeometryReader { bounds in
                        Image(nsImage: cover).resizable().scaledToFill()
                            .frame(width: bounds.size.width, height: bounds.size.height).clipped()
                    }
                    .accessibilityHidden(true)
                } else {
                    Spacer(minLength: 0)
                }
                Text(capture.title).font(.headline).lineLimit(2)
                HStack(spacing: 6) {
                    Text(capture.createdAt, style: .relative)
                    Text("·")
                    Text(entry.inboxCount == 0 ? "Inbox clear" : "\(entry.inboxCount) in Inbox")
                }.font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No saved captures yet").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.background, for: .widget)
        .widgetURL(entry.link)
        .privacySensitive()
    }
}

@main
struct CaptureHighlightsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: CaptureHighlightsProvider()) { CaptureHighlightsWidgetView(entry: $0) }
            .configurationDisplayName("Capture Highlights")
            .description("Rediscover a capture from your library.")
            .supportedFamilies([.systemMedium, .systemLarge])
    }
}
