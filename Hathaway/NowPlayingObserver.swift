import MediaPlayer
import Combine
import WidgetKit
import AVFoundation
import UIKit

class NowPlayingObserver: ObservableObject {
    @Published var songTitle:  String = "Not Playing"
    @Published var songArtist: String = ""

    private let sharedDefaults = UserDefaults(suiteName: "group.com.haralds.hathaway")
    private var timer: Timer?
    private var lastTitle = ""

    func startObserving() {
        setupAudioSession()
        setupRemoteCommandCenter()
        registerNotifications()

        // Start system music player notifications
        MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications()

        // Poll every second as universal fallback for all apps
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateFromAllSources()
        }

        // Read immediately on launch
        updateFromAllSources()
    }

    // MARK: - Setup

    private func setupAudioSession() {
        do {
            // .playback + .mixWithOthers lets us observe Now Playing
            // without interrupting whatever is currently playing
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                options: [.mixWithOthers]
            )
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Audio session error: \(error.localizedDescription)")
        }
    }

    private func setupRemoteCommandCenter() {
       
        // it tells iOS to route system Now Playing info to this app,
        // making it visible from Spotify, Apple Music, YouTube, etc.
        let cc = MPRemoteCommandCenter.shared()

        cc.playCommand.isEnabled  = true
        cc.pauseCommand.isEnabled = true
        cc.nextTrackCommand.isEnabled     = true
        cc.previousTrackCommand.isEnabled = true

        cc.playCommand.addTarget  { _ in .success }
        cc.pauseCommand.addTarget { _ in .success }
        cc.nextTrackCommand.addTarget     { _ in .success }
        cc.previousTrackCommand.addTarget { _ in .success }
    }

    private func registerNotifications() {
        // Apple Music / local files
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(nowPlayingChanged),
            name: .MPMusicPlayerControllerNowPlayingItemDidChange,
            object: nil
        )
        // Playback state changes (play/pause)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(nowPlayingChanged),
            name: .MPMusicPlayerControllerPlaybackStateDidChange,
            object: nil
        )
    }

    // MARK: - Read Now Playing

    @objc func nowPlayingChanged() {
        updateFromAllSources()
    }

    private func updateFromAllSources() {
        // Source 1: MPMusicPlayerController — best for Apple Music + local files
        let systemPlayer = MPMusicPlayerController.systemMusicPlayer
        if let item = systemPlayer.nowPlayingItem {
            let title  = item.title  ?? ""
            let artist = item.artist ?? ""
            if !title.isEmpty {
                updateWith(title: title, artist: artist, mediaItem: item)
                return
            }
        }

        // Source 2: MPNowPlayingInfoCenter — works for Spotify, YouTube,
        // podcasts, and any app that registers with the system
        let info   = MPNowPlayingInfoCenter.default().nowPlayingInfo
        let title  = info?[MPMediaItemPropertyTitle]  as? String ?? ""
        let artist = info?[MPMediaItemPropertyArtist] as? String ?? ""

        if !title.isEmpty {
            updateWith(title: title, artist: artist, mediaItem: nil, info: info)
        }
    }

    private func updateWith(title: String, artist: String,
                            mediaItem: MPMediaItem? = nil,
                            info: [String: Any]? = nil) {
        // Artwork — try media item first, then info center
        var artworkData: Data? = nil

        if let item = mediaItem {
            let img = item.artwork?.image(at: CGSize(width: 300, height: 300))
            artworkData = img?.jpegData(compressionQuality: 0.8)
        } else if let artwork = info?[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork {
            let img = artwork.image(at: CGSize(width: 300, height: 300))
            artworkData = img?.jpegData(compressionQuality: 0.8)
        }

        if let data = artworkData {
            sharedDefaults?.set(data, forKey: "artworkData")
        } else {
            sharedDefaults?.removeObject(forKey: "artworkData")
        }

        // Update Live Activity only when song actually changes
        if title != lastTitle {
            lastTitle = title
            LiveActivityManager.shared.update(
                title: title,
                artist: artist,
                artworkData: artworkData
            )
        }

        DispatchQueue.main.async {
            self.songTitle  = title
            self.songArtist = artist
        }

        sharedDefaults?.set(title,  forKey: "songTitle")
        sharedDefaults?.set(artist, forKey: "songArtist")
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Cleanup

    func stopObserving() {
        timer?.invalidate()
        timer = nil
        MPMusicPlayerController.systemMusicPlayer.endGeneratingPlaybackNotifications()
        NotificationCenter.default.removeObserver(self)
    }

    deinit { stopObserving() }
}
