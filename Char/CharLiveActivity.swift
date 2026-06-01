import ActivityKit
import WidgetKit
import SwiftUI

// ⚠️ NowPlayingAttributes is defined in NowPlayingAttributes.swift
//    which is shared between both targets — do NOT redefine it here

struct CharLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowPlayingAttributes.self) { context in

            // ── Lock screen banner ──
            HStack(spacing: 12) {
                // Artwork
                if let data = context.state.artworkData,
                   let img  = UIImage(data: data) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 50, height: 50)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.4))
                        .frame(width: 50, height: 50)
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.white)
                        )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Now Playing")
                        .font(.caption2)
                        .foregroundColor(.gray)
                    Text(context.state.title)
                        .font(.headline)
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(context.state.artist)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "music.note.list")
                    .foregroundColor(.green)
            }
            .padding()
            .background(Color.black)
            .activityBackgroundTint(.black)

        } dynamicIsland: { context in
            DynamicIsland {
                // ── Expanded (long press) ──
                DynamicIslandExpandedRegion(.leading) {
                    if let data = context.state.artworkData,
                       let img  = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    } else {
                        Image(systemName: "music.note")
                            .foregroundColor(.green)
                            .font(.title2)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.state.title)
                            .font(.headline)
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(context.state.artist)
                            .font(.caption)
                            .foregroundColor(.gray)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Image(systemName: "music.note")
                        .foregroundColor(.green)
                }

            } compactLeading: {
                // Small pill — left side
                Image(systemName: "music.note")
                    .foregroundColor(.green)
                    .font(.caption)

            } compactTrailing: {
                // Small pill — right side
                Text(context.state.title)
                    .font(.caption2)
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .frame(maxWidth: 80)

            } minimal: {
                Image(systemName: "music.note")
                    .foregroundColor(.green)
                    .font(.caption2)
            }
        }
    }
}
