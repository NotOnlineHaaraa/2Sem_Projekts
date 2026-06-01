import WidgetKit
import SwiftUI

// ── Helper to read FFT band data from shared defaults ──
func loadBandFromDefaults(_ key: String, defaults: UserDefaults?) -> [Float] {
    guard let data = defaults?.data(forKey: key) else {
        return Array(repeating: 0, count: 30)
    }
    return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
}

// ── Data model ──
struct NowPlayingEntry: TimelineEntry {
    let date:        Date
    let title:       String
    let artist:      String
    let lowBand:     [Float]
    let midBand:     [Float]
    let highBand:    [Float]
    let artworkData: Data?
}

// ── Timeline provider ──
struct Provider: TimelineProvider {
    let sharedDefaults = UserDefaults(suiteName: "group.com.haralds.hathaway")

    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(
            date:        .now,
            title:       "Song Title",
            artist:      "Artist",
            lowBand:     Array(repeating: 0.5, count: 30),
            midBand:     Array(repeating: 0.3, count: 30),
            highBand:    Array(repeating: 0.1, count: 30),
            artworkData: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        let next = Calendar.current.date(byAdding: .second, value: 30, to: .now)!
        completion(Timeline(entries: [makeEntry()], policy: .after(next)))
    }

    private func makeEntry() -> NowPlayingEntry {
        NowPlayingEntry(
            date:        .now,
            title:       sharedDefaults?.string(forKey: "songTitle")  ?? "Not Playing",
            artist:      sharedDefaults?.string(forKey: "songArtist") ?? "",
            lowBand:     loadBandFromDefaults("fftLow",  defaults: sharedDefaults),
            midBand:     loadBandFromDefaults("fftMid",  defaults: sharedDefaults),
            highBand:    loadBandFromDefaults("fftHigh", defaults: sharedDefaults),
            artworkData: sharedDefaults?.data(forKey: "artworkData")
        )
    }
}

// ── Mini frequency line for widget ──
struct WidgetFrequencyLine: View {
    var magnitudes: [Float]
    var color: Color

    var body: some View {
        Canvas { context, size in
            guard magnitudes.count > 1 else { return }
            var path = Path()
            let step = size.width / CGFloat(magnitudes.count - 1)

            for (i, mag) in magnitudes.enumerated() {
                let x = CGFloat(i) * step
                let y = size.height - CGFloat(mag) * size.height
                if i == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }

            context.stroke(path, with: .color(color.opacity(0.4)), lineWidth: 4)
            context.stroke(path, with: .color(color), lineWidth: 1.5)
        }
        .frame(height: 20)
    }
}

// ── Widget view ──
struct CharWidgetView: View {
    var entry: NowPlayingEntry

    var artworkImage: UIImage? {
        guard let data = entry.artworkData else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        ZStack {
            // Blurred artwork background
            if let img = artworkImage {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 20)
                    .overlay(Color.black.opacity(0.55))
            } else {
                Color.black
            }

            HStack(spacing: 10) {
                // Album art thumbnail
                if let img = artworkImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.4))
                        .frame(width: 54, height: 54)
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.white.opacity(0.6))
                        )
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    Text(entry.artist)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)

                    // Frequency snapshot lines
                    VStack(spacing: 3) {
                        WidgetFrequencyLine(magnitudes: entry.lowBand,  color: Color.cyan)
                        WidgetFrequencyLine(magnitudes: entry.midBand,  color: Color.green)
                        WidgetFrequencyLine(magnitudes: entry.highBand, color: Color.purple)
                    }
                }
            }
            .padding(12)
        }
    }
}

// ── Widget configuration ──
struct Char: Widget {
    let kind: String = "Char"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            CharWidgetView(entry: entry)
        }
        .configurationDisplayName("Now Playing")
        .description("Shows the currently playing song.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
