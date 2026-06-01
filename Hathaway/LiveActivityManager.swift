import ActivityKit
import Foundation

class LiveActivityManager {
    static let shared = LiveActivityManager()

    #if !targetEnvironment(simulator)
    private var currentActivity: Activity<NowPlayingAttributes>?
    #endif

    func start(title: String, artist: String, artworkData: Data?) {
        #if targetEnvironment(simulator)
        print("Live Activities not supported on simulator — skipping")
        return
        #else
        stop()

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            print("Live Activities not enabled on this device")
            return
        }

        let attributes = NowPlayingAttributes(appName: "Hathaway")
        let state = NowPlayingAttributes.ContentState(
            title: title,
            artist: artist,
            artworkData: artworkData
        )
        let content = ActivityContent(state: state, staleDate: nil)

        do {
            currentActivity = try Activity<NowPlayingAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            print("Failed to start Live Activity: \(error.localizedDescription)")
        }
        #endif
    }

    func update(title: String, artist: String, artworkData: Data?) {
        #if targetEnvironment(simulator)
        return
        #else
        guard let activity = currentActivity else {
            start(title: title, artist: artist, artworkData: artworkData)
            return
        }

        let newState = NowPlayingAttributes.ContentState(
            title: title,
            artist: artist,
            artworkData: artworkData
        )
        let content = ActivityContent(state: newState, staleDate: nil)

        Task {
            await activity.update(content)
        }
        #endif
    }

    func stop() {
        #if targetEnvironment(simulator)
        return
        #else
        guard let activity = currentActivity else { return }
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
            currentActivity = nil
        }
        #endif
    }
}
