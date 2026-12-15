import WidgetKit
import SwiftUI

// MARK: - Timeline

struct PodEntry: TimelineEntry {
    let date: Date
    let title: String
    let artist: String
    let isPlaying: Bool
}

struct PodProvider: TimelineProvider {
    private let defaults = UserDefaults(suiteName: "group.co.pocketpod.shared")

    func placeholder(in context: Context) -> PodEntry {
        PodEntry(date: .now, title: "PocketPod", artist: "Ready to Spin", isPlaying: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (PodEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PodEntry>) -> Void) {
        let next = Date.now.addingTimeInterval(15 * 60)
        completion(Timeline(entries: [loadEntry()], policy: .after(next)))
    }

    private func loadEntry() -> PodEntry {
        PodEntry(
            date: .now,
            title: defaults?.string(forKey: "widget_track_title") ?? "PocketPod",
            artist: defaults?.string(forKey: "widget_track_artist") ?? "Tap to Open",
            isPlaying: defaults?.bool(forKey: "widget_is_playing") ?? false
        )
    }
}

// MARK: - View

struct PocketPodWidgetEntryView: View {
    let entry: PodEntry

    var body: some View {
        VStack(spacing: 10) {
            screen
            wheel
        }
        .containerBackground(Color.black, for: .widget)
    }

    private var screen: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("PocketPod")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.gray)
                Spacer()
                Image(systemName: entry.isPlaying ? "play.fill" : "pause.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.green)
            }
            Text(entry.title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(entry.artist)
                .font(.system(size: 11))
                .foregroundStyle(.gray)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var wheel: some View {
        ZStack {
            Circle()
                .fill(Color(white: 0.16))
                .frame(width: 54, height: 54)
            Circle()
                .fill(Color.black)
                .frame(width: 20, height: 20)
        }
    }
}

// MARK: - Widget

@main
struct PocketPodWidget: Widget {
    let kind = "PocketPodWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PodProvider()) { entry in
            PocketPodWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("PocketPod Classic")
        .description("Pure-black OLED iPod Classic widget for your Home Screen.")
        .supportedFamilies([.systemSmall])
    }
}
