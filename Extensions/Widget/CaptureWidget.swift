import WidgetKit
import SwiftUI

struct CaptureEntry: TimelineEntry { let date: Date }
struct CaptureTimeline: TimelineProvider {
    func placeholder(in context: Context) -> CaptureEntry { CaptureEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (CaptureEntry) -> Void) { completion(CaptureEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CaptureEntry>) -> Void) {
        completion(Timeline(entries: [CaptureEntry(date: .now)], policy: .never))
    }
}
struct CaptureWidgetView: View {
    let entry: CaptureEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: "checklist").font(.largeTitle.weight(.light)).foregroundStyle(Color(red: 0.98, green: 0.57, blue: 0.35))
            Spacer()
            Text("Capture an idea").font(.headline)
            Text("Executive Queer").font(.caption).foregroundStyle(Color(red: 0.89, green: 0.50, blue: 0.65))
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color(red: 0.14, green: 0.11, blue: 0.16) }
            .foregroundStyle(.white)
            .widgetURL(URL(string: "executivequeer://capture"))
    }
}
@main struct CaptureWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ExecutiveQueerCapture", provider: CaptureTimeline()) { CaptureWidgetView(entry: $0) }
            .configurationDisplayName("Quick capture").description("Open your Executive Queer inbox to capture a thought.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
