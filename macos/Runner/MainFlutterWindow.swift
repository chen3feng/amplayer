import Cocoa
import FlutterMacOS
import MediaPlayer

/// Bridges Flutter's `amplayer/media_keys` channel to macOS MediaPlayer:
/// publishes now-playing metadata to Control Center / media keys and forwards
/// remote commands back to Dart.
final class MediaKeysBridge: NSObject {
  private let channel: FlutterMethodChannel
  private var commandTokens: [(command: MPRemoteCommand, token: Any)] = []
  private var artwork: MPMediaItemArtwork?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "amplayer/media_keys",
      binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    setupRemoteCommands()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(clearNowPlaying),
      name: NSApplication.willTerminateNotification,
      object: nil)
  }

  deinit {
    for entry in commandTokens {
      entry.command.removeTarget(entry.token)
    }
    NotificationCenter.default.removeObserver(self)
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "updateNowPlaying" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let arguments = call.arguments as? [String: Any] ?? [:]
    DispatchQueue.main.async {
      self.apply(arguments)
      result(nil)
    }
  }

  private func setupRemoteCommands() {
    let center = MPRemoteCommandCenter.shared()
    add(center.playCommand, name: "play")
    add(center.pauseCommand, name: "pause")
    add(center.togglePlayPauseCommand, name: "togglePlayPause")
    add(center.nextTrackCommand, name: "next")
    add(center.previousTrackCommand, name: "previous")
    add(center.stopCommand, name: "stop")

    center.changePlaybackPositionCommand.isEnabled = true
    let seekToken = center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let self = self, let seek = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      let positionMs = Int((seek.positionTime * 1000.0).rounded())
      DispatchQueue.main.async {
        self.channel.invokeMethod(
          "onCommand",
          arguments: ["command": "seek", "positionMs": positionMs])
      }
      return .success
    }
    commandTokens.append((center.changePlaybackPositionCommand, seekToken))
  }

  private func add(_ command: MPRemoteCommand, name: String) {
    command.isEnabled = true
    let token = command.addTarget { [weak self] _ in
      guard let self = self else { return .commandFailed }
      DispatchQueue.main.async {
        self.channel.invokeMethod("onCommand", arguments: ["command": name])
      }
      return .success
    }
    commandTokens.append((command, token))
  }

  private func apply(_ arguments: [String: Any]) {
    let center = MPNowPlayingInfoCenter.default()
    let hasTrack = arguments["hasTrack"] as? Bool ?? false
    guard hasTrack else {
      center.nowPlayingInfo = nil
      center.playbackState = .stopped
      MPRemoteCommandCenter.shared().changePlaybackPositionCommand.isEnabled = false
      return
    }

    let playing = arguments["playing"] as? Bool ?? false
    let status = arguments["status"] as? String ?? (playing ? "playing" : "paused")
    let durationMs = (arguments["durationMs"] as? NSNumber)?.doubleValue ?? 0
    let positionMs = (arguments["positionMs"] as? NSNumber)?.doubleValue ?? 0
    let canSeek = arguments["canSeek"] as? Bool ?? false

    var info: [String: Any] = [:]
    if let title = arguments["title"] as? String, !title.isEmpty {
      info[MPMediaItemPropertyTitle] = title
    }
    if let artist = arguments["artist"] as? String, !artist.isEmpty {
      info[MPMediaItemPropertyArtist] = artist
    }
    if let album = arguments["album"] as? String, !album.isEmpty {
      info[MPMediaItemPropertyAlbumTitle] = album
    }
    if durationMs > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = durationMs / 1000.0
    }
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = max(0, positionMs / 1000.0)
    info[MPNowPlayingInfoPropertyPlaybackRate] = playing ? 1.0 : 0.0
    info[MPNowPlayingInfoPropertyDefaultPlaybackRate] = 1.0
    info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
    info[MPNowPlayingInfoPropertyIsLiveStream] = false
    if let artwork = appArtwork() {
      info[MPMediaItemPropertyArtwork] = artwork
    }
    center.nowPlayingInfo = info
    switch status {
    case "playing":
      center.playbackState = .playing
    case "paused":
      center.playbackState = .paused
    default:
      center.playbackState = .stopped
    }
    MPRemoteCommandCenter.shared().changePlaybackPositionCommand.isEnabled = canSeek
  }

  private func appArtwork() -> MPMediaItemArtwork? {
    if let cached = artwork { return cached }
    guard let image = NSApp.applicationIconImage
      ?? NSImage(named: NSImage.applicationIconName) else {
      return nil
    }
    let result = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    artwork = result
    return result
  }

  @objc private func clearNowPlaying() {
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    MPNowPlayingInfoCenter.default().playbackState = .stopped
  }
}

class MainFlutterWindow: NSWindow {
  private var mediaKeysBridge: MediaKeysBridge?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Compact Winamp-style stage: three stacked panels scale to fit.
    self.setContentSize(NSSize(width: 440, height: 654))
    self.minSize = NSSize(width: 320, height: 200)
    // The Flutter stage locks the content aspect ratio; fullscreen would
    // letterbox it, so keep the window out of fullscreen spaces.
    self.collectionBehavior.remove(.fullScreenPrimary)
    self.title = "amplayer"
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    let windowChannel = FlutterMethodChannel(
      name: "amplayer/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    windowChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setContentAspectRatio" else {
        result(FlutterMethodNotImplemented)
        return
      }
      if let ratio = call.arguments as? Double, ratio > 0 {
        self?.contentAspectRatio = NSSize(width: ratio, height: 1)
      } else {
        self?.contentAspectRatio = NSSize.zero
      }
      result(nil)
    }

    // Control Center / Now Playing widget / hardware media keys.
    mediaKeysBridge = MediaKeysBridge(
      messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
