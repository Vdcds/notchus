import AppKit
import ApplicationServices
import AudioToolbox
import CoreAudio
import CoreGraphics
import Foundation

struct NowPlayingTrack: Equatable {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var sourceApp: String = ""
    var duration: Double = 0
    var elapsedTime: Double = 0
    var timestamp: Date = Date()
    var playbackRate: Double = 0
    var isPlaying: Bool = false
    var artwork: NSImage? = nil
    var artworkIdentifier: String = ""

    var hasContent: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func == (lhs: NowPlayingTrack, rhs: NowPlayingTrack) -> Bool {
        lhs.title == rhs.title &&
        lhs.artist == rhs.artist &&
        lhs.album == rhs.album &&
        lhs.sourceApp == rhs.sourceApp &&
        lhs.duration == rhs.duration &&
        lhs.isPlaying == rhs.isPlaying &&
        lhs.artworkIdentifier == rhs.artworkIdentifier
    }
}

@MainActor
@Observable
final class MediaService {
    var track = NowPlayingTrack()
    var liveElapsedTime: Double = 0
    var volume: Float = 0.5
    var isMuted: Bool = false
    var isScrubbing: Bool = false
    var isAudioActiveOnSystem: Bool = false
    var browserAutomationAuthorized: Bool = false
    var needsMediaAutomationPrompt: Bool = false

    @ObservationIgnored private var mrHandle: UnsafeMutableRawPointer?
    @ObservationIgnored private var getNowPlayingInfoFn: (@convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void)?
    @ObservationIgnored private var sendCommandFn: (@convention(c) (UInt32, AnyObject?) -> Bool)?
    @ObservationIgnored private var setElapsedTimeFn: (@convention(c) (Double) -> Void)?

    @ObservationIgnored private var refreshTimer: Timer?
    @ObservationIgnored private var progressTimer: Timer?
    @ObservationIgnored private var distObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var artworkCache: [String: NSImage] = [:]
    @ObservationIgnored private var pendingArtworkURLs: Set<String> = []
    @ObservationIgnored private let scriptQueue = DispatchQueue(label: "dev.betterdev.notchus.media.script", qos: .utility)

    @ObservationIgnored private var spotifyTrack: NowPlayingTrack?
    @ObservationIgnored private var appleMusicTrack: NowPlayingTrack?
    @ObservationIgnored private var lastToggleTimestamp: Date = .distantPast
    @ObservationIgnored private var isFetchingScript: Bool = false

    private let supportedBrowsers: [(bundleID: String, appName: String, shortName: String, isSafari: Bool)] = [
        ("com.google.Chrome", "Google Chrome", "Chrome", false),
        ("com.brave.Browser", "Brave Browser", "Brave", false),
        ("com.apple.Safari", "Safari", "Safari", true),
        ("company.thebrowser.Browser", "Arc", "Arc", false)
    ]

    init() {
        loadMediaRemote()
        setupDistributedNotifications()
        checkAutomationStatus()
        refreshNowPlaying()
        refreshVolume()

        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNowPlaying()
                self?.refreshVolume()
            }
        }

        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickElapsedTime()
            }
        }
    }

    private func loadMediaRemote() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY) else {
            return
        }
        mrHandle = handle

        if let sym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
            getNowPlayingInfoFn = unsafeBitCast(sym, to: (@convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void).self)
        }
        if let sym = dlsym(handle, "MRMediaRemoteSendCommand") {
            sendCommandFn = unsafeBitCast(sym, to: (@convention(c) (UInt32, AnyObject?) -> Bool).self)
        }
        if let sym = dlsym(handle, "MRMediaRemoteSetElapsedTime") {
            setElapsedTimeFn = unsafeBitCast(sym, to: (@convention(c) (Double) -> Void).self)
        }
    }

    // MARK: - Distributed Notifications (Zero-Permission Spotify & Apple Music)

    private func setupDistributedNotifications() {
        let dnc = DistributedNotificationCenter.default()

        let spotifyObs = dnc.addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] note in
            let info = note.userInfo
            Task { @MainActor [weak self] in
                self?.handleSpotifyNotification(info)
            }
        }
        distObservers.append(spotifyObs)

        let musicObs = dnc.addObserver(
            forName: Notification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] note in
            let info = note.userInfo
            Task { @MainActor [weak self] in
                self?.handleAppleMusicNotification(info)
            }
        }
        distObservers.append(musicObs)
    }

    private func handleSpotifyNotification(_ info: [AnyHashable: Any]?) {
        guard let info else { return }
        let state = (info["Player State"] as? String) ?? ""
        if state == "Stopped" {
            spotifyTrack = nil
            refreshNowPlaying()
            return
        }
        let name = (info["Name"] as? String) ?? ""
        guard !name.isEmpty else { return }
        let artist = (info["Artist"] as? String) ?? ""
        let album = (info["Album"] as? String) ?? ""
        let durationMs = (info["Duration"] as? Double) ?? Double((info["Duration"] as? Int) ?? 0)
        let duration = durationMs > 1000 ? durationMs / 1000.0 : durationMs
        let position = (info["Playback Position"] as? Double) ?? 0
        let trackID = (info["Track ID"] as? String) ?? "\(name)-\(artist)"
        let playing = (state == "Playing")

        let t = NowPlayingTrack(
            title: name,
            artist: artist,
            album: album,
            sourceApp: "Spotify",
            duration: duration,
            elapsedTime: position,
            timestamp: Date(),
            playbackRate: playing ? 1.0 : 0.0,
            isPlaying: playing,
            artwork: artworkCache[trackID],
            artworkIdentifier: trackID
        )
        spotifyTrack = t
        if playing || !track.isPlaying {
            applyTrack(t)
        }
        if t.artwork == nil && isAutomationAuthorized(bundleID: "com.spotify.client") {
            fetchSpotifyViaAppleScript(updateFullTrack: false)
        }
    }

    private func handleAppleMusicNotification(_ info: [AnyHashable: Any]?) {
        guard let info else { return }
        let state = (info["Player State"] as? String) ?? ""
        if state == "Stopped" {
            appleMusicTrack = nil
            refreshNowPlaying()
            return
        }
        let name = (info["Name"] as? String) ?? ""
        guard !name.isEmpty else { return }
        let artist = (info["Artist"] as? String) ?? ""
        let album = (info["Album"] as? String) ?? ""
        let totalTimeMs = (info["Total Time"] as? Double) ?? Double((info["Total Time"] as? Int) ?? 0)
        let duration = totalTimeMs > 1000 ? totalTimeMs / 1000.0 : totalTimeMs
        let playing = (state == "Playing")

        let t = NowPlayingTrack(
            title: name,
            artist: artist,
            album: album,
            sourceApp: "Music",
            duration: duration,
            elapsedTime: 0,
            timestamp: Date(),
            playbackRate: playing ? 1.0 : 0.0,
            isPlaying: playing,
            artwork: nil,
            artworkIdentifier: "music-\(name)-\(artist)"
        )
        appleMusicTrack = t
        if playing || !track.isPlaying {
            applyTrack(t)
        }
    }

    // MARK: - Refresh Pipeline

    func refreshNowPlaying() {
        let audioRunning = isSystemAudioRunning()
        isAudioActiveOnSystem = audioRunning
        checkAutomationStatus()

        // 1. Try MediaRemote first if macOS permits it
        if let getInfo = getNowPlayingInfoFn {
            getInfo(DispatchQueue.global(qos: .userInitiated)) { [weak self] info in
                let title = ((info["kMRMediaRemoteNowPlayingInfoTitle"] as? String) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if !title.isEmpty {
                        let artist = ((info["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let album = ((info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let duration = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? Double) ?? 0
                        let elapsed = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double) ?? 0
                        let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double) ?? 0
                        let ts = (info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date) ?? Date()
                        let artId = (info["kMRMediaRemoteNowPlayingInfoArtworkIdentifier"] as? String) ?? "\(title)-\(artist)"
                        var art = self.artworkCache[artId]
                        if art == nil, let data = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data {
                            art = NSImage(data: data)
                            if let art { self.artworkCache[artId] = art }
                        }
                        self.applyTrack(
                            NowPlayingTrack(
                                title: title,
                                artist: artist,
                                album: album,
                                sourceApp: "Now Playing",
                                duration: duration,
                                elapsedTime: elapsed,
                                timestamp: ts,
                                playbackRate: rate,
                                isPlaying: rate > 0.01,
                                artwork: art,
                                artworkIdentifier: artId
                            )
                        )
                    } else {
                        self.refreshFromSanctionedSources(audioRunning: audioRunning)
                    }
                }
            }
        } else {
            refreshFromSanctionedSources(audioRunning: audioRunning)
        }
    }

    private func refreshFromSanctionedSources(audioRunning: Bool) {
        // 1. Live pushed Spotify / Apple Music playback
        if let sp = spotifyTrack, sp.isPlaying {
            applyTrack(sp)
            return
        }
        if let am = appleMusicTrack, am.isPlaying {
            applyTrack(am)
            return
        }

        // 2. Authorized AppleScript for Spotify (catches already-playing Spotify on app launch!)
        if isAutomationAuthorized(bundleID: "com.spotify.client"), !isFetchingScript {
            fetchSpotifyViaAppleScript(updateFullTrack: true)
        }

        // 3. Authorized AppleScript for running browsers (full YouTube title + HD thumbnail across all tabs/spaces!)
        for b in supportedBrowsers {
            if isAutomationAuthorized(bundleID: b.bundleID) {
                fetchBrowserYouTubeViaAppleScript(appName: b.appName, shortName: b.shortName, isSafari: b.isSafari, audioRunning: audioRunning)
                return
            }
        }

        // 4. Accessibility window-title fallback (no Screen Recording permission needed!)
        if AXIsProcessTrusted(), let axTrack = detectBrowserMediaViaAccessibility(audioRunning: audioRunning) {
            applyTrack(axTrack)
            return
        }

        // 5. CGWindowList title fallback (works when Screen Recording is granted)
        if let winTrack = detectBrowserMediaFromWindows(audioRunning: audioRunning) {
            applyTrack(winTrack)
            return
        }

        // 6. Paused Spotify / Apple Music fallback
        if let sp = spotifyTrack {
            applyTrack(sp)
            return
        }
        if let am = appleMusicTrack {
            applyTrack(am)
            return
        }

        // 7. No title available yet — keep play state honest to CoreAudio
        if Date().timeIntervalSince(lastToggleTimestamp) > 1.5 {
            track.isPlaying = audioRunning && track.hasContent
            track.playbackRate = track.isPlaying ? 1 : 0
        }
    }

    // MARK: - Accessibility Fallback (Reads Browser Window Titles without Screen Recording)

    private func detectBrowserMediaViaAccessibility(audioRunning: Bool) -> NowPlayingTrack? {
        let browserBundleIDs: [(String, String)] = [
            ("com.google.Chrome", "Chrome"),
            ("com.brave.Browser", "Brave"),
            ("com.apple.Safari", "Safari"),
            ("company.thebrowser.Browser", "Arc"),
            ("app.zen-browser.zen", "Zen")
        ]

        for (bid, shortName) in browserBundleIDs {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first else { continue }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var windowsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                  let axWindows = windowsRef as? [AXUIElement] else { continue }

            for win in axWindows {
                var titleRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(win, kAXTitleAttribute as CFString, &titleRef) == .success,
                   let rawTitle = titleRef as? String,
                   let parsed = parseBrowserMediaTitle(rawTitle, shortBrowser: shortName, audioRunning: audioRunning) {
                    return parsed
                }
            }
        }
        return nil
    }

    private func detectBrowserMediaFromWindows(audioRunning: Bool) -> NowPlayingTrack? {
        let browserMap: [String: String] = [
            "Google Chrome": "Chrome",
            "Brave Browser": "Brave",
            "Safari": "Safari",
            "Arc": "Arc",
            "Zen": "Zen",
            "Helium": "Helium",
            "LibreWolf": "LibreWolf"
        ]
        let windows = (CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        for win in windows {
            let owner = (win[kCGWindowOwnerName as String] as? String) ?? ""
            guard let shortBrowser = browserMap[owner] else { continue }
            let rawName = (win[kCGWindowName as String] as? String) ?? ""
            if let parsed = parseBrowserMediaTitle(rawName, shortBrowser: shortBrowser, audioRunning: audioRunning) {
                return parsed
            }
        }
        return nil
    }

    private func parseBrowserMediaTitle(_ rawName: String, shortBrowser: String, audioRunning: Bool) -> NowPlayingTrack? {
        guard !rawName.isEmpty else { return nil }
        let lower = rawName.lowercased()
        let isYT = lower.contains(" - youtube")
        let isYTMusic = lower.contains(" - youtube music")
        guard isYT || isYTMusic else { return nil }

        let cleaned = cleanYouTubeWindowTitle(rawName)
        guard !cleaned.isEmpty, cleaned.lowercased() != "youtube" else { return nil }

        let playing = Date().timeIntervalSince(lastToggleTimestamp) < 1.2 ? track.isPlaying : audioRunning
        let artID = "yt-win-\(cleaned)"
        return NowPlayingTrack(
            title: cleaned,
            artist: isYTMusic ? "YouTube Music · \(shortBrowser)" : "YouTube · \(shortBrowser)",
            album: "",
            sourceApp: isYTMusic ? "YouTube Music" : "YouTube",
            duration: 0,
            elapsedTime: 0,
            timestamp: Date(),
            playbackRate: playing ? 1 : 0,
            isPlaying: playing,
            artwork: artworkCache[artID],
            artworkIdentifier: artID
        )
    }

    private func cleanYouTubeWindowTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("("), let closeIdx = s.firstIndex(of: ")") {
            let inside = s[s.index(after: s.startIndex)..<closeIdx]
            if inside.allSatisfy(\.isNumber) {
                s = String(s[s.index(after: closeIdx)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        for suffix in [
            " - YouTube Music - Google Chrome",
            " - YouTube - Google Chrome",
            " - YouTube Music - Brave",
            " - YouTube - Brave",
            " - YouTube Music - Safari",
            " - YouTube - Safari",
            " - YouTube Music",
            " - YouTube"
        ] {
            if s.hasSuffix(suffix) {
                s = String(s.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        return s
    }

    // MARK: - Sanctioned AppleScript Automation (Chrome / Brave / Safari / Spotify)

    func checkAutomationStatus() {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let candidates = supportedBrowsers.map(\.bundleID) + ["com.spotify.client", "com.apple.Music"]
        let runningTargets = candidates.filter { runningIDs.contains($0) }

        var anyAuthorized = false
        var anyNeedsPrompt = false
        for bid in runningTargets {
            let status = Self.determineAutomationPermission(bundleID: bid, prompt: false)
            if status == noErr {
                anyAuthorized = true
            } else {
                anyNeedsPrompt = true
            }
        }
        browserAutomationAuthorized = anyAuthorized
        needsMediaAutomationPrompt = !anyAuthorized && anyNeedsPrompt
    }

    /// Triggered explicitly by user clicking "Sync Title" / "Enable" — prompts official macOS Automation dialog
    func requestRichMediaSync() {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let targets = (supportedBrowsers.map(\.bundleID) + ["com.spotify.client", "com.apple.Music"])
            .filter { runningIDs.contains($0) }

        scriptQueue.async { [weak self] in
            for bid in targets {
                _ = Self.determineAutomationPermission(bundleID: bid, prompt: true)
            }
            Task { @MainActor [weak self] in
                self?.checkAutomationStatus()
                self?.refreshNowPlaying()
            }
        }
    }

    private func isAutomationAuthorized(bundleID: String) -> Bool {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else { return false }
        return Self.determineAutomationPermission(bundleID: bundleID, prompt: false) == noErr
    }

    private nonisolated static func determineAutomationPermission(bundleID: String, prompt: Bool) -> OSStatus {
        guard let data = bundleID.data(using: .utf8) else { return -1 }
        var desc = AEDesc()
        let createErr = data.withUnsafeBytes { ptr in
            AECreateDesc(DescType(typeApplicationBundleID), ptr.baseAddress, data.count, &desc)
        }
        guard createErr == noErr else { return OSStatus(createErr) }
        defer { AEDisposeDesc(&desc) }
        return AEDeterminePermissionToAutomateTarget(&desc, typeWildCard, typeWildCard, prompt)
    }

    private func fetchBrowserYouTubeViaAppleScript(appName: String, shortName: String, isSafari: Bool, audioRunning: Bool) {
        guard !isFetchingScript else { return }
        isFetchingScript = true

        let scriptSource: String
        if isSafari {
            scriptSource = """
            tell application "Safari"
                repeat with w in windows
                    try
                        set ct to current tab of w
                        set cu to URL of ct
                        if cu contains "youtube.com/watch" or cu contains "youtube.com/shorts" or cu contains "music.youtube.com" then
                            return (name of ct) & "|||" & cu
                        end if
                    end try
                end repeat
                repeat with w in windows
                    repeat with t in tabs of w
                        set u to URL of t
                        if u contains "youtube.com/watch" or u contains "youtube.com/shorts" or u contains "music.youtube.com" then
                            return (name of t) & "|||" & u
                        end if
                    end repeat
                end repeat
            end tell
            return ""
            """
        } else {
            scriptSource = """
            tell application "\(appName)"
                repeat with w in windows
                    try
                        set atab to active tab of w
                        set au to URL of atab
                        if au contains "youtube.com/watch" or au contains "youtube.com/shorts" or au contains "music.youtube.com" or au contains "open.spotify.com" then
                            return (title of atab) & "|||" & au
                        end if
                    end try
                end repeat
                repeat with w in windows
                    repeat with t in tabs of w
                        set u to URL of t
                        if u contains "youtube.com/watch" or u contains "youtube.com/shorts" or u contains "music.youtube.com" or u contains "open.spotify.com" then
                            return (title of t) & "|||" & u
                        end if
                    end repeat
                end repeat
            end tell
            return ""
            """
        }

        scriptQueue.async { [weak self] in
            var err: NSDictionary?
            let out = NSAppleScript(source: scriptSource)?.executeAndReturnError(&err).stringValue ?? ""
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isFetchingScript = false
                let parts = out.components(separatedBy: "|||")
                if parts.count == 2, !parts[0].isEmpty {
                    let title = self.cleanYouTubeWindowTitle(parts[0])
                    let urlStr = parts[1]
                    let isYTMusic = urlStr.contains("music.youtube.com")
                    let isWebSpotify = urlStr.contains("open.spotify.com")
                    let videoID = Self.extractYouTubeVideoID(from: urlStr)
                    let artKey = videoID ?? "yt-\(title)"
                    let playing = Date().timeIntervalSince(self.lastToggleTimestamp) < 1.2 ? self.track.isPlaying : audioRunning

                    let source = isWebSpotify ? "Spotify" : (isYTMusic ? "YouTube Music" : "YouTube")
                    let t = NowPlayingTrack(
                        title: title,
                        artist: "\(source) · \(shortName)",
                        album: "",
                        sourceApp: source,
                        duration: 0,
                        elapsedTime: 0,
                        timestamp: Date(),
                        playbackRate: playing ? 1 : 0,
                        isPlaying: playing,
                        artwork: self.artworkCache[artKey],
                        artworkIdentifier: artKey
                    )
                    self.applyTrack(t)

                    if let videoID, self.artworkCache[artKey] == nil {
                        self.loadRemoteArtwork(
                            urlString: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg",
                            cacheKey: artKey
                        )
                    }
                }
            }
        }
    }

    private func fetchSpotifyViaAppleScript(updateFullTrack: Bool) {
        let scriptSource = """
        tell application "Spotify"
            if player state is playing or player state is paused then
                set st to player state as string
                set nm to name of current track
                set ar to artist of current track
                set al to album of current track
                set aw to artwork url of current track
                set tid to id of current track
                set pos to player position as string
                set dur to (duration of current track) / 1000 as string
                return st & "|||" & nm & "|||" & ar & "|||" & al & "|||" & aw & "|||" & tid & "|||" & pos & "|||" & dur
            end if
        end tell
        return ""
        """
        scriptQueue.async { [weak self] in
            var err: NSDictionary?
            let out = NSAppleScript(source: scriptSource)?.executeAndReturnError(&err).stringValue ?? ""
            Task { @MainActor [weak self] in
                guard let self else { return }
                let parts = out.components(separatedBy: "|||")
                guard parts.count == 8, !parts[1].isEmpty else { return }
                let stateStr = parts[0].lowercased()
                let playing = stateStr == "playing"
                let artURL = parts[4]
                let trackID = parts[5]
                let pos = Double(parts[6]) ?? 0
                let dur = Double(parts[7]) ?? 0

                if !artURL.isEmpty && self.artworkCache[trackID] == nil {
                    self.loadRemoteArtwork(urlString: artURL, cacheKey: trackID)
                }

                if updateFullTrack {
                    let t = NowPlayingTrack(
                        title: parts[1],
                        artist: parts[2],
                        album: parts[3],
                        sourceApp: "Spotify",
                        duration: dur,
                        elapsedTime: pos,
                        timestamp: Date(),
                        playbackRate: playing ? 1 : 0,
                        isPlaying: playing,
                        artwork: self.artworkCache[trackID],
                        artworkIdentifier: trackID
                    )
                    self.spotifyTrack = t
                    if playing || !self.track.hasContent {
                        self.applyTrack(t)
                    }
                }
            }
        }
    }

    private nonisolated static func extractYouTubeVideoID(from urlString: String) -> String? {
        if let comps = URLComponents(string: urlString),
           let v = comps.queryItems?.first(where: { $0.name == "v" })?.value, !v.isEmpty {
            return v
        }
        if let range = urlString.range(of: "/shorts/") {
            let tail = urlString[range.upperBound...]
            let id = tail.split(whereSeparator: { $0 == "?" || $0 == "/" || $0 == "&" }).first
            if let id, !id.isEmpty { return String(id) }
        }
        return nil
    }

    private func loadRemoteArtwork(urlString: String, cacheKey: String) {
        guard !pendingArtworkURLs.contains(cacheKey), let url = URL(string: urlString) else { return }
        pendingArtworkURLs.insert(cacheKey)
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let image = NSImage(data: data) else {
                Task { @MainActor [weak self] in self?.pendingArtworkURLs.remove(cacheKey) }
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pendingArtworkURLs.remove(cacheKey)
                self.artworkCache[cacheKey] = image
                if self.track.artworkIdentifier == cacheKey {
                    self.track.artwork = image
                }
                if self.spotifyTrack?.artworkIdentifier == cacheKey {
                    self.spotifyTrack?.artwork = image
                }
            }
        }.resume()
    }

    private func applyTrack(_ incoming: NowPlayingTrack) {
        var updated = incoming
        if updated.artwork == nil, let cached = artworkCache[updated.artworkIdentifier] {
            updated.artwork = cached
        }
        self.track = updated
        if !isScrubbing {
            self.liveElapsedTime = computedElapsed(for: updated)
        }
    }

    private func computedElapsed(for t: NowPlayingTrack) -> Double {
        guard t.duration > 0 else { return 0 }
        let base = t.elapsedTime
        if t.isPlaying && t.playbackRate > 0 {
            let delta = max(0, Date().timeIntervalSince(t.timestamp))
            return min(t.duration, base + delta * t.playbackRate)
        }
        return min(t.duration, max(0, base))
    }

    private func tickElapsedTime() {
        guard !isScrubbing, track.hasContent, track.duration > 0 else { return }
        liveElapsedTime = computedElapsed(for: track)
    }

    // MARK: - Transport Controls

    func togglePlayPause() {
        lastToggleTimestamp = Date()
        _ = sendCommandFn?(2, nil)
        let nextPlaying = !(track.isPlaying || isAudioActiveOnSystem)
        track.isPlaying = nextPlaying
        track.playbackRate = nextPlaying ? 1 : 0
        isAudioActiveOnSystem = nextPlaying
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshNowPlaying()
        }
    }

    func nextTrack() {
        _ = sendCommandFn?(4, nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshNowPlaying()
        }
    }

    func previousTrack() {
        _ = sendCommandFn?(5, nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshNowPlaying()
        }
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(track.duration, seconds))
        liveElapsedTime = clamped
        track.elapsedTime = clamped
        track.timestamp = Date()
        setElapsedTimeFn?(clamped)
    }

    // MARK: - CoreAudio System Output Volume & Active Playback Detection

    private func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : nil
    }

    private func isSystemAudioRunning() -> Bool {
        guard let deviceID = defaultOutputDeviceID() else { return false }
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &running) == noErr {
            return running != 0
        }
        return false
    }

    func refreshVolume() {
        guard let deviceID = defaultOutputDeviceID() else { return }
        var vol: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var volAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &volAddress, 0, nil, &size, &vol) == noErr {
            volume = max(0, min(1, vol))
        }

        var muted: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &muteAddress),
           AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &muteSize, &muted) == noErr {
            isMuted = muted != 0
        }
    }

    func setVolume(_ newValue: Float) {
        let clamped = max(0, min(1, newValue))
        volume = clamped
        guard let deviceID = defaultOutputDeviceID() else { return }

        var vol = Float32(clamped)
        let size = UInt32(MemoryLayout<Float32>.size)
        var volAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(deviceID, &volAddress, 0, nil, size, &vol)

        if clamped > 0.01 && isMuted {
            setMuted(false)
        }
    }

    func setMuted(_ mute: Bool) {
        isMuted = mute
        guard let deviceID = defaultOutputDeviceID() else { return }
        var val: UInt32 = mute ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var muteAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &muteAddress) {
            AudioObjectSetPropertyData(deviceID, &muteAddress, 0, nil, size, &val)
        }
    }
}
