import WidgetKit
import SwiftUI

struct PodEntry: TimelineEntry {
    let date: Date
    let title: String
    let artist: String
    let isPlaying: Bool
}

struct PodProvider: TimelineProvider {
    private let sharedDefaults = UserDefaults(suiteName: "group.co.pocketpod.shared")

    func placeholder(in context: Context) -> PodEntry {
        PodEntry(date: .now, title: "PocketPod", artist: "Ready to Spin", isPlaying: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (PodEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PodEntry>) -> Void) {
        completion(Timeline(entries: [loadEntry()], policy: .after(.now.addingTimeInterval(900))))
    }

    private func loadEntry() -> PodEntry {
        let title = sharedDefaults?.string(forKey: "widget_track_title") ?? "PocketPod"
        let artist = sharedDefaults?.string(forKey: "widget_track_artist") ?? "Tap to Open"
        let playing = sharedDefaults?.bool(forKey: "widget_is_playing") ?? false
        return PodEntry(date: .now, title: title, artist: artist, isPlaying: playing)
    }
}

struct PocketPodWidgetEntryView: View {
    var entry: PodProvider.Entry

    var body: some View {
        VStack(spacing: 10) {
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
            .padding(8)
            .background(Color(white: 0.1))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            ZStack {
                Circle()
                    .fill(Color(white: 0.16))
                    .frame(width: 54, height: 54)
                Circle()
                    .fill(Color.black)
                    .frame(width: 20, height: 20)
            }
        }
        .containerBackground(Color.black, for: .widget)
    }
}

@main
struct PocketPodWidget: Widget {
    let kind: String = "PocketPodWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PodProvider()) { entry in
            PocketPodWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("PocketPod Classic")
        .description("Pure-black OLED iPod Classic widget for your Home Screen.")
        .supportedFamilies([.systemSmall])
    }
}
