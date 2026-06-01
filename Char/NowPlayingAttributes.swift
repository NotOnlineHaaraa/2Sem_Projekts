import ActivityKit
import Foundation

// ⚠️ This file must be added to BOTH targets:
//    ✅ Hathaway (main app)
//    ✅ CharExtension (widget)

struct NowPlayingAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title:       String
        var artist:      String
        var artworkData: Data?
    }
    var appName: String
}
