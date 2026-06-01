import SwiftUI
import UIKit

// frequency bar visualizer
struct FrequencyBarView: View {
    var lowBand:  [Float]
    var midBand:  [Float]
    var highBand: [Float]

    //bars per section
    private let barsPerSection = 20

    var body: some View {
        VStack(spacing: 6) {

            // ── The bars ──
            HStack(alignment: .bottom, spacing: 2) {

                // LOW section
                ForEach(0..<barsPerSection, id: \.self) { i in
                    let mag = i < lowBand.count ? lowBand[i] : 0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.cyan.opacity(0.85))
                        .frame(height: max(3, CGFloat(mag) * 80))
                        .animation(.easeOut(duration: 0.08), value: mag)
                }

                // Divider
                Rectangle()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 1, height: 80)

                // MID section
                ForEach(0..<barsPerSection, id: \.self) { i in
                    let mag = i < midBand.count ? midBand[i] : 0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.green.opacity(0.85))
                        .frame(height: max(3, CGFloat(mag) * 80))
                        .animation(.easeOut(duration: 0.08), value: mag)
                }

                // Divider
                Rectangle()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 1, height: 80)

                // HIGH section
                ForEach(0..<barsPerSection, id: \.self) { i in
                    let mag = i < highBand.count ? highBand[i] : 0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.purple.opacity(0.85))
                        .frame(height: max(3, CGFloat(mag) * 80))
                        .animation(.easeOut(duration: 0.08), value: mag)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .padding(.horizontal, 4)

            //  Labels beneath each section
            HStack(spacing: 0) {
                Text("LOW\n60–250 Hz")
                    .frame(maxWidth: .infinity)
                    .foregroundColor(Color.cyan.opacity(0.8))

                Text("MID\n250–4k Hz")
                    .frame(maxWidth: .infinity)
                    .foregroundColor(Color.green.opacity(0.8))

                Text("HIGH\n4k–20k Hz")
                    .frame(maxWidth: .infinity)
                    .foregroundColor(Color.purple.opacity(0.8))
            }
            .font(.system(size: 9, weight: .medium))
            .multilineTextAlignment(.center)
        }
        .padding(12)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// ── Main view ──
struct ContentView: View {
    @EnvironmentObject var nowPlaying: NowPlayingObserver
    @StateObject private var fft = AudioFFTAnalyzer()

    var artworkImage: UIImage? {
        guard let data = UserDefaults(suiteName: "group.com.haralds.hathaway")?
            .data(forKey: "artworkData") else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        ZStack {

            // ── Dynamic blurred background ──
            if let img = artworkImage {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
                    .blur(radius: 40)
                    .overlay(Color.black.opacity(0.55))
            } else {
                Color.black.ignoresSafeArea()
            }

            // ── Content ──
            VStack(spacing: 24) {

                Spacer()

                // Album artwork
                if let img = artworkImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 220, height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .shadow(color: .black.opacity(0.5), radius: 20, x: 0, y: 10)
                } else {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 220, height: 220)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 60))
                                .foregroundColor(.white.opacity(0.4))
                        )
                }

                // Song title and artist
                VStack(spacing: 6) {
                    Text(nowPlaying.songTitle)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .padding(.horizontal, 32)

                    Text(nowPlaying.songArtist)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .padding(.horizontal, 32)
                }

                // ── Single unified bar visualizer ──
                FrequencyBarView(
                    lowBand:  fft.lowBand,
                    midBand:  fft.midBand,
                    highBand: fft.highBand
                )
                .padding(.horizontal, 20)

                Spacer()
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                fft.startAnalyzing()
            }
        }
        .onDisappear {
            fft.stopAnalyzing()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(NowPlayingObserver())
}
