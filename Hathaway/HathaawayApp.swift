import SwiftUI

@main
struct HathaawayApp: App {
    @StateObject private var nowPlaying = NowPlayingObserver()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(nowPlaying)
                .onAppear {
                    nowPlaying.startObserving()
                }
        }
    }
}
