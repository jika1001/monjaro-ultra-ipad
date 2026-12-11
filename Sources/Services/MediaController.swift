import Foundation
import MediaPlayer
import SwiftUI

@MainActor
final class MediaController: ObservableObject {
    @Published var title: String = "لا يوجد تشغيل حالياً"
    @Published var artist: String = "Apple Music / Bluetooth"
    @Published var isPlaying: Bool = false
    @Published var artwork: UIImage? = nil

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        isPlaying = player.playbackState == .playing
        if let item = player.nowPlayingItem {
            title = item.title ?? "موسيقى"
            artist = item.artist ?? "Monjaro Audio"
            artwork = item.artwork?.image(at: CGSize(width: 140, height: 140))
        }
    }

    func togglePlayPause() {
        if isPlaying { player.pause() } else { player.play() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.refresh() }
    }

    func nextTrack() {
        player.skipToNextItem()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.refresh() }
    }

    func previousTrack() {
        player.skipToPreviousItem()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.refresh() }
    }
}
