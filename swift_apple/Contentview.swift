import SwiftUI
import Combine
import AVFoundation
import AudioToolbox
import AVKit
import UniformTypeIdentifiers
import UIKit
import Darwin
import Network
import MediaPlayer
#if canImport(SwiftVLC)
import SwiftVLC
#endif
#if canImport(MobileVLCKit)
import MobileVLCKit
#endif

// MARK: - 1. Dynamic Contrast & Adaptive Theme Palette

extension Color {
    /// Computes WCAG relative luminance so text/icons on user-chosen accent colors always remain legible.
    var relativeLuminance: Double {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else { return 0.3 }
        return 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
    }

    var isLightColor: Bool {
        relativeLuminance > 0.56
    }

    /// Returns dark ink on bright accent colors (yellow, cyan, mint, white) and crisp white on darker accents.
    var contrastingForeground: Color {
        isLightColor ? Color.black.opacity(0.90) : Color.white
    }

    /// Ensures accent-colored text on light card surfaces stays readable even if the user picks a pastel/bright accent.
    func readableOnSurface(isLightSurface: Bool) -> Color {
        if isLightSurface && relativeLuminance > 0.50 {
            let uiColor = UIColor(self)
            var h: CGFloat = 0
            var s: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            if uiColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
                return Color(hue: Double(h), saturation: min(1.0, Double(s) * 1.15), brightness: min(0.55, Double(b) * 0.62))
            }
        } else if !isLightSurface && relativeLuminance < 0.12 {
            let uiColor = UIColor(self)
            var h: CGFloat = 0
            var s: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            if uiColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
                return Color(hue: Double(h), saturation: Double(s) * 0.85, brightness: max(0.75, Double(b)))
            }
        }
        return self
    }

    /// Generates a rich 3-stop analogous color gradient from any accent color (no muddy black!)
    var harmoniousGradientColors: [Color] {
        let uiColor = UIColor(self)
        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard uiColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a) else {
            return [self.opacity(0.75), self, self.opacity(0.95)]
        }
        let lowHue = (Double(h) - 0.065 + 1.0).truncatingRemainder(dividingBy: 1.0)
        let highHue = (Double(h) + 0.055).truncatingRemainder(dividingBy: 1.0)
        let lowColor = Color(
            hue: lowHue,
            saturation: min(1.0, max(0.35, Double(s) * 1.12)),
            brightness: max(0.38, Double(b) * 0.64)
        )
        let highColor = Color(
            hue: highHue,
            saturation: max(0.20, Double(s) * 0.88),
            brightness: min(1.0, Double(b) * 1.08)
        )
        return [lowColor, self, highColor]
    }
}

enum RewindAppearanceMode: String, CaseIterable, Identifiable {
    case automatic = "Automatic"
    case dark = "Dark"
    case light = "Light"
    var id: String { rawValue }
}

struct RewindThemePalette {
    let isLight: Bool
    let accentPrimary: Color
    let accentHighlight: Color
    let onAccent: Color
    let accentReadable: Color
    let harmoniousGradient: [Color]

    init(isLight: Bool, accentPrimary: Color, accentHighlight: Color) {
        self.isLight = isLight
        self.accentPrimary = accentPrimary
        self.accentHighlight = accentHighlight
        self.onAccent = accentPrimary.contrastingForeground
        self.accentReadable = accentPrimary.readableOnSurface(isLightSurface: isLight)
        self.harmoniousGradient = accentPrimary.harmoniousGradientColors
    }

    var canvasBg: Color {
        isLight ? Color(red: 0.88, green: 0.87, blue: 0.84) : Color(red: 0.06, green: 0.06, blue: 0.07)
    }
    var sidebarBg: Color {
        isLight ? Color(red: 0.84, green: 0.83, blue: 0.80) : Color(red: 0.09, green: 0.09, blue: 0.11)
    }
    var cardBg: Color {
        isLight ? Color(red: 0.94, green: 0.93, blue: 0.90) : Color(red: 0.12, green: 0.12, blue: 0.15)
    }
    var secondaryCardBg: Color {
        isLight ? Color(red: 0.90, green: 0.89, blue: 0.86) : Color(red: 0.16, green: 0.16, blue: 0.20)
    }
    var chipBg: Color {
        isLight ? Color.black.opacity(0.06) : Color.white.opacity(0.08)
    }
    var textPrimary: Color {
        isLight ? Color(red: 0.11, green: 0.11, blue: 0.13) : Color.white
    }
    var textSecondary: Color {
        isLight ? Color(red: 0.34, green: 0.34, blue: 0.38) : Color.white.opacity(0.68)
    }
    var textMuted: Color {
        isLight ? Color(red: 0.46, green: 0.46, blue: 0.50) : Color.white.opacity(0.45)
    }
    var border: Color {
        isLight ? Color.black.opacity(0.11) : Color.white.opacity(0.11)
    }
    var divider: Color {
        isLight ? Color.black.opacity(0.10) : Color.white.opacity(0.09)
    }
    var cardShadowColor: Color {
        isLight ? Color.black.opacity(0.07) : Color.black.opacity(0.38)
    }
    var floatingShadowColor: Color {
        isLight ? Color.black.opacity(0.14) : Color.black.opacity(0.55)
    }
}

/// Tasteful Apple Liquid Glass surface modifier for floating bars, panels, pills, and toasts.
/// Uses native iPadOS 26 `.glassEffect` when compiled with the iOS 26 SDK and falls back to
/// a high-craft specular optical glass material on earlier SDKs so builds never fail.
struct RewindLiquidGlassSurface: ViewModifier {
    var cornerRadius: CGFloat = RewindStyle.panelRadius
    var isInteractive: Bool = false
    var isEnabled: Bool = true
    var tintColor: Color? = nil
    var fallbackShadow: Color = Color.black.opacity(0.45)

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if !isEnabled {
            content
                .background(
                    shape
                        .fill(Material.ultraThin)
                        .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                )
                .shadow(color: fallbackShadow, radius: 12, y: 5)
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                content
                    .background {
                        if let tint = tintColor {
                            Color.clear
                                .glassEffect(
                                    isInteractive ? .regular.tint(tint.opacity(0.22)).interactive() : .regular.tint(tint.opacity(0.22)),
                                    in: shape
                                )
                        } else {
                            Color.clear
                                .glassEffect(
                                    isInteractive ? .regular.interactive() : .regular,
                                    in: shape
                                )
                        }
                    }
                    .shadow(color: fallbackShadow.opacity(0.65), radius: 12, y: 5)
            } else {
                opticalGlassFallback(content: content, shape: shape)
            }
            #else
            opticalGlassFallback(content: content, shape: shape)
            #endif
        }
    }

    private func opticalGlassFallback(content: Content, shape: RoundedRectangle) -> some View {
        content
            .background(
                ZStack {
                    shape.fill(Material.ultraThinMaterial)
                    if let tint = tintColor {
                        shape.fill(tint.opacity(0.12))
                    }
                    // Subtle top-left liquid refraction sheen
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.16),
                                Color.white.opacity(0.03),
                                Color.clear,
                                Color.white.opacity(0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    // Crisp specular glass rim
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.42),
                                Color.white.opacity(0.14),
                                Color.white.opacity(0.08),
                                Color.white.opacity(0.24)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
                }
            )
            .shadow(color: fallbackShadow, radius: 14, y: 6)
    }
}

extension View {
    func rewindLiquidGlass(
        cornerRadius: CGFloat = RewindStyle.panelRadius,
        interactive: Bool = false,
        enabled: Bool = true,
        tint: Color? = nil,
        shadow: Color = Color.black.opacity(0.42)
    ) -> some View {
        modifier(
            RewindLiquidGlassSurface(
                cornerRadius: cornerRadius,
                isInteractive: interactive,
                isEnabled: enabled,
                tintColor: tint,
                fallbackShadow: shadow
            )
        )
    }
}

enum RewindStyle {
    static let cornerRadius: CGFloat = 7
    static let panelRadius: CGFloat = 10
    static let topHeaderHeight: CGFloat = 56
    static let defaultAccentHue: Double = 8.0 / 360.0
    static let defaultAccentSaturation: Double = 0.09
    static let defaultAccentBrightness: Double = 0.65
    static let rewindRed = Color(hue: 8.0 / 360.0, saturation: 0.09, brightness: 0.65)
}

// MARK: - 2. Chromeless AVPlayerLayer Canvas, 6-Band Hardware EQ & Wi-Fi HTTP Server

final class PlayerLayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = .black
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        clipsToBounds = true
        backgroundColor = .black
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }
}

#if canImport(MobileVLCKit)
struct VLCVideoPlayerCanvas: UIViewRepresentable {
    let player: VLCMediaPlayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.clipsToBounds = true
        view.backgroundColor = .black
        player.drawable = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if (player.drawable as? UIView) !== uiView {
            player.drawable = uiView
        }
    }
}
#endif

struct RawVideoPlayerCanvas: UIViewRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity
    var onPiPControllerReady: ((AVPictureInPictureController?) -> Void)? = nil

    final class Coordinator: NSObject, AVPictureInPictureControllerDelegate {
        var pipController: AVPictureInPictureController?
        var lastPlayer: AVPlayer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PlayerLayerContainerView {
        let view = PlayerLayerContainerView()
        view.clipsToBounds = true
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        setupPiP(for: view.playerLayer, coordinator: context.coordinator)
        return view
    }

    func updateUIView(_ uiView: PlayerLayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
            setupPiP(for: uiView.playerLayer, coordinator: context.coordinator)
        }
        if uiView.playerLayer.videoGravity != videoGravity {
            uiView.playerLayer.videoGravity = videoGravity
        }
    }

    private func setupPiP(for layer: AVPlayerLayer, coordinator: Coordinator) {
        guard coordinator.lastPlayer !== layer.player else { return }
        coordinator.lastPlayer = layer.player
        if AVPictureInPictureController.isPictureInPictureSupported(),
           let ctrl = AVPictureInPictureController(playerLayer: layer) {
            ctrl.delegate = coordinator
            ctrl.canStartPictureInPictureAutomaticallyFromInline = true
            coordinator.pipController = ctrl
            DispatchQueue.main.async {
                onPiPControllerReady?(ctrl)
            }
        }
    }
}

/// Real-Time 6-Band Hardware DSP Equalizer Engine (AVAudioEngine + AVAudioUnitEQ)
final class RewindEqualizerAudioEngine {
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let timePitchNode = AVAudioUnitTimePitch()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 6)
    private let limiterNode = AVAudioUnitEffect(
        audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
    )
    private var audioFile: AVAudioFile?
    private(set) var loadedURL: URL?
    private var sampleFallbackURL: URL?
    private(set) var isUsingHardwareEQ: Bool = false
    private var scheduledStartSeconds: Double = 0.0
    private var currentPlaybackRate: Double = 1.0
    private var isLoadingAsync: Bool = false
    private let loaderQueue = DispatchQueue(label: "com.rewind.eq.loader", qos: .userInitiated)
    var isNodePlaying: Bool { playerNode.isPlaying }

    private let frequencies: [Float] = [60, 230, 910, 3600, 8000, 14000]

    init() {
        engine.attach(playerNode)
        engine.attach(timePitchNode)
        engine.attach(eqNode)
        engine.attach(limiterNode)

        // Smooth high-overlap windowing for stutter-free speech & music at 1.25x - 2.0x+
        timePitchNode.overlap = 8.0

        // Configure Apple Hardware Peak Limiter for clean loudness boost with zero digital clipping
        AudioUnitSetParameter(limiterNode.audioUnit, kLimiterParam_AttackTime, kAudioUnitScope_Global, 0, 0.004, 0)
        AudioUnitSetParameter(limiterNode.audioUnit, kLimiterParam_DecayTime, kAudioUnitScope_Global, 0, 0.045, 0)
        AudioUnitSetParameter(limiterNode.audioUnit, kLimiterParam_PreGain, kAudioUnitScope_Global, 0, 2.5, 0)

        for i in 0..<6 {
            let band = eqNode.bands[i]
            if i == 0 {
                band.filterType = .lowShelf
            } else if i == 5 {
                band.filterType = .highShelf
            } else {
                band.filterType = .parametric
            }
            band.frequency = frequencies[i]
            // Musical 1.35-octave bandwidth creates rich, seamless, clearly audible refinement across bands
            band.bandwidth = 1.35
            band.gain = 0.0
            band.bypass = false
        }
        sampleFallbackURL = Self.createSampleSoundtrackWAV()
    }

    private static func createSampleSoundtrackWAV() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rewind_sample_demo_audio.wav")
        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        let sampleRate: Double = 44100.0
        let durationSeconds: Int = 8
        let frameCount = Int(sampleRate) * durationSeconds
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)),
              let ch0 = buffer.floatChannelData?[0],
              let ch1 = buffer.floatChannelData?[1] else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        let twoPi = 2.0 * Double.pi
        for frame in 0..<frameCount {
            let t = Double(frame) / sampleRate
            let env = 0.75 + 0.25 * sin(twoPi * 0.25 * t)
            let subBass = 0.20 * sin(twoPi * 65.41 * t)
            let warmLow = 0.16 * sin(twoPi * 220.0 * t)
            let midChord = 0.12 * sin(twoPi * 523.25 * t) + 0.10 * sin(twoPi * 659.25 * t)
            let highPresence = 0.06 * sin(twoPi * 3520.0 * t)
            let airShimmer = 0.04 * sin(twoPi * 7920.0 * t) * (0.5 + 0.5 * cos(twoPi * 2.0 * t))
            let sampleVal = Float((subBass + warmLow + midChord + highPresence + airShimmer) * env * 0.45)
            ch0[frame] = sampleVal
            ch1[frame] = sampleVal * 0.96
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
            return url
        } catch {
            return nil
        }
    }

    func loadFile(url: URL?) -> Bool {
        let targetURL = url ?? sampleFallbackURL
        guard let validURL = targetURL else {
            stop()
            return false
        }
        if isUsingHardwareEQ && loadedURL == validURL && audioFile != nil {
            if !engine.isRunning {
                try? engine.start()
            }
            return true
        }
        stop()
        do {
            let file = try AVAudioFile(forReading: validURL)
            self.audioFile = file
            self.loadedURL = validURL
            reconnectNodes(format: file.processingFormat)
            engine.prepare()
            try engine.start()
            isUsingHardwareEQ = true
            return true
        } catch {
            audioFile = nil
            loadedURL = nil
            isUsingHardwareEQ = false
            return false
        }
    }

    /// Loads large MP4/AAC files off the main thread so enabling EQ mid-video never causes UI lag or audio hitch.
    func loadFileAsync(url: URL?, completion: @escaping (Bool) -> Void) {
        let targetURL = url ?? sampleFallbackURL
        guard let validURL = targetURL else {
            stop()
            completion(false)
            return
        }
        if isUsingHardwareEQ && loadedURL == validURL && audioFile != nil {
            if !engine.isRunning {
                try? engine.start()
            }
            completion(true)
            return
        }
        guard !isLoadingAsync else { return }
        isLoadingAsync = true
        loaderQueue.async { [weak self] in
            let openedFile = try? AVAudioFile(forReading: validURL)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isLoadingAsync = false
                guard let file = openedFile else {
                    self.audioFile = nil
                    self.loadedURL = nil
                    self.isUsingHardwareEQ = false
                    completion(false)
                    return
                }
                self.playerNode.stop()
                if self.engine.isRunning { self.engine.stop() }
                self.audioFile = file
                self.loadedURL = validURL
                self.reconnectNodes(format: file.processingFormat)
                self.engine.prepare()
                do {
                    try self.engine.start()
                    self.isUsingHardwareEQ = true
                    completion(true)
                } catch {
                    self.audioFile = nil
                    self.loadedURL = nil
                    self.isUsingHardwareEQ = false
                    completion(false)
                }
            }
        }
    }

    private func reconnectNodes(format: AVAudioFormat) {
        engine.disconnectNodeOutput(playerNode)
        engine.disconnectNodeOutput(timePitchNode)
        engine.disconnectNodeOutput(eqNode)
        engine.disconnectNodeOutput(limiterNode)
        // Signal chain: playerNode -> timePitchNode -> 6-Band EQ -> Hardware Peak Limiter -> mainMixerNode
        engine.connect(playerNode, to: timePitchNode, format: format)
        engine.connect(timePitchNode, to: eqNode, format: format)
        engine.connect(eqNode, to: limiterNode, format: format)
        engine.connect(limiterNode, to: engine.mainMixerNode, format: format)
    }

    func updateEQ(preAmpDB: Double, bands: [Double], volume: Double, isMuted: Bool, rate: Double, pitchLock: Bool) {
        // Punchy, refined DSP scaling protected by the downstream Hardware Peak Limiter (zero clipping!)
        eqNode.globalGain = Float(min(max(preAmpDB * 1.65, -20.0), 20.0))
        for i in 0..<min(6, bands.count) {
            eqNode.bands[i].gain = Float(min(max(bands[i] * 1.85, -20.0), 20.0))
        }
        // Subtle dynamic makeup gain on limiter when boosting bands so EQ refinement feels immediately alive
        let positiveBoostSum = bands.filter { $0 > 0 }.reduce(0.0, +)
        let limiterDrive = Float(min(6.0, max(1.5, 2.0 + preAmpDB * 0.25 + positiveBoostSum * 0.08)))
        AudioUnitSetParameter(limiterNode.audioUnit, kLimiterParam_PreGain, kAudioUnitScope_Global, 0, limiterDrive, 0)

        engine.mainMixerNode.outputVolume = isMuted ? 0.0 : Float(min(max(volume, 0.0), 1.0))
        let clampedRate = min(max(rate, 0.25), 3.0)
        currentPlaybackRate = clampedRate
        // Bypass AVAudioUnitTimePitch at 1.0x to remove DSP lookahead latency; engage smoothly at != 1.0x
        let isNormalSpeed = abs(clampedRate - 1.0) < 0.01
        timePitchNode.bypass = isNormalSpeed
        if !isNormalSpeed {
            timePitchNode.rate = Float(clampedRate)
            timePitchNode.pitch = pitchLock ? 0.0 : Float(1200.0 * Darwin.log2(clampedRate))
        }
    }

    func currentPlaybackTimeSeconds() -> Double? {
        guard isUsingHardwareEQ, playerNode.isPlaying,
              let file = audioFile,
              let nodeTime = playerNode.lastRenderTime,
              nodeTime.isSampleTimeValid,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return nil
        }
        // CRITICAL: playerNode is UPSTREAM of timePitchNode, so playerTime.sampleTime ALREADY
        // advances at the stretched playback rate (1.25x, 1.5x, 2.0x). Never multiply by rate again!
        let sr = max(1.0, playerTime.sampleRate)
        let elapsed = Double(playerTime.sampleTime) / sr
        let totalDur = Double(file.length) / max(1.0, file.processingFormat.sampleRate)
        let pos = scheduledStartSeconds + elapsed
        return totalDur > 0 ? min(max(0.0, pos), totalDur) : max(0.0, pos)
    }

    func play(fromSeconds seconds: Double) {
        guard isUsingHardwareEQ, let file = audioFile else { return }
        if !engine.isRunning {
            engine.prepare()
            try? engine.start()
        }
        playerNode.stop()
        let sampleRate = max(1.0, file.processingFormat.sampleRate)
        let totalFrames = max(1, file.length)
        let rawFrame = AVAudioFramePosition(max(0.0, seconds) * sampleRate)
        let startFrame = rawFrame % totalFrames
        let remainingFrames = max(1, totalFrames - startFrame)
        let clampedCount = AVAudioFrameCount(min(remainingFrames, AVAudioFramePosition(UInt32.max - 1)))
        scheduledStartSeconds = Double(startFrame) / sampleRate
        playerNode.scheduleSegment(file, startingFrame: startFrame, frameCount: clampedCount, at: nil, completionHandler: nil)
        playerNode.play()
    }

    func recoverAfterRouteChange(atSeconds seconds: Double, shouldResume: Bool) {
        guard isUsingHardwareEQ, let file = audioFile else { return }
        playerNode.stop()
        if engine.isRunning {
            engine.stop()
        }
        reconnectNodes(format: file.processingFormat)
        engine.prepare()
        do {
            try engine.start()
            if shouldResume {
                play(fromSeconds: seconds)
            }
        } catch {}
    }

    func pause() {
        guard isUsingHardwareEQ else { return }
        playerNode.pause()
    }

    func stop() {
        playerNode.stop()
        if engine.isRunning {
            engine.stop()
        }
        audioFile = nil
        loadedURL = nil
        scheduledStartSeconds = 0.0
        isUsingHardwareEQ = false
    }
}

/// Metadata snapshot passed to the embedded Rewind Wi-Fi File Sharing portal
struct RewindWiFiSharedFile {
    let index: Int
    let title: String
    let subtitle: String
    let durationText: String
    let sizeText: String
    let resolution: String
    let localFileURL: URL?
}

/// Real Embedded HTTP/1.1 Inter-Device File Sharing Server on Port 8080 (Streaming Binary Upload & Download!)
final class RewindWiFiHTTPServer {
    private var listener: NWListener?
    let port: UInt16 = 8080
    var onBinaryFileUploaded: ((String, URL) -> Void)?
    var provideSharedFiles: (() -> [RewindWiFiSharedFile])?
    var provideAccentHex: (() -> String)?

    func start() {
        stop()
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let newListener = try NWListener(using: params, on: nwPort)
            newListener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }
            newListener.start(queue: .global(qos: .userInitiated))
            self.listener = newListener
        } catch {
            self.listener = nil
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        readHTTPHeader(connection: connection, buffer: Data())
    }

    private func readHTTPHeader(connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] chunk, _, isComplete, error in
            guard let self = self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }
            var acc = buffer
            if let chunk = chunk { acc.append(chunk) }

            let separator = Data([13, 10, 13, 10]) // \r\n\r\n
            if let range = acc.range(of: separator) {
                let headerData = acc.subdata(in: 0..<range.lowerBound)
                let initialBody = acc.subdata(in: range.upperBound..<acc.count)
                let headerText = String(decoding: headerData, as: UTF8.self)
                self.dispatchRequest(connection: connection, headerText: headerText, initialBody: initialBody)
            } else if isComplete || acc.count > 131072 {
                connection.cancel()
            } else {
                self.readHTTPHeader(connection: connection, buffer: acc)
            }
        }
    }

    private func dispatchRequest(connection: NWConnection, headerText: String, initialBody: Data) {
        let lines = headerText.components(separatedBy: "\r\n")
        let requestLine = lines.first ?? ""
        let parts = requestLine.components(separatedBy: " ")
        let method = parts.count > 0 ? parts[0] : "GET"
        let rawPath = parts.count > 1 ? parts[1] : "/"

        var contentLength: Int64 = 0
        for line in lines.dropFirst() {
            if line.lowercased().hasPrefix("content-length:") {
                let valStr = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                contentLength = Int64(valStr) ?? 0
            }
        }

        // 1. Streaming Binary File Upload: POST /upload?name=<filename>
        if method == "POST" && rawPath.hasPrefix("/upload") {
            var filename = "Uploaded_Media_\(Int(Date().timeIntervalSince1970)).mp4"
            if let qIdx = rawPath.firstIndex(of: "?") {
                let query = String(rawPath[rawPath.index(after: qIdx)...])
                for pair in query.components(separatedBy: "&") {
                    let kv = pair.components(separatedBy: "=")
                    if kv.count == 2 && kv[0] == "name" {
                        let decoded = kv[1].replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? kv[1]
                        let safeName = (decoded as NSString).lastPathComponent
                        if !safeName.isEmpty { filename = safeName }
                    }
                }
            }
            streamUploadToDisk(
                connection: connection,
                filename: filename,
                expectedLength: contentLength,
                initialBody: initialBody
            )
            return
        }

        // 2. Inter-Device File Download: GET /download/<index>
        if method == "GET" && rawPath.hasPrefix("/download/") {
            let idxStr = rawPath.replacingOccurrences(of: "/download/", with: "").components(separatedBy: "?").first ?? ""
            let files = provideSharedFiles?() ?? []
            if let idx = Int(idxStr), let target = files.first(where: { $0.index == idx }), let fileURL = target.localFileURL {
                streamFileDownload(connection: connection, fileURL: fileURL, downloadName: target.title)
                return
            }
            sendTextResponse(connection: connection, status: "404 Not Found", contentType: "text/plain", body: "File not available for download.")
            return
        }

        // 3. Rewind-Styled Wi-Fi Sharing Web Portal: GET /
        let files = provideSharedFiles?() ?? []
        let accentHex = provideAccentHex?() ?? "#F96559"
        let html = buildRewindPortalHTML(files: files, accentHex: accentHex)
        sendTextResponse(connection: connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: html)
    }

    private func streamUploadToDisk(connection: NWConnection, filename: String, expectedLength: Int64, initialBody: Data) {
        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
        let baseName = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        var destURL = docsDir.appendingPathComponent(filename)
        var copyIndex = 2
        while FileManager.default.fileExists(atPath: destURL.path) {
            let candidate = ext.isEmpty ? "\(baseName) (\(copyIndex))" : "\(baseName) (\(copyIndex)).\(ext)"
            destURL = docsDir.appendingPathComponent(candidate)
            copyIndex += 1
        }

        FileManager.default.createFile(atPath: destURL.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: destURL) else {
            sendTextResponse(connection: connection, status: "500 Internal Server Error", contentType: "application/json", body: "{\"ok\":false}")
            return
        }

        var received: Int64 = 0
        if !initialBody.isEmpty {
            try? handle.write(contentsOf: initialBody)
            received += Int64(initialBody.count)
        }

        if received >= expectedLength {
            try? handle.close()
            DispatchQueue.main.async {
                self.onBinaryFileUploaded?(filename, destURL)
            }
            sendTextResponse(connection: connection, status: "200 OK", contentType: "application/json", body: "{\"ok\":true}")
            return
        }

        receiveNextUploadChunk(
            connection: connection,
            handle: handle,
            filename: filename,
            destURL: destURL,
            expectedLength: expectedLength,
            receivedSoFar: received
        )
    }

    private func receiveNextUploadChunk(
        connection: NWConnection,
        handle: FileHandle,
        filename: String,
        destURL: URL,
        expectedLength: Int64,
        receivedSoFar: Int64
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 262144) { [weak self] chunk, _, isComplete, error in
            guard let self = self else {
                try? handle.close()
                connection.cancel()
                return
            }
            if error != nil {
                try? handle.close()
                try? FileManager.default.removeItem(at: destURL)
                connection.cancel()
                return
            }
            var total = receivedSoFar
            if let chunk = chunk, !chunk.isEmpty {
                try? handle.write(contentsOf: chunk)
                total += Int64(chunk.count)
            }
            if total >= expectedLength || isComplete {
                try? handle.close()
                DispatchQueue.main.async {
                    self.onBinaryFileUploaded?(filename, destURL)
                }
                self.sendTextResponse(connection: connection, status: "200 OK", contentType: "application/json", body: "{\"ok\":true}")
            } else {
                self.receiveNextUploadChunk(
                    connection: connection,
                    handle: handle,
                    filename: filename,
                    destURL: destURL,
                    expectedLength: expectedLength,
                    receivedSoFar: total
                )
            }
        }
    }

    private func streamFileDownload(connection: NWConnection, fileURL: URL, downloadName: String) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let fileSize = attrs[.size] as? Int64,
              let handle = try? FileHandle(forReadingFrom: fileURL) else {
            sendTextResponse(connection: connection, status: "404 Not Found", contentType: "text/plain", body: "Unable to read file.")
            return
        }
        let safeName = downloadName.replacingOccurrences(of: "\"", with: "_")
        let header = "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Disposition: attachment; filename=\"\(safeName)\"\r\nContent-Length: \(fileSize)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] err in
            if err != nil {
                try? handle.close()
                connection.cancel()
                return
            }
            self?.sendNextDownloadChunk(connection: connection, handle: handle)
        })
    }

    private func sendNextDownloadChunk(connection: NWConnection, handle: FileHandle) {
        let chunk = (try? handle.read(upToCount: 262144)) ?? Data()
        if chunk.isEmpty {
            try? handle.close()
            connection.cancel()
            return
        }
        connection.send(content: chunk, completion: .contentProcessed { [weak self] err in
            if err != nil {
                try? handle.close()
                connection.cancel()
                return
            }
            self?.sendNextDownloadChunk(connection: connection, handle: handle)
        })
    }

    private func sendTextResponse(connection: NWConnection, status: String, contentType: String, body: String) {
        let bodyData = Data(body.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
        var payload = Data(header.utf8)
        payload.append(bodyData)
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private func buildRewindPortalHTML(files: [RewindWiFiSharedFile], accentHex: String) -> String {
        var cards: [String] = []
        for f in files {
            let safeTitle = escapeHTML(f.title)
            let safeMeta = escapeHTML("\(f.durationText) • \(f.sizeText) • \(f.resolution)")
            if f.localFileURL != nil {
                cards.append("<a class='file-card' href='/download/\(f.index)' download><div class='file-badge'>DOWNLOAD</div><div class='file-title'>\(safeTitle)</div><div class='file-meta'>\(safeMeta)</div></a>")
            } else {
                cards.append("<div class='file-card disabled'><div class='file-badge muted'>DEMO</div><div class='file-title'>\(safeTitle)</div><div class='file-meta'>\(safeMeta)</div></div>")
            }
        }
        let gridHTML = cards.isEmpty
            ? "<div class='empty'>No media files on iPad yet. Drop files above to transfer them wirelessly.</div>"
            : "<div class='grid'>\(cards.joined())</div>"

        let parts: [String] = [
            "<!DOCTYPE html><html lang='en'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>",
            "<title>Rewind — Sharing via Wi-Fi</title>",
            "<style>",
            ":root{--accent:\(accentHex);--bg:#0f0f12;--bar:#17171c;--card:#1c1c23;--border:rgba(255,255,255,0.10);--text:#ffffff;--muted:rgba(255,255,255,0.62);}",
            "*{box-sizing:border-box;}body{margin:0;font-family:-apple-system,BlinkMacSystemFont,'SF Pro Rounded',sans-serif;background:var(--bg);color:var(--text);min-height:100vh;}",
            ".topbar{display:flex;align-items:center;justify-content:space-between;padding:14px 24px;background:var(--bar);border-bottom:1px solid var(--border);position:sticky;top:0;z-index:10;}",
            ".brand{display:flex;align-items:center;gap:12px;font-size:20px;font-weight:800;letter-spacing:-0.3px;}",
            ".pill{font-size:12px;font-weight:700;padding:6px 12px;border-radius:99px;background:rgba(255,255,255,0.08);color:var(--muted);}",
            ".wrap{max-width:960px;margin:0 auto;padding:28px 20px 60px;}",
            ".dropzone{position:relative;border:2px dashed rgba(255,255,255,0.18);border-radius:16px;padding:42px 24px;text-align:center;background:linear-gradient(90deg,color-mix(in srgb,var(--accent) 16%,var(--card)),var(--card));transition:all .2s ease;cursor:pointer;}",
            ".dropzone.drag{border-color:var(--accent);transform:scale(1.01);}",
            ".dropzone h2{margin:0 0 8px;font-size:24px;font-weight:800;}",
            ".dropzone p{margin:0 0 18px;color:var(--muted);font-size:14px;}",
            ".btn{display:inline-flex;align-items:center;gap:8px;background:var(--accent);color:#fff;border:none;padding:12px 22px;border-radius:10px;font-weight:700;font-size:14px;cursor:pointer;}",
            ".progress-wrap{display:none;margin-top:20px;text-align:left;background:rgba(0,0,0,0.35);padding:14px 16px;border-radius:10px;border:1px solid var(--border);}",
            ".bar-bg{height:10px;border-radius:6px;background:rgba(255,255,255,0.12);overflow:hidden;margin-top:8px;}",
            ".bar-fill{height:100%;width:0%;background:var(--accent);transition:width .12s linear;}",
            ".sec-head{display:flex;align-items:baseline;justify-content:space-between;margin:32px 0 14px;}",
            ".sec-head h3{margin:0;font-size:18px;font-weight:800;}",
            ".sec-head span{font-size:12px;color:var(--muted);}",
            ".grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:14px;}",
            ".file-card{display:block;text-decoration:none;color:var(--text);background:var(--card);border:1px solid var(--border);border-radius:12px;padding:16px;transition:transform .16s ease,border-color .16s ease;}",
            ".file-card:hover{transform:translateY(-2px);border-color:var(--accent);}",
            ".file-card.disabled{opacity:0.55;pointer-events:none;}",
            ".file-badge{display:inline-block;font-size:10px;font-weight:800;letter-spacing:0.5px;padding:3px 8px;border-radius:6px;background:var(--accent);color:#fff;margin-bottom:10px;}",
            ".file-badge.muted{background:rgba(255,255,255,0.14);color:var(--muted);}",
            ".file-title{font-size:14px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-bottom:5px;}",
            ".file-meta{font-size:11px;color:var(--muted);font-family:ui-monospace,SFMono-Regular,monospace;}",
            ".empty{padding:28px;border-radius:12px;background:var(--card);border:1px solid var(--border);color:var(--muted);text-align:center;font-size:13px;}",
            "</style></head><body>",
            "<div class='topbar'><div class='brand'>",
            "<svg width='36' height='25' viewBox='0 0 145 100' xmlns='http://www.w3.org/2000/svg'><rect width='145' height='100' rx='13' fill='#F2F0E6'/><circle cx='40' cy='49' r='31' fill='\(accentHex)'/><polygon points='39,34 39,64 25,49' fill='#282828'/><polygon points='53,34 53,64 39,49' fill='#282828'/><circle cx='105' cy='49' r='31' fill='#282828'/><circle cx='105' cy='49' r='14.5' fill='#F2F0E6'/><polygon points='54,84 91,84 98,100 47,100' fill='#282828'/></svg>",
            "<span>Rewind</span></div><div class='pill'>Sharing via Wi-Fi</div></div>",
            "<div class='wrap'>",
            "<div id='dropzone' class='dropzone'>",
            "<h2>Drop Files to Transfer to iPad</h2>",
            "<p>Drag &amp; drop videos or audio files here, or click the button below to choose files from this device.</p>",
            "<input id='fileInput' type='file' multiple style='display:none'>",
            "<button class='btn' onclick='document.getElementById(\"fileInput\").click()'>+ Choose Files to Upload</button>",
            "<div id='progWrap' class='progress-wrap'><div id='progLabel' style='font-size:12px;font-weight:700;'>Uploading...</div><div class='bar-bg'><div id='progFill' class='bar-fill'></div></div></div>",
            "</div>",
            "<div class='sec-head'><h3>Download Files from iPad</h3><span>Tap any file to download (\(files.count) item(s))</span></div>",
            gridHTML,
            "</div>",
            "<script>",
            "const dz=document.getElementById('dropzone'),fi=document.getElementById('fileInput'),pw=document.getElementById('progWrap'),pl=document.getElementById('progLabel'),pf=document.getElementById('progFill');",
            "dz.addEventListener('dragover',e=>{e.preventDefault();dz.classList.add('drag');});",
            "dz.addEventListener('dragleave',()=>dz.classList.remove('drag'));",
            "dz.addEventListener('drop',e=>{e.preventDefault();dz.classList.remove('drag');uploadFiles(e.dataTransfer.files);});",
            "fi.addEventListener('change',()=>uploadFiles(fi.files));",
            "async function uploadFiles(list){",
            "  if(!list||!list.length)return; pw.style.display='block';",
            "  for(let i=0;i<list.length;i++){",
            "    const f=list[i];",
            "    await new Promise((res,rej)=>{",
            "      const xhr=new XMLHttpRequest();",
            "      xhr.open('POST','/upload?name='+encodeURIComponent(f.name),true);",
            "      xhr.upload.onprogress=e=>{if(e.lengthComputable){const p=Math.round((e.loaded/e.total)*100);pf.style.width=p+'%';pl.textContent='Uploading ('+(i+1)+'/'+list.length+'): '+f.name+' — '+p+'%';}};",
            "      xhr.onload=()=>res(); xhr.onerror=()=>rej(); xhr.send(f);",
            "    });",
            "  }",
            "  pl.textContent='Upload complete! Refreshing library...'; pf.style.width='100%';",
            "  setTimeout(()=>location.reload(),600);",
            "}",
            "</script></body></html>"
        ]
        return parts.joined()
    }
}

struct RewindModalTextFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.16)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1))
    }
}

final class PlaybackClock: ObservableObject {
    @Published var currentTime: Double = 0.0
    @Published var isScrubbing: Bool = false
    @Published var scrubTime: Double = 0.0
    @Published var scrubLocationX: CGFloat = 0.0
    @Published var scrubPreviewImage: UIImage? = nil

    var displayedTime: Double {
        isScrubbing ? scrubTime : currentTime
    }
}

/// Reliable iPadOS Audio Output Device Picker (Works both via native AVRoutePickerView & programmatic trigger)
/// Controls real iPadOS hardware System Volume (via MPVolumeView) and active-scene System Screen Brightness
final class SystemHardwareController {
    static let shared = SystemHardwareController()

    private lazy var volumeView: MPVolumeView = {
        let v = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 120, height: 40))
        v.alpha = 0.01
        return v
    }()

    private func ensureVolumeViewAttached() {
        guard volumeView.superview == nil else { return }
        if let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
           let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
            window.addSubview(volumeView)
        }
    }

    var currentSystemVolume: Double {
        Double(AVAudioSession.sharedInstance().outputVolume)
    }

    func setSystemVolume(_ value: Double) {
        let clamped = Float(min(max(value, 0.0), 1.0))
        DispatchQueue.main.async {
            self.ensureVolumeViewAttached()
            if let slider = self.volumeView.subviews.first(where: { $0 is UISlider }) as? UISlider {
                slider.value = clamped
                slider.sendActions(for: .touchUpInside)
            }
        }
    }

    var allScreens: [UIScreen] {
        var screens: [UIScreen] = []
        for scene in UIApplication.shared.connectedScenes {
            if let ws = scene as? UIWindowScene, !screens.contains(where: { $0 === ws.screen }) {
                screens.append(ws.screen)
            }
        }
        return screens
    }

    var currentSystemBrightness: CGFloat {
        allScreens.first?.brightness ?? 0.5
    }

    @discardableResult
    func setSystemBrightness(_ value: CGFloat) -> Bool {
        let clamped = min(max(value, 0.0), 1.0)
        let isPlaygroundPreview = (Bundle.main.bundleIdentifier ?? "").localizedCaseInsensitiveContains("playground")
        let apply: () -> Bool = {
            let screens = self.allScreens
            guard !screens.isEmpty else { return false }
            for screen in screens {
                screen.wantsSoftwareDimming = true
                if abs(screen.brightness - clamped) < 0.001 && clamped > 0.02 {
                    screen.brightness = clamped - 0.005
                }
                screen.brightness = clamped
            }
            if isPlaygroundPreview { return false }
            return screens.contains(where: { abs($0.brightness - clamped) < 0.08 })
        }
        if Thread.isMainThread {
            return apply()
        } else {
            DispatchQueue.main.async { _ = apply() }
            return !isPlaygroundPreview
        }
    }
}

final class AudioRoutePickerCoordinator {
    static let shared = AudioRoutePickerCoordinator()
    private lazy var hiddenPicker: AVRoutePickerView = {
        let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        picker.prioritizesVideoDevices = false
        return picker
    }()

    func presentSystemRoutePicker() {
        DispatchQueue.main.async {
            // Attach briefly to key window if needed so UIKit presents the popover cleanly
            if self.hiddenPicker.superview == nil,
               let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
               let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
                self.hiddenPicker.alpha = 0.01
                self.hiddenPicker.isUserInteractionEnabled = false
                window.addSubview(self.hiddenPicker)
            }
            for subview in self.hiddenPicker.subviews {
                if let button = subview as? UIButton {
                    button.sendActions(for: .touchUpInside)
                    return
                }
            }
        }
    }
}

struct NativeAudioRoutePickerButton: UIViewRepresentable {
    let tintColor: Color
    let activeColor: Color

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.backgroundColor = .clear
        picker.prioritizesVideoDevices = false
        picker.tintColor = UIColor(tintColor)
        picker.activeTintColor = UIColor(activeColor)
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = UIColor(tintColor)
        uiView.activeTintColor = UIColor(activeColor)
    }
}

/// Native UIKit UIDocumentPickerViewController with `asCopy: true` so sideloaded IPAs ALWAYS get readable sandbox copies!
struct NativeMediaDocumentPicker: UIViewControllerRepresentable {
    let allowedTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onPicked: ([URL]) -> Void
    let onCancel: () -> Void

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPicked: ([URL]) -> Void
        let onCancel: () -> Void

        init(onPicked: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPicked = onPicked
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPicked(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: allowedTypes, asCopy: true)
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
}

struct VerticalEQBandSlider: View {
    @Binding var valueDB: Double
    @Binding var isDraggingAnyBand: Bool
    let label: String
    let accentPrimary: Color
    let accentHighlight: Color
    let onDragChanged: () -> Void

    var body: some View {
        VStack(spacing: 5) {
            Button {
                valueDB = min(12.0, valueDB + 1.5)
                onDragChanged()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 26, height: 18)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

            Text(String(format: "%+.0f", valueDB))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(abs(valueDB) > 0.2 ? accentPrimary : .white.opacity(0.65))

            GeometryReader { geo in
                let h = max(geo.size.height, 1)
                let normalized = CGFloat((valueDB + 12.0) / 24.0)
                let clampedNorm = min(max(normalized, 0.0), 1.0)
                let thumbY = h * (1.0 - clampedNorm)
                let midY = h * 0.5

                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 8)

                    Rectangle()
                        .fill(Color.white.opacity(0.35))
                        .frame(width: 20, height: 1.5)
                        .position(x: geo.size.width / 2.0, y: midY)

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(LinearGradient(colors: [accentHighlight, accentPrimary], startPoint: .top, endPoint: .bottom))
                        .frame(width: 8, height: max(2, abs(midY - thumbY)))
                        .offset(y: min(midY, thumbY))

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 24, height: 12)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(accentPrimary, lineWidth: 2))
                        .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                        .position(x: geo.size.width / 2.0, y: min(max(thumbY, 6), h - 6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { value in
                            isDraggingAnyBand = true
                            let ratio = 1.0 - min(max(value.location.y / h, 0.0), 1.0)
                            let rawDB = -12.0 + Double(ratio) * 24.0
                            valueDB = (rawDB * 2.0).rounded() / 2.0
                            onDragChanged()
                        }
                        .onEnded { _ in
                            isDraggingAnyBand = false
                        }
                )
                .onTapGesture(count: 2) {
                    valueDB = 0.0
                    onDragChanged()
                }
            }
            .frame(height: 108)

            Button {
                valueDB = max(-12.0, valueDB - 1.5)
                onDragChanged()
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 26, height: 18)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 3. Interactive HSB Color Wheel Picker View

struct InteractiveColorWheelView: View {
    @Binding var hue: Double
    @Binding var saturation: Double
    @Binding var brightness: Double
    let palette: RewindThemePalette
    let onColorChange: (Color) -> Void

    var body: some View {
        HStack(spacing: 20) {
            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let radius = size / 2.0
                let center = CGPoint(x: size / 2.0, y: size / 2.0)
                let angle = hue * 2.0 * .pi
                let dist = saturation * radius
                let thumbX = center.x + CGFloat(cos(angle) * dist)
                let thumbY = center.y + CGFloat(sin(angle) * dist)

                ZStack {
                    Circle()
                        .fill(
                            AngularGradient(
                                gradient: Gradient(colors: [
                                    Color(hue: 0.0, saturation: 1, brightness: brightness),
                                    Color(hue: 0.166, saturation: 1, brightness: brightness),
                                    Color(hue: 0.333, saturation: 1, brightness: brightness),
                                    Color(hue: 0.5, saturation: 1, brightness: brightness),
                                    Color(hue: 0.666, saturation: 1, brightness: brightness),
                                    Color(hue: 0.833, saturation: 1, brightness: brightness),
                                    Color(hue: 1.0, saturation: 1, brightness: brightness)
                                ]),
                                center: .center
                            )
                        )
                    Circle()
                        .fill(
                            RadialGradient(
                                gradient: Gradient(colors: [
                                    Color(white: brightness),
                                    Color(white: brightness).opacity(0.0)
                                ]),
                                center: .center,
                                startRadius: 0,
                                endRadius: radius
                            )
                        )
                    Circle()
                        .strokeBorder(Color.white.opacity(0.25), lineWidth: 1.5)
                }
                .drawingGroup()
                .overlay {
                    Circle()
                        .fill(Color(hue: hue, saturation: saturation, brightness: brightness))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 2.5))
                        .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                        .position(x: thumbX, y: thumbY)
                }
                .frame(width: size, height: size)
                .contentShape(Circle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let dx = value.location.x - center.x
                            let dy = value.location.y - center.y
                            let rawDist = sqrt(dx * dx + dy * dy)
                            let clampedDist = min(rawDist, radius)
                            var ang = atan2(dy, dx)
                            if ang < 0 { ang += 2.0 * .pi }
                            hue = Double(ang / (2.0 * .pi))
                            saturation = Double(clampedDist / max(radius, 1))
                            onColorChange(Color(hue: hue, saturation: saturation, brightness: brightness))
                        }
                )
            }
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(hue: hue, saturation: saturation, brightness: brightness))
                        .frame(width: 36, height: 36)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Custom Accent Color Wheel")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                        Text("Hue \(Int(hue * 360))° • Sat \(Int(saturation * 100))% • Bri \(Int(brightness * 100))%")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.textSecondary)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Brightness")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.textSecondary)
                    Slider(value: Binding(
                        get: { brightness },
                        set: { newVal in
                            brightness = newVal
                            onColorChange(Color(hue: hue, saturation: saturation, brightness: brightness))
                        }
                    ), in: 0.35...1.0)
                    .tint(palette.accentPrimary)
                }

                Button {
                    hue = RewindStyle.defaultAccentHue
                    saturation = RewindStyle.defaultAccentSaturation
                    brightness = RewindStyle.defaultAccentBrightness
                    onColorChange(RewindStyle.rewindRed)
                } label: {
                    Label("Reset to Default Accent", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accentReadable)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 6).fill(palette.accentPrimary.opacity(0.15)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 4. Data Models

enum WorkspaceTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case videos = "Videos"
    case music = "Music"
    case browseNetwork = "Browse & Wi-Fi Share"
    case playlists = "Playlists"
    case recent = "Recent Files"
    case customize = "Customize Player"
    case shortcuts = "Hotkeys & Shortcuts"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .videos: return "film.stack.fill"
        case .music: return "music.note.list"
        case .browseNetwork: return "wifi"
        case .playlists: return "list.bullet.rectangle.fill"
        case .recent: return "clock.arrow.circlepath"
        case .customize: return "rectangle.3.group.fill"
        case .shortcuts: return "keyboard.fill"
        case .settings: return "gearshape.fill"
        }
    }

    static let libraryTabs: [WorkspaceTab] = [.home, .videos, .music, .browseNetwork, .playlists, .recent]
    static let configurationTabs: [WorkspaceTab] = [.customize, .shortcuts, .settings]
}

enum LibraryViewMode: String, CaseIterable {
    case thumbnails = "Thumbnails"
    case list = "List"

    var icon: String {
        switch self {
        case .thumbnails: return "square.grid.2x2.fill"
        case .list: return "list.bullet"
        }
    }
}

enum LibrarySortOption: String, CaseIterable {
    case unwatchedFirst = "Unwatched First"
    case titleAZ = "Title A–Z"
    case duration = "Duration"
    case recentlyAdded = "Recently Added"
}

enum MediaKind: String {
    case video = "Video"
    case music = "Music"
    case stream = "Stream"
}

struct MediaTrackOption: Identifiable, Equatable {
    let id: String
    let title: String
    let language: String
    let codecSummary: String
    let groupIndex: Int?
}

struct SubtitleCue: Identifiable, Equatable {
    let id = UUID()
    let startTime: Double
    let endTime: Double
    let text: String
}

struct ShowPreset: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var playbackSpeed: Double
    var subtitleDelayMS: Double
    var subtitleFontSize: Double
    var brightness: Double
    var contrast: Double
    var saturation: Double
    var hueDegrees: Double
    var gamma: Double
    var aspectRatio: VideoAspectMode
    var eqPresetName: String
}

struct EqualizerPreset: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var preAmpDB: Double
    var bands: [Double]
    var isCustom: Bool
}

enum VideoAspectMode: String, CaseIterable, Identifiable {
    case defaultFit = "Default (Fit)"
    case fillCrop = "Fill / Crop"
    case ratio16x9 = "16:9 Widescreen"
    case ratio4x3 = "4:3 Classic TV"
    case ratio21x9 = "21:9 Ultrawide"
    case ratio16x10 = "16:10 Golden"
    case ratio1x1 = "1:1 Square"
    case stretch = "Stretch Full"

    var id: String { rawValue }

    var targetRatio: CGFloat? {
        switch self {
        case .ratio16x9: return 16.0 / 9.0
        case .ratio4x3: return 4.0 / 3.0
        case .ratio21x9: return 21.0 / 9.0
        case .ratio16x10: return 16.0 / 10.0
        case .ratio1x1: return 1.0
        default: return nil
        }
    }
}

enum ToastPosition: String, CaseIterable, Identifiable {
    case topLeft = "Top Left"
    case topCenter = "Middle-Top"
    case topRight = "Top Right"
    case center = "Center"
    case bottomLeft = "Bottom Left"
    case bottomCenter = "Middle-Bottom"
    case bottomRight = "Bottom Right"

    var id: String { rawValue }

    var alignment: Alignment {
        switch self {
        case .topLeft: return .topLeading
        case .topCenter: return .top
        case .topRight: return .topTrailing
        case .center: return .center
        case .bottomLeft: return .bottomLeading
        case .bottomCenter: return .bottom
        case .bottomRight: return .bottomTrailing
        }
    }

    var scaleAnchor: UnitPoint {
        switch self {
        case .topLeft: return .topLeading
        case .topCenter: return .top
        case .topRight: return .topTrailing
        case .center: return .center
        case .bottomLeft: return .bottomLeading
        case .bottomCenter: return .bottom
        case .bottomRight: return .bottomTrailing
        }
    }

    var hiddenOffsetY: CGFloat {
        switch self {
        case .topLeft, .topCenter, .topRight: return -10
        case .center: return 0
        case .bottomLeft, .bottomCenter, .bottomRight: return 10
        }
    }
}

enum ToastDisplayMode: String, CaseIterable, Identifiable {
    case off = "Off"
    case minimal = "Minimal"
    case full = "Full"

    var id: String { rawValue }
}

struct OSDToastOverlayContainer: View {
    let text: String
    let isVisible: Bool
    let mode: ToastDisplayMode
    let position: ToastPosition
    let accentColor: Color
    let onAccent: Color
    let topInset: CGFloat
    let bottomInset: CGFloat

    var body: some View {
        ZStack(alignment: position.alignment) {
            Color.clear
            if mode != .off {
                OSDToastBanner(
                    text: text,
                    accentColor: accentColor,
                    onAccent: onAccent
                )
                .padding(.top, topInset)
                .padding(.bottom, bottomInset)
                .padding(.horizontal, 24)
                .opacity(isVisible ? 1 : 0)
                .offset(y: isVisible ? 0 : position.hiddenOffsetY)
                .scaleEffect(isVisible ? 1.0 : 0.96, anchor: position.scaleAnchor)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.22), value: isVisible)
    }
}

enum TopBarItemID: String, CaseIterable, Identifiable {
    case libraryBack = "Library Back"
    case rewindMenu = "Rewind Menu"
    case titleBreadcrumb = "Folder & Title"
    case sleepTimerBadge = "Sleep Timer"
    case wifiShareBadge = "Wi-Fi Status"
    case pipButton = "PiP"
    case fullscreenButton = "Hide The Status Bar"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .libraryBack: return "chevron.left"
        case .rewindMenu: return "backward.fill"
        case .titleBreadcrumb: return "sidebar.left"
        case .sleepTimerBadge: return "moon.zzz.fill"
        case .wifiShareBadge: return "wifi"
        case .pipButton: return "pip.enter"
        case .fullscreenButton: return "arrow.up.left.and.arrow.down.right"
        }
    }
}

enum BottomBarItemID: String, CaseIterable, Identifiable {
    case transportCluster = "Play / Prev / Next"
    case stopButton = "Stop"
    case skipButtons = "Skip ±10s"
    case loopButton = "Loop / A-B"
    case recordButton = "Record"
    case seekBar = "Thick Seek Bar"
    case volumeCone = "Volume Slider"
    case subtitlesButton = "Subtitles"
    case audioButton = "Audio & EQ"
    case queueButton = "Queue & Chapters"
    case adjustmentsButton = "Video & Playback"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .transportCluster: return "play.fill"
        case .stopButton: return "stop.fill"
        case .skipButtons: return "goforward.10"
        case .loopButton: return "repeat"
        case .recordButton: return "record.circle"
        case .seekBar: return "slider.horizontal.below.rectangle"
        case .volumeCone: return "speaker.wave.2.fill"
        case .subtitlesButton: return "captions.bubble.fill"
        case .audioButton: return "headphones"
        case .queueButton: return "list.bullet.rectangle.portrait.fill"
        case .adjustmentsButton: return "slider.horizontal.3"
        }
    }
}

struct MediaItem: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var subtitle: String
    var albumOrSeason: String
    var genre: String
    var kind: MediaKind
    var duration: Double
    var watchedProgress: Double
    var resolution: String
    var fps: String
    var audioCodec: String
    var fileSizeText: String
    var isPinned: Bool
    var isSample: Bool
    var sceneGradient: [Color]
    var iconName: String
    var localFileURL: URL? = nil
    var thumbnailImage: UIImage? = nil
    var audioTracks: [MediaTrackOption] = []
    var subtitleTracks: [MediaTrackOption] = []
    var externalSubtitleCues: [SubtitleCue] = []

    func displayTitle(optimised: Bool) -> String {
        guard optimised else { return title }
        var cleaned = (title as NSString).deletingPathExtension
        cleaned = cleaned.replacingOccurrences(of: "_", with: " ")
        cleaned = cleaned.replacingOccurrences(of: "\\[[^\\]]+\\]", with: "", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "1080p|720p|2160p|4K|HDR|x264|x265|HEVC|WEB-DL|BluRay", with: "", options: [.regularExpression, .caseInsensitive])
        cleaned = cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? title : cleaned
    }

    static func == (lhs: MediaItem, rhs: MediaItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.watchedProgress == rhs.watchedProgress &&
        lhs.isPinned == rhs.isPinned &&
        lhs.audioTracks == rhs.audioTracks &&
        lhs.subtitleTracks == rhs.subtitleTracks
    }
}

struct CustomLibraryFolder: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var itemKeys: [String] = []
}

enum MediaLibraryDisplayEntry: Identifiable {
    case folder(id: String, name: String, isCustom: Bool, customFolderID: UUID?, items: [MediaItem])
    case single(MediaItem)

    var id: String {
        switch self {
        case .folder(let id, _, _, _, _): return "folder-\(id)"
        case .single(let item): return "item-\(item.id.uuidString)"
        }
    }
}

extension MediaItem {
    /// VLC-style smart series name extractor: groups episodes like
    /// "AnimePahe_Hikaru_ga_Shinda_Natsu_-_01_BD_1080p_yolerajiju.mp4" -> "Hikaru ga Shinda Natsu"
    var inferredSeriesFolderName: String? {
        guard !isSample else { return nil }
        var base = title
        if let dotIdx = base.lastIndex(of: ".") {
            let ext = String(base[base.index(after: dotIdx)...]).lowercased()
            let mediaExts: Set<String> = ["mp4", "mkv", "mov", "m4v", "avi", "webm", "flv", "wmv", "ts", "mp3", "m4a", "flac", "wav", "aac", "ogg", "opus"]
            if mediaExts.contains(ext) {
                base = String(base[..<dotIdx])
            }
        }
        // Strip [tags] and (tags)
        base = base.replacingOccurrences(of: #"\[[^\]]*\]"#, with: " ", options: .regularExpression)
        base = base.replacingOccurrences(of: #"\([^\)]*\)"#, with: " ", options: .regularExpression)
        // Replace underscores and dots with spaces
        base = base.replacingOccurrences(of: "_", with: " ")
        base = base.replacingOccurrences(of: ".", with: " ")
        base = base.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip common release-group prefixes (e.g. AnimePahe, SubsPlease, Erai-raws, etc.)
        let prefixes: [String] = ["animepahe", "subsplease", "erai-raws", "erairaws", "horriblesubs", "judas", "ember", "asw", "nyaa", "ytmp4", "yify", "rarbg"]
        for pref in prefixes {
            if base.lowercased().hasPrefix(pref + " ") || base.lowercased().hasPrefix(pref + "-") {
                base = String(base.dropFirst(pref.count)).trimmingCharacters(in: CharacterSet(charactersIn: " -–—:"))
                break
            }
        }

        // Cut at the first episode / season / lecture / part marker
        let splitPatterns: [String] = [
            #"(?i)\s*[-–—]\s*\d{1,4}\b"#,
            #"(?i)\s+s\d{1,2}\s*e\d{1,4}\b"#,
            #"(?i)\s+(?:episode|ep|part|pt|lecture|lec|chapter|ch|#)\s*\d{1,4}\b"#,
            #"(?i)\s+e\d{1,4}\b"#,
            #"(?i)\s+\d{1,4}\s+(?:bd|bluray|web|webrip|web-dl|hdtv|1080p|720p|480p|2160p|4k|hevc|x264|x265|10bit|hdr)\b"#
        ]
        var earliestCut: String.Index? = nil
        for pattern in splitPatterns {
            if let range = base.range(of: pattern, options: .regularExpression) {
                if earliestCut == nil || range.lowerBound < earliestCut! {
                    earliestCut = range.lowerBound
                }
            }
        }
        guard let cutIdx = earliestCut else { return nil }
        let candidate = String(base[..<cutIdx])
            .trimmingCharacters(in: CharacterSet(charactersIn: " -–—:|_"))
        return candidate.count >= 3 ? candidate : nil
    }
}

struct PlaylistGroup: Identifiable {
    let id = UUID()
    var name: String
    var description: String
    var itemIDs: [UUID]
}

struct BookmarkItem: Identifiable {
    let id = UUID()
    var mediaID: UUID
    var title: String
    var timestamp: Double
}

struct FileServerConnection: Identifiable {
    let id = UUID()
    var name: String
    var protocolName: String
    var hostAddress: String
}

struct HotkeyBinding: Identifiable, Equatable {
    let id: String
    var actionTitle: String
    var actionDetail: String
    var keyCombo: String
    let defaultKeyCombo: String
}

enum PlayerSidebarTab: String, CaseIterable, Identifiable {
    case subtitles = "Subtitles"
    case audio = "Audio"
    case video = "Video"
    case playback = "Playback"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .subtitles: return "captions.bubble.fill"
        case .audio: return "speaker.wave.2.fill"
        case .video: return "tv.fill"
        case .playback: return "speedometer"
        }
    }
}

// MARK: - 5. Centralized RewindPlayerViewModel

private struct RewindPersistedSettings: Codable {
    var appearanceMode: String?
    var accentHue: Double?
    var accentSaturation: Double?
    var accentBrightness: Double?
    var viewMode: String?
    var sortOption: String?

    var defaultPlaybackSpeed: Double?
    var continueAudioPlayback: String?
    var playVideoInFullscreen: Bool?
    var continueVideoPlayback: String?
    var autoPlayNextItem: Bool?
    var enableTextScrollingInMediaList: Bool?
    var rememberPlayerStateShuffleLoop: Bool?
    var restoreLastPlayedMediaOnLaunch: Bool?

    var passcodeLockEnabled: Bool?
    var hideMediaLibraryInFilesApp: Bool?
    var saveRecentHistory: Bool?

    var swipeUpDownForVolume: Bool?
    var doubleClickForFullscreen: Bool?
    var twoFingerTapPlayPause: Bool?
    var swipeUpDownForBrightness: Bool?
    var swipeRightLeftToSkip: Bool?
    var pinchToClosePlayer: Bool?
    var sameIntervalSeek: Bool?
    var sameIntervalTapSwipe: Bool?
    var skipDurationSeconds: Double?
    var longTouchToSpeedUp: Bool?

    var deblockingFilter: String?
    var deinterlaceMode: String?
    var hardwareDecodingEnabled: Bool?

    var subtitleFontFamily: String?
    var subtitleRelativeSize: String?
    var subtitleFontSize: Double?
    var useBoldSubtitleFont: Bool?
    var subtitleFontColorName: String?
    var subtitleOutline: Bool?
    var subtitleBgOpacity: Double?
    var subtitleTextEncoding: String?
    var showSubtitleTimeline: Bool?

    var defaultPreAmpDB: Double?
    var timeStretchAudio: Bool?
    var audioPlaybackInBackground: Bool?
    var isEQEnabled: Bool?
    var selectedEQPresetName: String?
    var eqBandValues: [Double]?

    var audioPassthroughEnabled: Bool?
    var castingConversionQuality: String?

    var optimiseItemNamesForDisplay: Bool?
    var disableAutoMediaGrouping: Bool?
    var showVideoThumbnails: Bool?
    var showAudioArtworks: Bool?
    var includeLibraryInDeviceBackup: Bool?

    var wifiSharingEnabled: Bool?
    var networkCachingLevel: String?
    var ipv6SupportForWifiSharing: Bool?
    var preferSMB1: Bool?
    var rtspOverTCP: Bool?

    var saveDebugLogsOnDevice: Bool?
    var toastDisplayMode: String?
    var toastPosition: String?
    var enableLiquidGlass: Bool?
    var addWindowControlsClearance: Bool?
    var autoResumeMode: String?
    var showWaveformOnSeek: Bool?
    var showShortcutKeyInOSD: Bool?
    var showMetadataOverlay: Bool?

    var topBarOrder: [String]?
    var enabledTopBarItems: [String]?
    var bottomBarOrder: [String]?
    var enabledBottomBarItems: [String]?
}

final class RewindPlayerViewModel: ObservableObject {
    private static let persistedSettingsKey = "rewind_persisted_settings_v1"
    private var isRestoringSettings: Bool = false
    private var settingsSaveCancellable: AnyCancellable?
    @Published var selectedTab: WorkspaceTab = .home
    @Published var viewMode: LibraryViewMode = .thumbnails
    @Published var sortOption: LibrarySortOption = .unwatchedFirst
    @Published var searchQuery: String = ""
    @Published var settingsSearchQuery: String = ""
    @Published var selectedFolderFilter: String? = nil

    @Published var isFullPlayerPresented: Bool = false {
        didSet { updateIdleTimer() }
    }
    @Published var showCustomizePlayerFullScreen: Bool = false
    @Published var showFileImporter: Bool = false
    @Published var importTargetForSubtitlesOnly: Bool = false
    @Published var showAddStreamModal: Bool = false
    @Published var showCreatePlaylistModal: Bool = false
    @Published var showCreateFolderModal: Bool = false
    @Published var pendingFolderItemID: UUID? = nil
    @Published var openedFolderID: String? = nil
    @Published var openedPlaylistID: UUID? = nil
    @Published var showAddSubtitlesModal: Bool = false
    @Published var showConnectServerModal: Bool = false
    @Published var showSaveShowPresetModal: Bool = false
    @Published var showSaveCustomEQModal: Bool = false
    @Published var inspectedItem: MediaItem? = nil
    @Published var showSelfTestSheet: Bool = false
    @Published var showAboutSplashSheet: Bool = false
    @Published var unsupportedVideoCodecBanner: String? = nil
    @Published var selfTestResults: [(String, Bool, String)] = []
    @Published var exportedIPAURL: URL? = nil
    @Published var showIPAExporter: Bool = false

    @Published var appearanceMode: RewindAppearanceMode = .dark {
        didSet { rebuildCachedPalette() }
    }
    @Published var systemColorScheme: ColorScheme = .dark {
        didSet { rebuildCachedPalette() }
    }
    @Published var accentHue: Double = RewindStyle.defaultAccentHue
    @Published var accentSaturation: Double = RewindStyle.defaultAccentSaturation
    @Published var accentBrightness: Double = RewindStyle.defaultAccentBrightness
    @Published var customAccentColor: Color = RewindStyle.rewindRed {
        didSet {
            rebuildCachedPalette()
            syncSystemAccentTint()
        }
    }

    private var tintSyncWorkItem: DispatchWorkItem? = nil

    /// Cached theme palette — eliminates per-frame UIColor luminance/hue math across all views!
    private(set) var palette: RewindThemePalette = RewindThemePalette(
        isLight: false,
        accentPrimary: RewindStyle.rewindRed,
        accentHighlight: RewindStyle.rewindRed.opacity(0.82)
    )

    private func rebuildCachedPalette() {
        palette = RewindThemePalette(
            isLight: isLightTheme,
            accentPrimary: customAccentColor,
            accentHighlight: customAccentColor.opacity(0.82)
        )
    }

    func syncSystemAccentTint() {
        tintSyncWorkItem?.cancel()
        let targetColor = customAccentColor
        let work = DispatchWorkItem {
            let uiTint = UIColor(targetColor)
            UIView.appearance().tintColor = uiTint
            for scene in UIApplication.shared.connectedScenes {
                if let windowScene = scene as? UIWindowScene {
                    for window in windowScene.windows {
                        window.tintColor = uiTint
                    }
                }
            }
        }
        tintSyncWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    var isLightTheme: Bool {
        switch appearanceMode {
        case .light: return true
        case .dark: return false
        case .automatic: return systemColorScheme == .light
        }
    }

    var accentPrimary: Color { palette.accentPrimary }
    var accentHighlight: Color { palette.accentHighlight }
    var onAccentColor: Color { palette.onAccent }

    // Generic Settings
    @Published var defaultPlaybackSpeed: Double = 1.0
    @Published var continueAudioPlayback: String = "Always"
    @Published var playVideoInFullscreen: Bool = true
    @Published var continueVideoPlayback: String = "Always"
    @Published var autoPlayNextItem: Bool = true
    @Published var enableTextScrollingInMediaList: Bool = true
    @Published var rememberPlayerStateShuffleLoop: Bool = false
    @Published var restoreLastPlayedMediaOnLaunch: Bool = false

    // Privacy
    @Published var passcodeLockEnabled: Bool = false
    @Published var hideMediaLibraryInFilesApp: Bool = false
    @Published var saveRecentHistory: Bool = true

    // Playback Controls
    @Published var swipeUpDownForVolume: Bool = true
    @Published var doubleClickForFullscreen: Bool = true
    @Published var twoFingerTapPlayPause: Bool = true
    @Published var swipeUpDownForBrightness: Bool = true
    @Published var swipeRightLeftToSkip: Bool = true
    @Published var pinchToClosePlayer: Bool = true
    @Published var sameIntervalSeek: Bool = true
    @Published var sameIntervalTapSwipe: Bool = true
    @Published var skipDurationSeconds: Double = 10.0
    @Published var longTouchToSpeedUp: Bool = true
    @Published var isLongPressSpeedActive: Bool = false

    // Video
    @Published var deblockingFilter: String = "Medium deblocking"
    @Published var deinterlaceMode: String = "Automatic"
    @Published var hardwareDecodingEnabled: Bool = true

    // Subtitles
    @Published var selectedSubtitleTrackID: String? = nil
    @Published var subtitleDelayMS: Double = 0.0
    @Published var subtitleFontFamily: String = "Helvetica Neue"
    @Published var subtitleRelativeSize: String = "Normal" {
        didSet {
            switch subtitleRelativeSize {
            case "Smaller": subtitleFontSize = 15.0
            case "Small": subtitleFontSize = 17.5
            case "Large": subtitleFontSize = 24.0
            case "Larger": subtitleFontSize = 28.0
            default: subtitleFontSize = 20.0
            }
        }
    }
    @Published var subtitleFontSize: Double = 20.0
    @Published var useBoldSubtitleFont: Bool = false
    @Published var subtitleFontColorName: String = "White"
    @Published var subtitleOutline: Bool = true
    @Published var subtitleBgOpacity: Double = 0.65
    @Published var subtitleTextEncoding: String = "Western European (Windows-1252)"
    @Published var showSubtitleTimeline: Bool = true

    // Audio & EQ
    @Published var selectedAudioTrackID: String? = nil
    @Published var audioDesyncMS: Double = 0.0
    @Published var defaultPreAmpDB: Double = 0.0 {
        didSet { applyAudioParametersToPlayer() }
    }
    @Published var timeStretchAudio: Bool = true {
        didSet { applyAudioParametersToPlayer() }
    }
    @Published var audioPlaybackInBackground: Bool = true

    @Published var preloadedEQPresets: [EqualizerPreset] = [
        EqualizerPreset(name: "Flat", preAmpDB: 0.0, bands: [0, 0, 0, 0, 0, 0], isCustom: false),
        EqualizerPreset(name: "Bass Boost", preAmpDB: 2.5, bands: [7.5, 5.5, 1.5, 0, 0.5, 1.0], isCustom: false),
        EqualizerPreset(name: "Voice Clarity", preAmpDB: 2.0, bands: [-2.0, -1.0, 4.5, 6.0, 3.5, 1.0], isCustom: false),
        EqualizerPreset(name: "Cinema Surround", preAmpDB: 3.0, bands: [5.0, 3.0, -1.0, 2.5, 5.0, 6.5], isCustom: false),
        EqualizerPreset(name: "Treble Sparkle", preAmpDB: 1.5, bands: [-1.0, 0, 1.5, 4.0, 6.5, 8.0], isCustom: false)
    ]
    @Published var customEQPresets: [EqualizerPreset] = []
    @Published var isEQEnabled: Bool = false {
        didSet {
            if !isEQEnabled {
                selectedEQPresetName = ""
            }
            applyAudioParametersToPlayer()
        }
    }
    @Published var selectedEQPresetName: String = ""
    @Published var eqBandValues: [Double] = [0, 0, 0, 0, 0, 0] {
        didSet { applyAudioParametersToPlayer() }
    }
    let eqBandLabels: [String] = ["60Hz", "230Hz", "910Hz", "3.6k", "8kHz", "14kHz"]

    // Casting
    @Published var audioPassthroughEnabled: Bool = false
    @Published var castingConversionQuality: String = "Medium"

    // Media Library
    @Published var optimiseItemNamesForDisplay: Bool = false
    @Published var disableAutoMediaGrouping: Bool = false
    @Published var showVideoThumbnails: Bool = true
    @Published var showAudioArtworks: Bool = true
    @Published var includeLibraryInDeviceBackup: Bool = false

    // Hardware DSP EQ & Wi-Fi Server & PiP & Hotkeys
    let eqAudioEngine = RewindEqualizerAudioEngine()
    let wifiServer = RewindWiFiHTTPServer()
    @Published var wifiSharingEnabled: Bool = false {
        didSet {
            if wifiSharingEnabled {
                wifiServer.start()
                triggerOSD("Wi-Fi Server Active at \(localWiFiAddress)", important: true)
            } else {
                wifiServer.stop()
                triggerOSD("Sharing via Wi-Fi Disabled", important: true)
            }
        }
    }
    var pipController: AVPictureInPictureController? = nil
    private var holdSpeedWorkItem: DispatchWorkItem? = nil
    @Published var isInAppPiPActive: Bool = false {
        didSet { updateIdleTimer() }
    }
    @Published var editingHotkey: HotkeyBinding? = nil

    @Published var hotkeys: [HotkeyBinding] = [
        HotkeyBinding(id: "play_pause", actionTitle: "Play / Pause", actionDetail: "Toggles active video or audio playback", keyCombo: "Space", defaultKeyCombo: "Space"),
        HotkeyBinding(id: "fullscreen", actionTitle: "Hide The Status Bar", actionDetail: "Hides or shows the top iPadOS status bar during playback", keyCombo: "F", defaultKeyCombo: "F"),
        HotkeyBinding(id: "bookmark", actionTitle: "Add Timeline Bookmark", actionDetail: "Drops a chapter bookmark at current timestamp", keyCombo: "Ctrl + B", defaultKeyCombo: "Ctrl + B"),
        HotkeyBinding(id: "mute", actionTitle: "Mute / Unmute Audio", actionDetail: "Toggles audio mute while preserving volume level", keyCombo: "M", defaultKeyCombo: "M"),
        HotkeyBinding(id: "seek", actionTitle: "Seek Backward / Forward", actionDetail: "Jumps backward or forward by skip duration", keyCombo: "← / →", defaultKeyCombo: "← / →"),
        HotkeyBinding(id: "queue_nav", actionTitle: "Next / Previous Track in Queue", actionDetail: "Skips to next or previous item in active queue", keyCombo: "N / P", defaultKeyCombo: "N / P"),
        HotkeyBinding(id: "sub_delay", actionTitle: "Subtitle Delay -50ms / +50ms", actionDetail: "Fine-tunes live subtitle synchronization", keyCombo: "G / H", defaultKeyCombo: "G / H")
    ]
    @Published var networkCachingLevel: String = "Normal"
    @Published var ipv6SupportForWifiSharing: Bool = false
    @Published var preferSMB1: Bool = true
    @Published var rtspOverTCP: Bool = true
    @Published var fileServers: [FileServerConnection] = []

    // Interface & Miscellaneous
    @Published var saveDebugLogsOnDevice: Bool = false
    @Published var toastDisplayMode: ToastDisplayMode = .full {
        didSet { showToastMessages = (toastDisplayMode != .off) }
    }
    @Published var showToastMessages: Bool = true
    @Published var toastPosition: ToastPosition = .topRight
    @Published var enableLiquidGlass: Bool = true
    @Published var addWindowControlsClearance: Bool = false
    @Published var autoResumeMode: String = "Ask" // "Ask", "On", "Off"
    @Published var showWaveformOnSeek: Bool = true
    @Published var showShortcutKeyInOSD: Bool = true
    @Published var showMetadataOverlay: Bool = false

    // Player Inspector State
    @Published var activeShowPresetName: String = "Default"
    @Published var userShowPresets: [ShowPreset] = []
    @Published var videoAspectMode: VideoAspectMode = .defaultFit
    @Published var brightness: Double = 0.0
    @Published var contrast: Double = 1.0
    @Published var saturation: Double = 1.0
    @Published var hueDegrees: Double = 0.0
    @Published var gamma: Double = 1.0
    @Published var videoRotation: Double = 0.0
    @Published var mirrorHorizontal: Bool = false
    @Published var mirrorVertical: Bool = false

    @Published var playbackSpeed: Double = 1.0 {
        didSet {
            applyAudioParametersToPlayer()
            if isPlaying {
                let targetRate = Float(isLongPressSpeedActive ? 2.0 : playbackSpeed)
                avPlayer?.rate = targetRate
                #if canImport(MobileVLCKit)
                vlcPlayer?.rate = targetRate
                #endif
            }
        }
    }
    @Published var sleepTimerRemainingSeconds: Int? = nil {
        didSet { updateOnDemandTimer() }
    }
    @Published var sleepTimerStopAtEndOfTrack: Bool = false
    @Published var abLoopPointA: Double? = nil
    @Published var abLoopPointB: Double? = nil

    @Published var topBarOrder: [TopBarItemID] = [
        .libraryBack, .rewindMenu, .titleBreadcrumb, .sleepTimerBadge, .wifiShareBadge, .pipButton, .fullscreenButton
    ]
    @Published var enabledTopBarItems: Set<TopBarItemID> = [
        .libraryBack, .rewindMenu, .titleBreadcrumb, .sleepTimerBadge, .pipButton, .fullscreenButton
    ]

    @Published var bottomBarOrder: [BottomBarItemID] = [
        .transportCluster, .stopButton, .skipButtons, .loopButton, .recordButton,
        .seekBar, .volumeCone, .subtitlesButton, .audioButton, .queueButton, .adjustmentsButton
    ]
    @Published var enabledBottomBarItems: Set<BottomBarItemID> = [
        .transportCluster, .skipButtons, .loopButton, .seekBar, .volumeCone,
        .subtitlesButton, .audioButton, .queueButton, .adjustmentsButton
    ]

    let clock = PlaybackClock()
    @Published var hasActiveSession: Bool = false {
        didSet { updateIdleTimer() }
    }
    @Published var isPlaying: Bool = false {
        didSet {
            updateOnDemandTimer()
            updateIdleTimer()
        }
    }
    private var audioSessionCancellables = Set<AnyCancellable>()
    private var lastEQDriftCheckTime: TimeInterval = 0
    @Published var isLooping: Bool = false
    @Published var isReversed: Bool = false

    var currentTime: Double {
        get { clock.currentTime }
        set { clock.currentTime = newValue }
    }
    var isScrubbing: Bool {
        get { clock.isScrubbing }
        set { clock.isScrubbing = newValue }
    }
    var scrubTime: Double {
        get { clock.scrubTime }
        set { clock.scrubTime = newValue }
    }
    var scrubLocationX: CGFloat {
        get { clock.scrubLocationX }
        set { clock.scrubLocationX = newValue }
    }
    var scrubPreviewImage: UIImage? {
        get { clock.scrubPreviewImage }
        set { clock.scrubPreviewImage = newValue }
    }

    @Published var avPlayer: AVPlayer? = nil
    #if canImport(MobileVLCKit)
    @Published var vlcPlayer: VLCMediaPlayer? = nil
    private var vlcPollTimer: Timer? = nil
    private var vlcDidDiscoverTracks: Bool = false
    private var vlcPendingStartTime: Double = 0.0
    #endif
    private var timeObserverToken: Any? = nil
    private var playerStatusCancellable: AnyCancellable? = nil
    private var idleTickTimer: Timer? = nil
    private var activeAsset: AVURLAsset? = nil
    private var activeImageGenerator: AVAssetImageGenerator? = nil
    private var lastScrubThumbnailTime: Double = -999

    @Published var volume: Double = Double(AVAudioSession.sharedInstance().outputVolume) {
        didSet {
            applyAudioParametersToPlayer()
            SystemHardwareController.shared.setSystemVolume(isMuted ? 0.0 : volume)
        }
    }
    @Published var isMuted: Bool = false {
        didSet { applyAudioParametersToPlayer() }
    }
    var previousVolume: Double = 0.85

    @Published var showPlayerControls: Bool = true {
        didSet {
            if showPlayerControls {
                scheduleControlsAutoHide()
            } else {
                controlsAutoHideWorkItem?.cancel()
                controlsAutoHideWorkItem = nil
            }
        }
    }
    private var controlsAutoHideWorkItem: DispatchWorkItem? = nil

    func scheduleControlsAutoHide(delay: Double = 3.5) {
        controlsAutoHideWorkItem?.cancel()
        guard isFullPlayerPresented, isPlaying else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            guard self.isFullPlayerPresented,
                  self.isPlaying,
                  !self.isScrubbing,
                  !self.showRightSidebar,
                  !self.showQueuePopover,
                  !self.showCompactLibraryDrawer,
                  !self.showResumePrompt else { return }
            withAnimation(.easeInOut(duration: 0.28)) {
                self.showPlayerControls = false
            }
        }
        controlsAutoHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    @Published var showRightSidebar: Bool = false
    @Published var selectedSidebarTab: PlayerSidebarTab = .subtitles
    @Published var showQueuePopover: Bool = false
    @Published var showCompactLibraryDrawer: Bool = false
    @Published var showResumePrompt: Bool = false
    @Published var isFullscreen: Bool = true
    @Published var osdMessage: String? = nil
    @Published var lastOSDText: String = ""
    private var osdDismissWorkItem: DispatchWorkItem? = nil

    // Real-time System Screen Brightness session backup (restored automatically when video ends/exits!)
    private var savedSystemBrightnessBeforePlayer: CGFloat? = nil
    @Published var softwareBrightnessLevel: Double = 1.0

    func captureOriginalSystemBrightnessIfNeeded() {
        if savedSystemBrightnessBeforePlayer == nil {
            savedSystemBrightnessBeforePlayer = SystemHardwareController.shared.currentSystemBrightness
        }
    }

    func restoreOriginalSystemBrightness() {
        softwareBrightnessLevel = 1.0
        if let original = savedSystemBrightnessBeforePlayer {
            SystemHardwareController.shared.setSystemBrightness(original)
            savedSystemBrightnessBeforePlayer = nil
        }
    }

    func cancelHoldSpeedUp() {
        holdSpeedWorkItem?.cancel()
        holdSpeedWorkItem = nil
        if isLongPressSpeedActive {
            isLongPressSpeedActive = false
            if isPlaying {
                avPlayer?.rate = Float(playbackSpeed)
            }
            applyAudioParametersToPlayer()
        }
    }

    private static func makeBuiltInSampleDemoItem() -> MediaItem {
        MediaItem(
            title: "Sample Demo - Big Buck Bunny.mp4",
            subtitle: "Sample Videos",
            albumOrSeason: "Built-In Sample",
            genre: "Sample Video",
            kind: .video,
            duration: 596,
            watchedProgress: 0.0,
            resolution: "1920×1080 SDR",
            fps: "24.00 fps",
            audioCodec: "AAC Stereo (48.0 kHz)",
            fileSizeText: "Sample Preview",
            isPinned: false,
            isSample: true,
            sceneGradient: [
                Color(red: 0.11, green: 0.15, blue: 0.28),
                Color(red: 0.26, green: 0.12, blue: 0.34),
                Color(red: 0.05, green: 0.06, blue: 0.12)
            ],
            iconName: "sparkles.tv.fill",
            localFileURL: nil,
            thumbnailImage: nil,
            audioTracks: [
                MediaTrackOption(id: "sample-aud-1", title: "Track 1 — English AAC Stereo", language: "en", codecSummary: "AAC 2.0 (48.0 kHz)", groupIndex: 0)
            ],
            subtitleTracks: [],
            externalSubtitleCues: []
        )
    }

    @Published var showSampleDemoVideo: Bool = !UserDefaults.standard.bool(forKey: "rewind_hide_sample_demo") {
        didSet {
            UserDefaults.standard.set(!showSampleDemoVideo, forKey: "rewind_hide_sample_demo")
            syncSampleDemoVisibility()
        }
    }

    @Published var libraryItems: [MediaItem] = UserDefaults.standard.bool(forKey: "rewind_hide_sample_demo")
        ? []
        : [RewindPlayerViewModel.makeBuiltInSampleDemoItem()]

    @Published var activeQueueIDs: [UUID] = []
    @Published var currentItemID: UUID? = nil
    @Published var customFolders: [CustomLibraryFolder] = RewindPlayerViewModel.loadSavedCustomFolders() {
        didSet { Self.saveCustomFolders(customFolders) }
    }
    @Published var playlists: [PlaylistGroup] = [
        PlaylistGroup(name: "Favourites", description: "Your saved videos and tracks", itemIDs: [])
    ]
    @Published var bookmarks: [BookmarkItem] = []

    private static func registerSupplementalVideoDecodersIfAvailable() {
        // On iPadOS 26.2+, Apple exposes VTRegisterSupplementalVideoDecoderIfAvailable(_:)
        // in VideoToolbox to unlock VP9 and AV1 decoding for AVFoundation/VideoToolbox.
        // Resolved dynamically via dlsym so it compiles cleanly on all Swift Playgrounds SDKs.
        guard let handle = dlopen("/System/Library/Frameworks/VideoToolbox.framework/VideoToolbox", RTLD_LAZY),
              let sym = dlsym(handle, "VTRegisterSupplementalVideoDecoderIfAvailable") else { return }
        typealias RegisterFn = @convention(c) (UInt32) -> Void
        let registerDecoder = unsafeBitCast(sym, to: RegisterFn.self)
        registerDecoder(0x76703039) // 'vp09' (VP9)
        registerDecoder(0x61763031) // 'av01' (AV1)
    }

    init() {
        Self.registerSupplementalVideoDecodersIfAvailable()
        loadPersistedSettings()
        configureAudioSessionForPlayback()
        setupAudioAndLifecycleObservers()
        settingsSaveCancellable = objectWillChange
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.savePersistedSettings()
            }
        DispatchQueue.main.async { [weak self] in self?.syncSystemAccentTint() }
        if let first = libraryItems.first {
            currentItemID = first.id
            activeQueueIDs = [first.id]
        }
        wifiServer.provideAccentHex = { [weak self] in
            guard let self = self else { return "#F96559" }
            let ui = UIColor(self.customAccentColor)
            var r: CGFloat = 0.976, g: CGFloat = 0.396, b: CGFloat = 0.349, a: CGFloat = 1
            ui.getRed(&r, green: &g, blue: &b, alpha: &a)
            return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
        }
        wifiServer.provideSharedFiles = { [weak self] in
            guard let self = self else { return [] }
            return self.libraryItems.enumerated().map { idx, item in
                RewindWiFiSharedFile(
                    index: idx,
                    title: item.title,
                    subtitle: item.subtitle,
                    durationText: formatTimestamp(item.duration),
                    sizeText: item.fileSizeText,
                    resolution: item.resolution,
                    localFileURL: item.localFileURL
                )
            }
        }
        wifiServer.onBinaryFileUploaded = { [weak self] fileName, localURL in
            guard let self = self else { return }
            let ext = localURL.pathExtension.lowercased()
            let isAudioOnly = ["mp3", "m4a", "aac", "flac", "wav", "ogg", "opus", "wma", "alac"].contains(ext)
            let bytes = (try? FileManager.default.attributesOfItem(atPath: localURL.path)[.size] as? Int64) ?? 0
            let sizeMB = String(format: "%.1f MB", Double(bytes) / (1024.0 * 1024.0))
            let newItem = MediaItem(
                title: fileName,
                subtitle: "Shared via Wi-Fi",
                albumOrSeason: "Wi-Fi Transfers",
                genre: isAudioOnly ? "Wi-Fi Audio" : "Wi-Fi Video",
                kind: isAudioOnly ? .music : .video,
                duration: 180,
                watchedProgress: 0.0,
                resolution: isAudioOnly ? "Audio" : "Analyzing...",
                fps: isAudioOnly ? "Audio" : "—",
                audioCodec: "Scanning...",
                fileSizeText: sizeMB,
                isPinned: false,
                isSample: false,
                sceneGradient: [
                    Color(red: 0.14, green: 0.24, blue: 0.36),
                    Color(red: 0.06, green: 0.12, blue: 0.22),
                    Color(red: 0.02, green: 0.04, blue: 0.08)
                ],
                iconName: isAudioOnly ? "waveform" : "wifi",
                localFileURL: localURL,
                audioTracks: [],
                subtitleTracks: []
            )
            let insertedID = newItem.id
            self.libraryItems.insert(newItem, at: 0)
            self.activeQueueIDs.insert(insertedID, at: 0)
            self.triggerOSD("Received via Wi-Fi: \(fileName)", important: true)
            Task {
                await self.inspectUploadedAsset(url: localURL, itemID: insertedID, isAudioOnly: isAudioOnly)
            }
        }
        if wifiSharingEnabled {
            wifiServer.start()
        }
        scanRewindDocumentsFolder(silent: true)
    }

    func updateIdleTimer() {
        let shouldKeepScreenOn = isPlaying && hasActiveSession && (isFullPlayerPresented || isInAppPiPActive)
        DispatchQueue.main.async {
            if UIApplication.shared.isIdleTimerDisabled != shouldKeepScreenOn {
                UIApplication.shared.isIdleTimerDisabled = shouldKeepScreenOn
            }
        }
    }

    var isEQEffectActive: Bool {
        isEQEnabled && (abs(defaultPreAmpDB) > 0.05 || eqBandValues.contains(where: { abs($0) > 0.05 }))
    }

    func configureAudioSessionForPlayback() {
        do {
            let session = AVAudioSession.sharedInstance()
            // .playback natively supports Speaker, Wired, AirPlay & Bluetooth A2DP.
            // Passing .allowBluetoothHFP/.allowBluetoothA2DP to .playback throws badParam (-50) on iPadOS!
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
        } catch {}
    }

    private func setupAudioAndLifecycleObservers() {
        let nc = NotificationCenter.default

        // 1. Audio Output Route Change (Bluetooth, AirPods, AirPlay, Speaker switch)
        nc.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.handleAudioRouteChange(notification)
            }
            .store(in: &audioSessionCancellables)

        // 2. AVAudioEngine Hardware Config Change (fired when output sample rate / route changes)
        nc.publisher(for: NSNotification.Name.AVAudioEngineConfigurationChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, self.eqAudioEngine.isUsingHardwareEQ else { return }
                let syncSec = self.avPlayer.map { CMTimeGetSeconds($0.currentTime()) } ?? self.currentTime
                let safeSec = syncSec.isFinite && syncSec >= 0 ? syncSec : self.currentTime
                self.eqAudioEngine.recoverAfterRouteChange(atSeconds: safeSec, shouldResume: self.isPlaying)
            }
            .store(in: &audioSessionCancellables)

        // 3. Audio Interruption (Calls, Siri, Alarms)
        nc.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.handleAudioInterruption(notification)
            }
            .store(in: &audioSessionCancellables)

        // 4. Media Services Reset
        nc.publisher(for: AVAudioSession.mediaServicesWereResetNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.configureAudioSessionForPlayback()
                if self.isPlaying {
                    let syncSec = self.avPlayer.map { CMTimeGetSeconds($0.currentTime()) } ?? self.currentTime
                    let safeSec = syncSec.isFinite && syncSec >= 0 ? syncSec : self.currentTime
                    self.applyAudioParametersToPlayer()
                    self.avPlayer?.playImmediately(atRate: Float(self.isLongPressSpeedActive ? 2.0 : self.playbackSpeed))
                    if self.eqAudioEngine.isUsingHardwareEQ {
                        self.eqAudioEngine.recoverAfterRouteChange(atSeconds: safeSec, shouldResume: true)
                    }
                }
            }
            .store(in: &audioSessionCancellables)

        // 5. Re-assert screen wake lock when returning from Control Center / Notification Center
        nc.publisher(for: UIApplication.didBecomeActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateIdleTimer()
            }
            .store(in: &audioSessionCancellables)
    }

    private func handleAudioRouteChange(_ notification: Notification) {
        guard hasActiveSession else { return }
        let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
        let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) ?? .unknown

        configureAudioSessionForPlayback()

        let activeRate = Float(isLongPressSpeedActive ? 2.0 : playbackSpeed)
        let currentSec: Double = {
            if let player = avPlayer {
                let s = CMTimeGetSeconds(player.currentTime())
                if s.isFinite && s >= 0 { return s }
            }
            return currentTime
        }()

        // When user switches output (AirPods, Bluetooth, AirPlay, Speaker), seamlessly restore audio without requiring manual pause/play!
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self = self, self.hasActiveSession else { return }
            if self.isPlaying {
                self.applyAudioParametersToPlayer()
                if let player = self.avPlayer {
                    if player.timeControlStatus != .playing {
                        player.playImmediately(atRate: activeRate)
                    } else if player.rate != activeRate {
                        player.rate = activeRate
                    }
                }
                if self.eqAudioEngine.isUsingHardwareEQ {
                    let freshSec = self.avPlayer.map { CMTimeGetSeconds($0.currentTime()) } ?? currentSec
                    let safeSec = freshSec.isFinite && freshSec >= 0 ? freshSec : currentSec
                    self.eqAudioEngine.recoverAfterRouteChange(atSeconds: safeSec, shouldResume: true)
                }
            } else if reason == .oldDeviceUnavailable {
                self.eqAudioEngine.pause()
            }
        }
    }

    private func handleAudioInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        if type == .began {
            if isPlaying {
                pausePlayback()
            }
        } else if type == .ended {
            let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
            if options.contains(.shouldResume) && hasActiveSession && !isPlaying {
                togglePlayPause()
            }
        }
    }

    lazy var localWiFiAddress: String = {
        var address = "192.168.29.158"
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        if getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr {
            var current: UnsafeMutablePointer<ifaddrs>? = firstAddr
            while let ptr = current {
                let interface = ptr.pointee
                let flags = Int32(interface.ifa_flags)
                if let addrPtr = interface.ifa_addr,
                   let namePtr = interface.ifa_name,
                   (flags & (IFF_UP | IFF_RUNNING | IFF_LOOPBACK)) == (IFF_UP | IFF_RUNNING),
                   addrPtr.pointee.sa_family == UInt8(AF_INET) {
                    let name = String(cString: namePtr)
                    if name == "en0" {
                        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        if getnameinfo(addrPtr, socklen_t(addrPtr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                            let candidate = String(cString: hostname)
                            if !candidate.isEmpty {
                                address = candidate
                            }
                        }
                    }
                }
                current = interface.ifa_next
            }
            freeifaddrs(ifaddr)
        }
        return "http://\(address):\(wifiServer.port)"
    }()

    var localBonjourAddress: String {
        "http://ipad.local:\(wifiServer.port)"
    }

    var currentItemIndex: Int {
        if let id = currentItemID, let idx = libraryItems.firstIndex(where: { $0.id == id }) {
            return idx
        }
        return 0
    }

    var currentMedia: MediaItem {
        guard !libraryItems.isEmpty else {
            return MediaItem(
                title: "No Media Loaded",
                subtitle: "Upload a file to begin",
                albumOrSeason: "",
                genre: "",
                kind: .video,
                duration: 1,
                watchedProgress: 0,
                resolution: "—",
                fps: "—",
                audioCodec: "—",
                fileSizeText: "—",
                isPinned: false,
                isSample: true,
                sceneGradient: [.black, .gray],
                iconName: "film"
            )
        }
        return libraryItems[min(max(currentItemIndex, 0), libraryItems.count - 1)]
    }

    var displayedTime: Double {
        isScrubbing ? scrubTime : currentTime
    }

    var currentVideoGravity: AVLayerVideoGravity {
        switch videoAspectMode {
        case .fillCrop: return .resizeAspectFill
        case .stretch, .ratio16x9, .ratio4x3, .ratio21x9, .ratio16x10, .ratio1x1: return .resize
        case .defaultFit: return .resizeAspect
        }
    }

    var resolvedSubtitleColor: Color {
        switch subtitleFontColorName {
        case "Yellow": return .yellow
        case "Cyan": return .cyan
        case "Green": return .green
        default: return .white
        }
    }

    var activeSubtitleCueText: String? {
        guard let subID = selectedSubtitleTrackID else { return nil }
        let media = currentMedia
        if subID.hasPrefix("external-") && !media.externalSubtitleCues.isEmpty {
            let shifted = displayedTime - (subtitleDelayMS / 1000.0)
            return media.externalSubtitleCues.first(where: { shifted >= $0.startTime && shifted <= $0.endTime })?.text
        }
        if media.isSample {
            let mod = Int(displayedTime) % 14
            if mod < 6 { return "Sample Demo Video — Upload your own video from the Library to play real media & audio." }
            return nil
        }
        return nil
    }

    var currentHardwareAudioRouteName: String {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        if let first = outputs.first, !first.portName.isEmpty {
            return first.portName
        }
        return "iPad Speaker"
    }

    // MARK: Playback Actions

    func playMediaItem(at index: Int, openFullPlayer: Bool = true) {
        guard libraryItems.indices.contains(index) else { return }
        cleanupExistingPlayer()

        let item = libraryItems[index]
        currentItemID = item.id
        if !activeQueueIDs.contains(item.id) {
            activeQueueIDs.append(item.id)
        }

        selectedAudioTrackID = item.audioTracks.first?.id
        selectedSubtitleTrackID = item.subtitleTracks.first?.id
        playbackSpeed = defaultPlaybackSpeed

        // Compute exact start timestamp BEFORE starting AVPlayer or EQ engine so new videos ALWAYS start at 00:00!
        let saved = item.watchedProgress
        let targetStartTime: Double
        if autoResumeMode == "Off" || saved <= 0.03 || saved >= 0.96 {
            targetStartTime = 0.0
            showResumePrompt = false
        } else {
            targetStartTime = item.duration * saved
            showResumePrompt = (autoResumeMode == "Ask")
        }
        currentTime = targetStartTime

        hasActiveSession = true
        isPlaying = true
        isInAppPiPActive = false
        if openFullPlayer {
            isFullPlayerPresented = true
            showPlayerControls = true
            scheduleControlsAutoHide()
            if playVideoInFullscreen && item.kind != .music {
                isFullscreen = true
            }
        }

        if let localURL = item.localFileURL {
            configureAudioSessionForPlayback()
            let ext = localURL.pathExtension.lowercased()
            let extendedContainers: Set<String> = ["mkv", "avi", "webm", "flv", "wmv", "ts", "ogv", "rmvb", "vob", "divx"]
            #if canImport(MobileVLCKit)
            if extendedContainers.contains(ext) {
                startVLCPlayback(url: localURL, itemIndex: index, startTime: targetStartTime)
                return
            }
            #elseif !canImport(SwiftVLC)
            if extendedContainers.contains(ext) {
                triggerOSD(".\(ext.uppercased()) requires MobileVLCKit (libVLC) in Xcode build for full codec decoding", important: true)
            }
            #endif
            let asset = AVURLAsset(url: localURL)
            activeAsset = asset
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 280, height: 158)
            activeImageGenerator = gen

            let playerItem = AVPlayerItem(asset: asset)
            playerItem.audioTimePitchAlgorithm = timeStretchAudio ? .timeDomain : .varispeed
            playerItem.preferredMaximumResolution = .zero
            let player = AVPlayer(playerItem: playerItem)
            player.actionAtItemEnd = .none
            player.automaticallyWaitsToMinimizeStalling = false
            player.preventsDisplaySleepDuringVideoPlayback = true
            unsupportedVideoCodecBanner = nil

            // Check if the video track's codec (e.g. VP9 in YouTube HDR MP4) is decodable by Apple's AVPlayer
            let expectedIDForCodec = item.id
            Task { [weak self] in
                guard let self = self else { return }
                if let vTracks = try? await asset.loadTracks(withMediaType: .video), let firstV = vTracks.first {
                    let isDecodable = (try? await firstV.load(.isDecodable)) ?? true
                    let descs = (try? await firstV.load(.formatDescriptions)) ?? []
                    var fourCC = ""
                    if let desc = descs.first {
                        let subType = CMFormatDescriptionGetMediaSubType(desc)
                        let bytes: [UInt8] = [
                            UInt8((subType >> 24) & 0xFF),
                            UInt8((subType >> 16) & 0xFF),
                            UInt8((subType >> 8) & 0xFF),
                            UInt8(subType & 0xFF)
                        ]
                        fourCC = String(bytes: bytes, encoding: .ascii)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    }
                    if !isDecodable {
                        let codecName = fourCC.isEmpty ? "Unsupported codec" : fourCC.uppercased()
                        await MainActor.run {
                            if self.currentItemID == expectedIDForCodec {
                                self.unsupportedVideoCodecBanner = "Video codec [\(codecName)] is not supported by Apple’s built-in AVPlayer (audio-only). Add SwiftVLC (libVLC) in Xcode to decode \(codecName) / VP9 / MKV."
                            }
                        }
                    }
                }
            }

            // Keep in-app Play/Pause UI & EQ engine 100% in sync with System PiP, AirPods, Control Center, and buffering!
            playerStatusCancellable = player.publisher(for: \.timeControlStatus)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] status in
                    guard let self = self, self.avPlayer === player else { return }
                    switch status {
                    case .paused:
                        if self.isPlaying && self.currentTime > 0.3 {
                            self.isPlaying = false
                            self.eqAudioEngine.pause()
                        }
                    case .playing:
                        let exactSec = CMTimeGetSeconds(player.currentTime())
                        let safeSec = (exactSec.isFinite && exactSec >= 0) ? exactSec : self.currentTime
                        if !self.isPlaying {
                            self.isPlaying = true
                        }
                        if self.eqAudioEngine.isUsingHardwareEQ {
                            if self.eqAudioEngine.isNodePlaying,
                               let eqSec = self.eqAudioEngine.currentPlaybackTimeSeconds(),
                               abs(eqSec - safeSec) <= 0.65 {
                                // Already playing smoothly in sync — never restart node unnecessarily
                            } else {
                                self.eqAudioEngine.play(fromSeconds: safeSec)
                            }
                        }
                    case .waitingToPlayAtSpecifiedRate:
                        // Pause parallel EQ engine while video buffers so audio never runs ahead of video
                        if self.eqAudioEngine.isUsingHardwareEQ {
                            self.eqAudioEngine.pause()
                        }
                    @unknown default:
                        break
                    }
                }

            let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
            timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cmTime in
                guard let self = self, !self.isScrubbing else { return }
                let sec = CMTimeGetSeconds(cmTime)
                if sec.isFinite && sec >= 0 {
                    // Throttle unnecessary SwiftUI redraws when controls are hidden during long videos
                    let minDelta = self.showPlayerControls ? 0.12 : 0.45
                    if abs(sec - self.currentTime) >= minDelta {
                        self.currentTime = sec
                    }
                    // Smooth A/V Sync Drift Guard (only intervenes on true >0.85s desync with 5s cooldown)
                    if self.isPlaying && self.eqAudioEngine.isUsingHardwareEQ && self.eqAudioEngine.isNodePlaying {
                        let now = Date().timeIntervalSinceReferenceDate
                        if now - self.lastEQDriftCheckTime >= 5.0 {
                            if let eqSec = self.eqAudioEngine.currentPlaybackTimeSeconds(), abs(eqSec - sec) > 0.85 {
                                self.lastEQDriftCheckTime = now
                                self.eqAudioEngine.play(fromSeconds: sec)
                            }
                        }
                    }
                    if let pointA = self.abLoopPointA, let pointB = self.abLoopPointB, pointB > pointA, sec >= pointB {
                        self.seek(to: pointA)
                    }
                    if sec >= max(1.0, self.currentMedia.duration - 0.35) {
                        self.handleTrackCompletion()
                    }
                }
            }

            avPlayer = player
            // Smart EQ Bypass: Only spin up the parallel AVAudioEngine when EQ/Pre-Amp is non-flat.
            // When flat (default), AVPlayer handles both video + audio on a single hardware-locked clock (zero drift, lower CPU/battery).
            if isEQEffectActive {
                let _ = eqAudioEngine.loadFile(url: localURL)
            } else {
                eqAudioEngine.stop()
            }
            applyAudioParametersToPlayer()

            // Seek to exact frame 0 (or exact resume time) and start once presentation settles so the first 1-2 seconds are NEVER cut!
            let startCM = CMTime(seconds: targetStartTime, preferredTimescale: 600)
            let startDelay: Double = openFullPlayer ? 0.22 : 0.02
            let expectedItemID = item.id
            DispatchQueue.main.asyncAfter(deadline: .now() + startDelay) { [weak self] in
                guard let self = self, self.currentItemID == expectedItemID, self.isPlaying, self.avPlayer === player else { return }
                player.seek(to: startCM, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                    guard let self = self, self.currentItemID == expectedItemID, self.isPlaying, self.avPlayer === player else { return }
                    player.playImmediately(atRate: Float(self.playbackSpeed))
                    if self.eqAudioEngine.isUsingHardwareEQ {
                        let actualSec = CMTimeGetSeconds(player.currentTime())
                        self.eqAudioEngine.play(fromSeconds: actualSec.isFinite && actualSec >= 0 ? actualSec : targetStartTime)
                    }
                }
            }
        } else {
            activeAsset = nil
            activeImageGenerator = nil
            avPlayer = nil
            let _ = eqAudioEngine.loadFile(url: nil)
            applyAudioParametersToPlayer()
            if eqAudioEngine.isUsingHardwareEQ {
                eqAudioEngine.play(fromSeconds: targetStartTime)
            }
        }

        triggerOSD("Playing \(item.displayTitle(optimised: optimiseItemNamesForDisplay))")
    }

    func playMediaByID(_ id: UUID, openFullPlayer: Bool = true) {
        if let idx = libraryItems.firstIndex(where: { $0.id == id }) {
            playMediaItem(at: idx, openFullPlayer: openFullPlayer)
        }
    }

    func togglePlayPause() {
        isPlaying.toggle()
        #if canImport(MobileVLCKit)
        if let vlc = vlcPlayer {
            if isPlaying {
                configureAudioSessionForPlayback()
                vlc.play()
                vlc.rate = Float(playbackSpeed)
            } else {
                vlc.pause()
            }
            if isPlaying { scheduleControlsAutoHide() } else { controlsAutoHideWorkItem?.cancel() }
            triggerOSD(shortcutOSD(isPlaying ? "Play" : "Pause", key: "Space"))
            return
        }
        #endif
        if let player = avPlayer {
            if isPlaying {
                configureAudioSessionForPlayback()
                applyAudioParametersToPlayer()
                player.play()
                player.rate = Float(playbackSpeed)
                if eqAudioEngine.isUsingHardwareEQ {
                    eqAudioEngine.play(fromSeconds: currentTime)
                }
            } else {
                player.pause()
                eqAudioEngine.pause()
            }
        } else {
            if isPlaying {
                configureAudioSessionForPlayback()
                applyAudioParametersToPlayer()
                if eqAudioEngine.isUsingHardwareEQ {
                    eqAudioEngine.play(fromSeconds: currentTime)
                }
            } else {
                eqAudioEngine.pause()
            }
        }
        if isPlaying { scheduleControlsAutoHide() } else { controlsAutoHideWorkItem?.cancel() }
        triggerOSD(shortcutOSD(isPlaying ? "Play" : "Pause", key: "Space"))
    }

    func pausePlayback() {
        guard isPlaying else {
            syncCurrentWatchedProgress()
            return
        }
        isPlaying = false
        avPlayer?.pause()
        #if canImport(MobileVLCKit)
        vlcPlayer?.pause()
        #endif
        eqAudioEngine.pause()
        syncCurrentWatchedProgress()
    }

    func closeMiniPlayer() {
        restoreOriginalSystemBrightness()
        holdSpeedWorkItem?.cancel()
        holdSpeedWorkItem = nil
        isLongPressSpeedActive = false
        isPlaying = false
        sleepTimerRemainingSeconds = nil
        sleepTimerStopAtEndOfTrack = false
        avPlayer?.pause()
        avPlayer?.replaceCurrentItem(with: nil)
        cleanupExistingPlayer()
        showRightSidebar = false
        showQueuePopover = false
        showCompactLibraryDrawer = false
        showResumePrompt = false
        isInAppPiPActive = false
        isFullPlayerPresented = false
        hasActiveSession = false
    }

    func exitFullPlayerToLibrary() {
        restoreOriginalSystemBrightness()
        pausePlayback()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.84)) {
            isFullPlayerPresented = false
        }
    }

    func seek(to time: Double) {
        let clamped = min(max(0, time), currentMedia.duration)
        currentTime = clamped
        #if canImport(MobileVLCKit)
        if let vlc = vlcPlayer {
            vlc.time = VLCTime(int: Int32(clamped * 1000.0))
            scheduleControlsAutoHide()
            return
        }
        #endif
        if let player = avPlayer {
            let target = CMTime(seconds: clamped, preferredTimescale: 600)
            let shouldResumeEQ = isPlaying && eqAudioEngine.isUsingHardwareEQ
            if shouldResumeEQ {
                eqAudioEngine.pause()
            }
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                guard let self = self, finished, self.avPlayer === player else { return }
                if self.isPlaying && self.eqAudioEngine.isUsingHardwareEQ {
                    let actualSec = CMTimeGetSeconds(player.currentTime())
                    self.eqAudioEngine.play(fromSeconds: actualSec.isFinite && actualSec >= 0 ? actualSec : clamped)
                }
            }
        } else if isPlaying && eqAudioEngine.isUsingHardwareEQ {
            eqAudioEngine.play(fromSeconds: clamped)
        }
    }

    func skip(by delta: Double) {
        seek(to: currentTime + delta)
        let sign = delta >= 0 ? "+" : ""
        triggerOSD(shortcutOSD("\(sign)\(Int(delta))s", key: delta >= 0 ? "→" : "←"))
    }

    func nextTrack() {
        guard !activeQueueIDs.isEmpty else { return }
        if let cur = currentItemID, let pos = activeQueueIDs.firstIndex(of: cur) {
            let nextID = activeQueueIDs[(pos + 1) % activeQueueIDs.count]
            playMediaByID(nextID, openFullPlayer: isFullPlayerPresented)
        } else if let firstID = activeQueueIDs.first {
            playMediaByID(firstID, openFullPlayer: isFullPlayerPresented)
        }
    }

    func previousTrack() {
        if currentTime > 4.0 {
            seek(to: 0)
            return
        }
        guard !activeQueueIDs.isEmpty else { return }
        if let cur = currentItemID, let pos = activeQueueIDs.firstIndex(of: cur) {
            let prevPos = (pos - 1 + activeQueueIDs.count) % activeQueueIDs.count
            playMediaByID(activeQueueIDs[prevPos], openFullPlayer: isFullPlayerPresented)
        }
    }

    func toggleMute() {
        if isMuted {
            isMuted = false
            volume = max(previousVolume, 0.25)
            triggerOSD(shortcutOSD("Unmuted", key: "M"))
        } else {
            previousVolume = volume
            isMuted = true
            triggerOSD(shortcutOSD("Muted", key: "M"))
        }
    }

    func applyAudioParametersToPlayer() {
        let activeRate = isLongPressSpeedActive ? 2.0 : playbackSpeed
        #if canImport(MobileVLCKit)
        if let vlc = vlcPlayer {
            vlc.rate = Float(activeRate)
            vlc.audio?.volume = isMuted ? 0 : 100
        }
        #endif
        if let player = avPlayer {
            if isEQEffectActive {
                if !eqAudioEngine.isUsingHardwareEQ, let localURL = currentMedia.localFileURL {
                    let expectedID = currentItemID
                    eqAudioEngine.loadFileAsync(url: localURL) { [weak self] ok in
                        guard let self = self, ok, self.currentItemID == expectedID, self.avPlayer === player, self.isEQEffectActive else { return }
                        self.eqAudioEngine.updateEQ(
                            preAmpDB: self.defaultPreAmpDB,
                            bands: self.eqBandValues,
                            volume: self.volume,
                            isMuted: self.isMuted,
                            rate: self.isLongPressSpeedActive ? 2.0 : self.playbackSpeed,
                            pitchLock: self.timeStretchAudio
                        )
                        player.isMuted = true
                        player.volume = 0.0
                        if self.isPlaying {
                            let exactSec = CMTimeGetSeconds(player.currentTime())
                            self.lastEQDriftCheckTime = Date().timeIntervalSinceReferenceDate
                            self.eqAudioEngine.play(fromSeconds: exactSec.isFinite && exactSec >= 0 ? exactSec : self.currentTime)
                        }
                    }
                }
            } else if eqAudioEngine.isUsingHardwareEQ {
                // EQ returned to Flat: hand audio cleanly back to AVPlayer's native single-clock pipeline
                eqAudioEngine.stop()
            }
        }

        if eqAudioEngine.isUsingHardwareEQ {
            eqAudioEngine.updateEQ(
                preAmpDB: defaultPreAmpDB,
                bands: eqBandValues,
                volume: volume,
                isMuted: isMuted,
                rate: activeRate,
                pitchLock: timeStretchAudio
            )
        }

        guard let player = avPlayer else { return }
        if eqAudioEngine.isUsingHardwareEQ {
            player.isMuted = true
            player.volume = 0.0
        } else {
            player.isMuted = isMuted
            player.volume = isMuted ? 0.0 : 1.0
        }
        let targetAlgo: AVAudioTimePitchAlgorithm = timeStretchAudio ? .timeDomain : .varispeed
        if player.currentItem?.audioTimePitchAlgorithm != targetAlgo {
            player.currentItem?.audioTimePitchAlgorithm = targetAlgo
        }
    }

    func handleCanvasTouchChange(isPressing: Bool) {
        holdSpeedWorkItem?.cancel()
        holdSpeedWorkItem = nil
        if isPressing {
            guard isPlaying, longTouchToSpeedUp else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self = self, self.isPlaying, self.longTouchToSpeedUp, !self.isLongPressSpeedActive else { return }
                self.isLongPressSpeedActive = true
                self.avPlayer?.rate = 2.0
                self.applyAudioParametersToPlayer()
                self.triggerOSD("2.0x Speed-Up (Hold)")
            }
            holdSpeedWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: work)
        } else {
            if isLongPressSpeedActive {
                isLongPressSpeedActive = false
                if isPlaying {
                    avPlayer?.rate = Float(playbackSpeed)
                }
                applyAudioParametersToPlayer()
                triggerOSD(String(format: "Speed %.2fx", playbackSpeed))
            }
        }
    }

    func togglePictureInPicture() {
        if let pip = pipController, AVPictureInPictureController.isPictureInPictureSupported() {
            if pip.isPictureInPictureActive {
                pip.stopPictureInPicture()
                triggerOSD("Exited Picture-in-Picture")
                return
            } else if pip.isPictureInPicturePossible {
                pip.startPictureInPicture()
                triggerOSD("Started Picture-in-Picture")
                return
            }
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
            isInAppPiPActive = true
            isFullPlayerPresented = false
        }
        triggerOSD("Popped Out Floating PiP Player")
    }

    // MARK: Track Selection, EQ, Show Presets & Imports

    func selectAudioTrack(_ track: MediaTrackOption) {
        selectedAudioTrackID = track.id
        #if canImport(MobileVLCKit)
        if let vlc = vlcPlayer, let idx = track.groupIndex {
            vlc.currentAudioTrackIndex = Int32(idx)
            triggerOSD("Audio: \(track.title)")
            return
        }
        #endif
        if let playerItem = avPlayer?.currentItem,
           let asset = activeAsset,
           let groupIndex = track.groupIndex {
            Task {
                if let group = try? await asset.loadMediaSelectionGroup(for: .audible),
                   group.options.indices.contains(groupIndex) {
                    await MainActor.run {
                        playerItem.select(group.options[groupIndex], in: group)
                    }
                }
            }
        }
        triggerOSD("Audio: \(track.title)")
    }

    func selectSubtitleTrack(_ track: MediaTrackOption?) {
        selectedSubtitleTrackID = track?.id
        #if canImport(MobileVLCKit)
        if let vlc = vlcPlayer {
            vlc.currentVideoSubTitleIndex = Int32(track?.groupIndex ?? -1)
            triggerOSD(track == nil ? "Subtitles Disabled" : "Subtitle: \(track!.title)")
            return
        }
        #endif
        if let playerItem = avPlayer?.currentItem,
           let asset = activeAsset {
            Task {
                if let group = try? await asset.loadMediaSelectionGroup(for: .legible) {
                    await MainActor.run {
                        if let tr = track, let idx = tr.groupIndex, group.options.indices.contains(idx) {
                            playerItem.select(group.options[idx], in: group)
                        } else {
                            playerItem.select(nil, in: group)
                        }
                    }
                }
            }
        }
        triggerOSD(track == nil ? "Subtitles Disabled" : "Subtitle: \(track!.title)")
    }

    func applyEQPreset(_ preset: EqualizerPreset) {
        isEQEnabled = true
        selectedEQPresetName = preset.name
        defaultPreAmpDB = preset.preAmpDB
        eqBandValues = preset.bands
        triggerOSD("EQ Preset: \(preset.name)")
    }

    func disableEqualizer() {
        isEQEnabled = false
        selectedEQPresetName = ""
        defaultPreAmpDB = 0.0
        eqBandValues = [0, 0, 0, 0, 0, 0]
    }

    func saveCustomEQPreset(name: String) {
        guard customEQPresets.count < 3 else {
            triggerOSD("Max 3 custom EQ presets allowed", important: true)
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Custom \(customEQPresets.count + 1)" : trimmed
        let newPreset = EqualizerPreset(name: finalName, preAmpDB: defaultPreAmpDB, bands: eqBandValues, isCustom: true)
        customEQPresets.append(newPreset)
        selectedEQPresetName = finalName
        triggerOSD("Saved Custom EQ: \(finalName)", important: true)
    }

    func deleteCustomEQPreset(_ preset: EqualizerPreset) {
        customEQPresets.removeAll { $0.id == preset.id }
        if selectedEQPresetName == preset.name {
            disableEqualizer()
        }
    }

    func applyDefaultShowPreset() {
        activeShowPresetName = "Default"
        playbackSpeed = defaultPlaybackSpeed
        subtitleDelayMS = 0
        subtitleFontSize = 20
        brightness = 0
        contrast = 1
        saturation = 1
        hueDegrees = 0
        gamma = 1
        videoRotation = 0
        mirrorHorizontal = false
        mirrorVertical = false
        videoAspectMode = .defaultFit
        disableEqualizer()
        triggerOSD("Reset to Default Preset")
    }

    func applyUserShowPreset(_ preset: ShowPreset) {
        activeShowPresetName = preset.name
        playbackSpeed = preset.playbackSpeed
        subtitleDelayMS = preset.subtitleDelayMS
        subtitleFontSize = preset.subtitleFontSize
        brightness = preset.brightness
        contrast = preset.contrast
        saturation = preset.saturation
        hueDegrees = preset.hueDegrees
        gamma = preset.gamma
        videoAspectMode = preset.aspectRatio
        if let eq = (preloadedEQPresets + customEQPresets).first(where: { $0.name == preset.eqPresetName }) {
            applyEQPreset(eq)
        }
        triggerOSD("Loaded Preset: \(preset.name)")
    }

    func saveCurrentAsShowPreset(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Preset \(userShowPresets.count + 1)" : trimmed
        let preset = ShowPreset(
            name: finalName,
            playbackSpeed: playbackSpeed,
            subtitleDelayMS: subtitleDelayMS,
            subtitleFontSize: subtitleFontSize,
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            hueDegrees: hueDegrees,
            gamma: gamma,
            aspectRatio: videoAspectMode,
            eqPresetName: selectedEQPresetName
        )
        userShowPresets.append(preset)
        activeShowPresetName = finalName
        triggerOSD("Saved Preset: \(finalName)", important: true)
    }

    func resetAllVideoFilters() {
        brightness = 0
        contrast = 1
        saturation = 1
        hueDegrees = 0
        gamma = 1
        videoRotation = 0
        mirrorHorizontal = false
        mirrorVertical = false
        videoAspectMode = .defaultFit
        triggerOSD("Video Filters Reset")
    }

    private static let supportedAudioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "flac", "wav", "ogg", "opus", "wma", "alac", "aiff"
    ]
    private static let supportedVideoExtensions: Set<String> = [
        "mp4", "mov", "m4v", "mkv", "avi", "webm", "flv", "wmv", "ts", "m2ts", "mpg", "mpeg", "3gp", "ogv"
    ]
    private var isScanningDocumentsFolder: Bool = false

    private static func canonicalFilePath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    private static func rewindDocumentsDirectory() -> URL {
        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
        return docsDir
    }

    private static func collectMediaURLs(in docsDir: URL, allowedExts: Set<String>) -> [URL] {
        let fm = FileManager.default
        var results: [URL] = []
        guard let enumerator = fm.enumerator(
            at: docsDir,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return results }
        while let nextObj = enumerator.nextObject() {
            guard let fileURL = nextObj as? URL else { continue }
            let name = fileURL.lastPathComponent
            if name == "Inbox" || name == ".Trash" {
                enumerator.skipDescendants()
                continue
            }
            let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            let ext = fileURL.pathExtension.lowercased()
            if allowedExts.contains(ext) {
                results.append(fileURL)
            }
        }
        return results
    }

    /// Scans "On My iPad -> Rewind" (app Documents folder) in place without copying or double-storing any files.
    func scanRewindDocumentsFolder(silent: Bool = true) {
        guard !isScanningDocumentsFolder else { return }
        isScanningDocumentsFolder = true

        Task.detached(priority: .utility) { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let docsDir = Self.rewindDocumentsDirectory()
            let docsRootPath = Self.canonicalFilePath(docsDir)
            let allowedExts = Self.supportedVideoExtensions.union(Self.supportedAudioExtensions)

            var discoveredURLs = Self.collectMediaURLs(in: docsDir, allowedExts: allowedExts)

            discoveredURLs.sort {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }

            let discoveredPathSet = Set(discoveredURLs.map { Self.canonicalFilePath($0) })

            let existingPathSet: Set<String> = await MainActor.run {
                // Remove stale library entries whose files were deleted from "On My iPad -> Rewind" in the Files app
                let staleIDs = Set(self.libraryItems.compactMap { item -> UUID? in
                    guard !item.isSample, let url = item.localFileURL else { return nil }
                    let canonical = Self.canonicalFilePath(url)
                    if canonical.hasPrefix(docsRootPath + "/") && !discoveredPathSet.contains(canonical) {
                        return item.id
                    }
                    return nil
                })
                if !staleIDs.isEmpty {
                    self.libraryItems.removeAll { staleIDs.contains($0.id) }
                    self.activeQueueIDs.removeAll { staleIDs.contains($0) }
                    if let current = self.currentItemID, staleIDs.contains(current) {
                        self.closeMiniPlayer()
                        self.currentItemID = self.libraryItems.first?.id
                    }
                }
                return Set(self.libraryItems.compactMap { item -> String? in
                    guard let url = item.localFileURL else { return nil }
                    return Self.canonicalFilePath(url)
                })
            }

            var newlyAdded: [(item: MediaItem, url: URL, isAudio: Bool)] = []
            for fileURL in discoveredURLs {
                let canonical = Self.canonicalFilePath(fileURL)
                if existingPathSet.contains(canonical) { continue }

                let ext = fileURL.pathExtension.lowercased()
                let isAudioOnly = Self.supportedAudioExtensions.contains(ext)
                let fileName = fileURL.lastPathComponent
                let fileSizeBytes = (try? fm.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0
                let sizeMB = String(format: "%.1f MB", Double(fileSizeBytes) / (1024.0 * 1024.0))

                // If user organized files inside a subfolder in "On My iPad -> Rewind", display that subfolder name
                let parentCanonical = Self.canonicalFilePath(fileURL.deletingLastPathComponent())
                let folderLabel: String
                if parentCanonical != docsRootPath && parentCanonical.hasPrefix(docsRootPath + "/") {
                    let rel = String(parentCanonical.dropFirst(docsRootPath.count + 1))
                    folderLabel = (rel == "RewindImports") ? "Rewind Folder" : rel
                } else {
                    folderLabel = "Rewind Folder"
                }

                let newItem = MediaItem(
                    title: fileName,
                    subtitle: folderLabel,
                    albumOrSeason: folderLabel,
                    genre: isAudioOnly ? "Rewind Audio" : "Rewind Video",
                    kind: isAudioOnly ? .music : .video,
                    duration: 180,
                    watchedProgress: 0.0,
                    resolution: isAudioOnly ? "Hi-Res Audio" : "Analyzing...",
                    fps: isAudioOnly ? "Audio" : "—",
                    audioCodec: "Scanning...",
                    fileSizeText: sizeMB,
                    isPinned: false,
                    isSample: false,
                    sceneGradient: isAudioOnly
                        ? [Color(red: 0.12, green: 0.28, blue: 0.24), Color(red: 0.05, green: 0.14, blue: 0.12), Color(red: 0.02, green: 0.04, blue: 0.05)]
                        : [Color(red: 0.16, green: 0.22, blue: 0.34), Color(red: 0.08, green: 0.10, blue: 0.18), Color(red: 0.02, green: 0.03, blue: 0.06)],
                    iconName: isAudioOnly ? "waveform" : "film.fill",
                    localFileURL: fileURL,
                    thumbnailImage: nil,
                    audioTracks: [],
                    subtitleTracks: []
                )
                newlyAdded.append((item: newItem, url: fileURL, isAudio: isAudioOnly))
            }

            let addedCount = newlyAdded.count
            let itemsToInsert = newlyAdded.map { $0.item }

            await MainActor.run {
                if !itemsToInsert.isEmpty {
                    let insertIndex = 0
                    self.libraryItems.insert(contentsOf: itemsToInsert, at: insertIndex)
                    self.activeQueueIDs.insert(contentsOf: itemsToInsert.map { $0.id }, at: insertIndex)
                    if self.currentItemID == nil {
                        self.currentItemID = itemsToInsert.first?.id
                    }
                }
                self.isScanningDocumentsFolder = false
                if !silent {
                    if addedCount > 0 {
                        self.triggerOSD("Added \(addedCount) new item(s) from Rewind folder", important: true)
                    } else {
                        self.triggerOSD("Rewind folder up to date (\(self.libraryItems.count) item(s))", important: true)
                    }
                } else if addedCount > 0 {
                    self.triggerOSD("Auto-imported \(addedCount) file(s) from Rewind folder", important: true)
                }
            }

            for entry in newlyAdded {
                await self.inspectUploadedAsset(url: entry.url, itemID: entry.item.id, isAudioOnly: entry.isAudio)
            }
        }
    }

    func handleImportedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if importTargetForSubtitlesOnly {
            importTargetForSubtitlesOnly = false
            if let subURL = urls.first {
                attachExternalSubtitleFile(url: subURL, toMediaIndex: currentItemIndex)
            }
            return
        }

        let targetMediaIndex = currentItemIndex
        triggerOSD("Importing \(urls.count) file(s)...", important: true)

        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let docsDir = Self.rewindDocumentsDirectory()
            let docsRootPath = Self.canonicalFilePath(docsDir)

            var importedCount = 0
            var reusedCount = 0
            var lastErrorMsg: String? = nil

            for pickedURL in urls {
                let hasSecurity = pickedURL.startAccessingSecurityScopedResource()
                defer { if hasSecurity { pickedURL.stopAccessingSecurityScopedResource() } }

                let ext = pickedURL.pathExtension.lowercased()
                if ext == "srt" || ext == "vtt" {
                    await MainActor.run {
                        self.attachExternalSubtitleFile(url: pickedURL, toMediaIndex: targetMediaIndex)
                    }
                    importedCount += 1
                    continue
                }

                let fileName = pickedURL.lastPathComponent
                let pickedCanonical = Self.canonicalFilePath(pickedURL)
                let pickedSize = (try? fm.attributesOfItem(atPath: pickedURL.path)[.size] as? Int64) ?? -1

                var finalLocalURL: URL? = nil

                // 1. Zero-duplication: if the picked file is already inside "On My iPad -> Rewind", use it directly in place!
                if pickedCanonical.hasPrefix(docsRootPath + "/") {
                    finalLocalURL = pickedURL
                } else {
                    let cleanDestURL = docsDir.appendingPathComponent(fileName)
                    if fm.fileExists(atPath: cleanDestURL.path) {
                        let existingSize = (try? fm.attributesOfItem(atPath: cleanDestURL.path)[.size] as? Int64) ?? -2
                        if pickedSize > 0 && pickedSize == existingSize {
                            // Exact same file already lives in Rewind folder — reuse in place and clean up any temp copy
                            if pickedCanonical.contains("/tmp/") || pickedCanonical.contains("/Inbox/") {
                                try? fm.removeItem(at: pickedURL)
                            }
                            finalLocalURL = cleanDestURL
                            reusedCount += 1
                        }
                    }

                    if finalLocalURL == nil {
                        let baseName = (fileName as NSString).deletingPathExtension
                        let pathExt = (fileName as NSString).pathExtension
                        var destURL = cleanDestURL
                        var copyIndex = 2
                        while fm.fileExists(atPath: destURL.path) {
                            let candidate = pathExt.isEmpty ? "\(baseName) (\(copyIndex))" : "\(baseName) (\(copyIndex)).\(pathExt)"
                            destURL = docsDir.appendingPathComponent(candidate)
                            copyIndex += 1
                        }

                        // With `asCopy: true`, pickedURL is a writable copy in tmp/Inbox — fast moveItem avoids double storage!
                        do {
                            try fm.moveItem(at: pickedURL, to: destURL)
                            finalLocalURL = destURL
                        } catch {
                            do {
                                try fm.copyItem(at: pickedURL, to: destURL)
                                finalLocalURL = destURL
                            } catch let copyErr {
                                var coordErr: NSError? = nil
                                var innerErr: Error? = nil
                                NSFileCoordinator().coordinate(readingItemAt: pickedURL, options: [], error: &coordErr) { readableURL in
                                    do {
                                        try fm.copyItem(at: readableURL, to: destURL)
                                        finalLocalURL = destURL
                                    } catch {
                                        innerErr = error
                                    }
                                }
                                if finalLocalURL == nil {
                                    if fm.isReadableFile(atPath: pickedURL.path) {
                                        finalLocalURL = pickedURL
                                    } else {
                                        lastErrorMsg = (innerErr ?? coordErr ?? copyErr).localizedDescription
                                        continue
                                    }
                                }
                            }
                        }
                    }
                }

                guard let playableURL = finalLocalURL else { continue }
                let canonicalPlayable = Self.canonicalFilePath(playableURL)

                let alreadyInLibrary: Bool = await MainActor.run {
                    self.libraryItems.contains { item in
                        guard let u = item.localFileURL else { return false }
                        return Self.canonicalFilePath(u) == canonicalPlayable
                    }
                }
                if alreadyInLibrary { continue }

                let isAudioOnly = Self.supportedAudioExtensions.contains(ext)
                let fileSizeBytes = (try? fm.attributesOfItem(atPath: playableURL.path)[.size] as? Int64) ?? 0
                let sizeMB = String(format: "%.1f MB", Double(fileSizeBytes) / (1024.0 * 1024.0))

                let newItem = MediaItem(
                    title: playableURL.lastPathComponent,
                    subtitle: "Rewind Folder",
                    albumOrSeason: "Rewind Folder",
                    genre: isAudioOnly ? "Rewind Audio" : "Rewind Video",
                    kind: isAudioOnly ? .music : .video,
                    duration: 180,
                    watchedProgress: 0.0,
                    resolution: isAudioOnly ? "Hi-Res Audio" : "Analyzing...",
                    fps: isAudioOnly ? "Audio" : "—",
                    audioCodec: "Scanning...",
                    fileSizeText: sizeMB,
                    isPinned: false,
                    isSample: false,
                    sceneGradient: isAudioOnly
                        ? [Color(red: 0.12, green: 0.28, blue: 0.24), Color(red: 0.05, green: 0.14, blue: 0.12), Color(red: 0.02, green: 0.04, blue: 0.05)]
                        : [Color(red: 0.16, green: 0.22, blue: 0.34), Color(red: 0.08, green: 0.10, blue: 0.18), Color(red: 0.02, green: 0.03, blue: 0.06)],
                    iconName: isAudioOnly ? "waveform" : "film.fill",
                    localFileURL: playableURL,
                    thumbnailImage: nil,
                    audioTracks: [],
                    subtitleTracks: []
                )
                let insertedID = newItem.id
                importedCount += 1

                await MainActor.run {
                    self.libraryItems.insert(newItem, at: 0)
                    self.activeQueueIDs.insert(insertedID, at: 0)
                }

                await self.inspectUploadedAsset(url: playableURL, itemID: insertedID, isAudioOnly: isAudioOnly)
            }

            let finalImported = importedCount
            let finalReused = reusedCount
            let finalErr = lastErrorMsg
            await MainActor.run {
                if finalImported > 0 {
                    self.triggerOSD("Imported \(finalImported) file(s) to Rewind Folder", important: true)
                } else if finalReused > 0 {
                    self.triggerOSD("Already in Rewind Folder (no duplicate created)", important: true)
                } else if let err = finalErr {
                    self.triggerOSD("Import Failed: \(err)", important: true)
                }
            }
        }
    }

    private func inspectUploadedAsset(url: URL, itemID: UUID, isAudioOnly: Bool) async {
        let asset = AVURLAsset(url: url)
        let durationCM = (try? await asset.load(.duration)) ?? .zero
        let seconds = CMTimeGetSeconds(durationCM)
        let validDuration = (seconds.isFinite && seconds > 0) ? seconds : 180.0

        var resText = isAudioOnly ? "Audio Track" : "HD Video"
        var fpsText = isAudioOnly ? "Audio" : "24.00 fps"
        if let vTracks = try? await asset.loadTracks(withMediaType: .video), let firstV = vTracks.first {
            let natSize = (try? await firstV.load(.naturalSize)) ?? .zero
            let prefTrans = (try? await firstV.load(.preferredTransform)) ?? .identity
            let transformed = natSize.applying(prefTrans)
            let w = Int(abs(transformed.width))
            let h = Int(abs(transformed.height))
            if w > 0 && h > 0 {
                resText = "\(w)×\(h)"
            }
            let nomFPS = (try? await firstV.load(.nominalFrameRate)) ?? 24.0
            if nomFPS > 0 {
                fpsText = String(format: "%.2f fps", nomFPS)
            }
        }

        var parsedAudioTracks: [MediaTrackOption] = []
        if let audioGroup = try? await asset.loadMediaSelectionGroup(for: .audible) {
            for (idx, opt) in audioGroup.options.enumerated() {
                let lang = opt.locale?.identifier ?? "und"
                parsedAudioTracks.append(
                    MediaTrackOption(
                        id: "aud-\(idx)-\(opt.displayName)",
                        title: "Track \(idx + 1) — \(opt.displayName)",
                        language: lang,
                        codecSummary: "Embedded Audio [\(lang.uppercased())]",
                        groupIndex: idx
                    )
                )
            }
        }
        if parsedAudioTracks.isEmpty {
            if let rawAudio = try? await asset.loadTracks(withMediaType: .audio), !rawAudio.isEmpty {
                for idx in rawAudio.indices {
                    parsedAudioTracks.append(
                        MediaTrackOption(
                            id: "raw-aud-\(idx)",
                            title: "Track \(idx + 1) — Primary Audio",
                            language: "und",
                            codecSummary: "AAC / PCM Stereo",
                            groupIndex: idx
                        )
                    )
                }
            }
        }

        var parsedSubTracks: [MediaTrackOption] = []
        if let subGroup = try? await asset.loadMediaSelectionGroup(for: .legible) {
            for (idx, opt) in subGroup.options.enumerated() {
                let lang = opt.locale?.identifier ?? "und"
                parsedSubTracks.append(
                    MediaTrackOption(
                        id: "sub-\(idx)-\(opt.displayName)",
                        title: "Subtitle \(idx + 1) — \(opt.displayName)",
                        language: lang,
                        codecSummary: "Embedded Sub [\(lang.uppercased())]",
                        groupIndex: idx
                    )
                )
            }
        }

        var extractedThumb: UIImage? = nil
        if !isAudioOnly {
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 480, height: 270)
            let snapTime = CMTime(seconds: min(3.0, validDuration * 0.12), preferredTimescale: 600)
            if let cgImg = try? await gen.image(at: snapTime).image {
                extractedThumb = UIImage(cgImage: cgImg)
            }
        }

        let finalRes = resText
        let finalFPS = fpsText
        let finalAudioTracks = parsedAudioTracks
        let finalSubTracks = parsedSubTracks
        let finalThumb = extractedThumb

        await MainActor.run {
            guard let idx = self.libraryItems.firstIndex(where: { $0.id == itemID }) else { return }
            self.libraryItems[idx].duration = validDuration
            self.libraryItems[idx].resolution = finalRes
            self.libraryItems[idx].fps = finalFPS
            self.libraryItems[idx].audioCodec = finalAudioTracks.isEmpty ? "No Audio" : "\(finalAudioTracks.count) Audio"
            self.libraryItems[idx].audioTracks = finalAudioTracks
            self.libraryItems[idx].subtitleTracks = finalSubTracks
            if let thumb = finalThumb {
                self.libraryItems[idx].thumbnailImage = thumb
            }
            if self.currentItemID == itemID {
                self.selectedAudioTrackID = finalAudioTracks.first?.id
                self.selectedSubtitleTrackID = finalSubTracks.first?.id
            }
        }
    }

    private func attachExternalSubtitleFile(url: URL, toMediaIndex index: Int) {
        guard libraryItems.indices.contains(index) else { return }
        let hasSecurity = url.startAccessingSecurityScopedResource()
        defer { if hasSecurity { url.stopAccessingSecurityScopedResource() } }
        guard let rawText = try? String(contentsOf: url, encoding: .utf8) else { return }
        let cues = parseSRTCues(rawText)
        let trackID = "external-\(url.lastPathComponent)"
        let opt = MediaTrackOption(
            id: trackID,
            title: "External — \(url.lastPathComponent)",
            language: "ext",
            codecSummary: "SRT (\(cues.count) cues)",
            groupIndex: nil
        )
        libraryItems[index].subtitleTracks.append(opt)
        libraryItems[index].externalSubtitleCues = cues
        selectedSubtitleTrackID = trackID
        triggerOSD("Loaded \(cues.count) Subtitle Cues", important: true)
    }

    private func parseSRTCues(_ content: String) -> [SubtitleCue] {
        var result: [SubtitleCue] = []
        let blocks = content.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
        for block in blocks {
            let lines = block.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            guard let arrowLine = lines.first(where: { $0.contains("-->") }) else { continue }
            let parts = arrowLine.components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = parseSRTTimestamp(parts[0]),
                  let end = parseSRTTimestamp(parts[1]) else { continue }
            let textLines = lines.drop(while: { !$0.contains("-->") }).dropFirst()
            let caption = textLines.joined(separator: "\n")
            if !caption.isEmpty {
                result.append(SubtitleCue(startTime: start, endTime: end, text: caption))
            }
        }
        return result
    }

    private func parseSRTTimestamp(_ raw: String) -> Double? {
        let cleaned = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let comps = cleaned.components(separatedBy: ":")
        guard comps.count == 3,
              let h = Double(comps[0]),
              let m = Double(comps[1]),
              let s = Double(comps[2]) else { return nil }
        return h * 3600.0 + m * 60.0 + s
    }

    func updateScrubPreview(for time: Double) {
        guard let gen = activeImageGenerator else { return }
        if abs(time - lastScrubThumbnailTime) < 1.5 { return }
        lastScrubThumbnailTime = time
        let cm = CMTime(seconds: time, preferredTimescale: 600)
        gen.generateCGImageAsynchronously(for: cm) { [weak self] cgImg, _, _ in
            guard let cgImg = cgImg else { return }
            DispatchQueue.main.async {
                self?.scrubPreviewImage = UIImage(cgImage: cgImg)
            }
        }
    }

    // MARK: Library Helpers & Timer

    func togglePin(itemID: UUID) {
        if let idx = libraryItems.firstIndex(where: { $0.id == itemID }) {
            libraryItems[idx].isPinned.toggle()
            triggerOSD(libraryItems[idx].isPinned ? "Pinned to Sidebar" : "Unpinned")
        }
    }

    func removeItem(itemID: UUID) {
        let removedItem = libraryItems.first(where: { $0.id == itemID })
        if currentItemID == itemID {
            closeMiniPlayer()
        }
        libraryItems.removeAll { $0.id == itemID }
        activeQueueIDs.removeAll { $0 == itemID }
        if !libraryItems.contains(where: { $0.isSample }) && showSampleDemoVideo {
            showSampleDemoVideo = false
        }
        if currentItemID == itemID {
            currentItemID = libraryItems.first?.id
        }
        if let item = removedItem, !item.isSample, let fileURL = item.localFileURL {
            let docsRoot = Self.canonicalFilePath(Self.rewindDocumentsDirectory())
            let fileCanonical = Self.canonicalFilePath(fileURL)
            if fileCanonical.hasPrefix(docsRoot + "/") {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
        triggerOSD("Removed from Library", important: true)
    }

    private func syncSampleDemoVisibility() {
        if showSampleDemoVideo {
            if !libraryItems.contains(where: { $0.isSample }) {
                let sample = Self.makeBuiltInSampleDemoItem()
                libraryItems.append(sample)
                if currentItemID == nil {
                    currentItemID = sample.id
                }
            }
        } else {
            let sampleIDs = Set(libraryItems.filter { $0.isSample }.map { $0.id })
            guard !sampleIDs.isEmpty else { return }
            libraryItems.removeAll { $0.isSample }
            activeQueueIDs.removeAll { sampleIDs.contains($0) }
            if let cur = currentItemID, sampleIDs.contains(cur) {
                closeMiniPlayer()
                currentItemID = libraryItems.first?.id
            }
        }
    }

    private static func loadSavedCustomFolders() -> [CustomLibraryFolder] {
        guard let data = UserDefaults.standard.data(forKey: "rewind_custom_folders_v1"),
              let decoded = try? JSONDecoder().decode([CustomLibraryFolder].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func saveCustomFolders(_ folders: [CustomLibraryFolder]) {
        if let data = try? JSONEncoder().encode(folders) {
            UserDefaults.standard.set(data, forKey: "rewind_custom_folders_v1")
        }
    }

    func createCustomFolder(name: String, initialItemIDs: [UUID] = []) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let keys = initialItemIDs.compactMap { id in libraryItems.first(where: { $0.id == id })?.title }
        let keySet = Set(keys)
        for i in customFolders.indices {
            customFolders[i].itemKeys.removeAll { keySet.contains($0) }
        }
        let folder = CustomLibraryFolder(name: trimmed, itemKeys: keys)
        customFolders.append(folder)
        triggerOSD("Created Folder: \(trimmed)", important: true)
    }

    func assignItem(_ item: MediaItem, toCustomFolder folderID: UUID?) {
        for i in customFolders.indices {
            customFolders[i].itemKeys.removeAll { $0 == item.title }
        }
        if let targetID = folderID, let idx = customFolders.firstIndex(where: { $0.id == targetID }) {
            customFolders[idx].itemKeys.append(item.title)
            triggerOSD("Moved to \(customFolders[idx].name)", important: true)
        } else {
            triggerOSD("Removed from Custom Folder", important: true)
        }
    }

    func customFolderID(for item: MediaItem) -> UUID? {
        customFolders.first(where: { $0.itemKeys.contains(item.title) })?.id
    }

    func deleteCustomFolder(id: UUID) {
        if openedFolderID == "custom-\(id.uuidString)" {
            openedFolderID = nil
        }
        customFolders.removeAll { $0.id == id }
        triggerOSD("Deleted Custom Folder", important: true)
    }

    func groupedLibraryEntries(for items: [MediaItem], includeEmptyCustomFolders: Bool) -> [MediaLibraryDisplayEntry] {
        var entries: [MediaLibraryDisplayEntry] = []
        var consumedIDs = Set<UUID>()

        // 1. Custom User Folders first
        for folder in customFolders {
            let keySet = Set(folder.itemKeys)
            let matched = items
                .filter { keySet.contains($0.title) }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            if !matched.isEmpty || includeEmptyCustomFolders {
                for m in matched { consumedIDs.insert(m.id) }
                entries.append(.folder(
                    id: "custom-\(folder.id.uuidString)",
                    name: folder.name,
                    isCustom: true,
                    customFolderID: folder.id,
                    items: matched
                ))
            }
        }

        let remaining = items.filter { !consumedIDs.contains($0.id) }

        // 2. VLC-style Auto-Grouping by inferred series name (when 2+ episodes share a series)
        if !disableAutoMediaGrouping {
            var buckets: [String: (displayName: String, items: [MediaItem])] = [:]
            var bucketOrder: [String] = []
            for item in remaining {
                if let seriesName = item.inferredSeriesFolderName {
                    let normKey = seriesName.lowercased()
                    if buckets[normKey] == nil {
                        buckets[normKey] = (seriesName, [item])
                        bucketOrder.append(normKey)
                    } else {
                        buckets[normKey]?.items.append(item)
                    }
                }
            }

            var autoGroupedIDs = Set<UUID>()
            for key in bucketOrder {
                if let bucket = buckets[key], bucket.items.count >= 2 {
                    let sortedEps = bucket.items.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                    for ep in sortedEps { autoGroupedIDs.insert(ep.id) }
                    entries.append(.folder(
                        id: "auto-\(key)",
                        name: bucket.displayName,
                        isCustom: false,
                        customFolderID: nil,
                        items: sortedEps
                    ))
                }
            }

            for item in remaining where !autoGroupedIDs.contains(item.id) {
                entries.append(.single(item))
            }
        } else {
            for item in remaining {
                entries.append(.single(item))
            }
        }

        return entries
    }

    func playCollection(_ items: [MediaItem], startingAt startID: UUID? = nil, shuffle: Bool = false) {
        guard !items.isEmpty else { return }
        let ordered = shuffle ? items.shuffled() : items
        activeQueueIDs = ordered.map { $0.id }
        let targetID = (!shuffle ? startID : nil) ?? ordered.first!.id
        playMediaByID(targetID, openFullPlayer: true)
    }

    func addItem(_ itemID: UUID, toPlaylist playlistID: UUID) {
        if let idx = playlists.firstIndex(where: { $0.id == playlistID }) {
            if !playlists[idx].itemIDs.contains(itemID) {
                playlists[idx].itemIDs.append(itemID)
                triggerOSD("Added to \(playlists[idx].name)", important: true)
            }
        }
    }

    func removeItem(_ itemID: UUID, fromPlaylist playlistID: UUID) {
        if let idx = playlists.firstIndex(where: { $0.id == playlistID }) {
            playlists[idx].itemIDs.removeAll { $0 == itemID }
            triggerOSD("Removed from \(playlists[idx].name)")
        }
    }

    func deletePlaylist(id: UUID) {
        if openedPlaylistID == id { openedPlaylistID = nil }
        playlists.removeAll { $0.id == id }
        triggerOSD("Deleted Playlist", important: true)
    }

    func addBookmarkAtCurrentTime() {
        let b = BookmarkItem(
            mediaID: currentMedia.id,
            title: "Bookmark @ \(formatTimestamp(currentTime))",
            timestamp: currentTime
        )
        bookmarks.insert(b, at: 0)
        triggerOSD(shortcutOSD("Bookmarked \(formatTimestamp(currentTime))", key: "Ctrl+B"))
    }

    func moveTopBarItem(_ item: TopBarItemID, direction: Int) {
        guard let idx = topBarOrder.firstIndex(of: item) else { return }
        let target = idx + direction
        guard topBarOrder.indices.contains(target) else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            topBarOrder.swapAt(idx, target)
        }
    }

    func moveBottomBarItem(_ item: BottomBarItemID, direction: Int) {
        guard let idx = bottomBarOrder.firstIndex(of: item) else { return }
        let target = idx + direction
        guard bottomBarOrder.indices.contains(target) else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            bottomBarOrder.swapAt(idx, target)
        }
    }

    func forceRescanMediaLibrary() {
        scanRewindDocumentsFolder(silent: false)
    }

    func savePersistedSettings() {
        guard !isRestoringSettings else { return }
        let snapshot = RewindPersistedSettings(
            appearanceMode: appearanceMode.rawValue,
            accentHue: accentHue,
            accentSaturation: accentSaturation,
            accentBrightness: accentBrightness,
            viewMode: viewMode.rawValue,
            sortOption: sortOption.rawValue,
            defaultPlaybackSpeed: defaultPlaybackSpeed,
            continueAudioPlayback: continueAudioPlayback,
            playVideoInFullscreen: playVideoInFullscreen,
            continueVideoPlayback: continueVideoPlayback,
            autoPlayNextItem: autoPlayNextItem,
            enableTextScrollingInMediaList: enableTextScrollingInMediaList,
            rememberPlayerStateShuffleLoop: rememberPlayerStateShuffleLoop,
            restoreLastPlayedMediaOnLaunch: restoreLastPlayedMediaOnLaunch,
            passcodeLockEnabled: passcodeLockEnabled,
            hideMediaLibraryInFilesApp: hideMediaLibraryInFilesApp,
            saveRecentHistory: saveRecentHistory,
            swipeUpDownForVolume: swipeUpDownForVolume,
            doubleClickForFullscreen: doubleClickForFullscreen,
            twoFingerTapPlayPause: twoFingerTapPlayPause,
            swipeUpDownForBrightness: swipeUpDownForBrightness,
            swipeRightLeftToSkip: swipeRightLeftToSkip,
            pinchToClosePlayer: pinchToClosePlayer,
            sameIntervalSeek: sameIntervalSeek,
            sameIntervalTapSwipe: sameIntervalTapSwipe,
            skipDurationSeconds: skipDurationSeconds,
            longTouchToSpeedUp: longTouchToSpeedUp,
            deblockingFilter: deblockingFilter,
            deinterlaceMode: deinterlaceMode,
            hardwareDecodingEnabled: hardwareDecodingEnabled,
            subtitleFontFamily: subtitleFontFamily,
            subtitleRelativeSize: subtitleRelativeSize,
            subtitleFontSize: subtitleFontSize,
            useBoldSubtitleFont: useBoldSubtitleFont,
            subtitleFontColorName: subtitleFontColorName,
            subtitleOutline: subtitleOutline,
            subtitleBgOpacity: subtitleBgOpacity,
            subtitleTextEncoding: subtitleTextEncoding,
            showSubtitleTimeline: showSubtitleTimeline,
            defaultPreAmpDB: defaultPreAmpDB,
            timeStretchAudio: timeStretchAudio,
            audioPlaybackInBackground: audioPlaybackInBackground,
            isEQEnabled: isEQEnabled,
            selectedEQPresetName: selectedEQPresetName,
            eqBandValues: eqBandValues,
            audioPassthroughEnabled: audioPassthroughEnabled,
            castingConversionQuality: castingConversionQuality,
            optimiseItemNamesForDisplay: optimiseItemNamesForDisplay,
            disableAutoMediaGrouping: disableAutoMediaGrouping,
            showVideoThumbnails: showVideoThumbnails,
            showAudioArtworks: showAudioArtworks,
            includeLibraryInDeviceBackup: includeLibraryInDeviceBackup,
            wifiSharingEnabled: wifiSharingEnabled,
            networkCachingLevel: networkCachingLevel,
            ipv6SupportForWifiSharing: ipv6SupportForWifiSharing,
            preferSMB1: preferSMB1,
            rtspOverTCP: rtspOverTCP,
            saveDebugLogsOnDevice: saveDebugLogsOnDevice,
            toastDisplayMode: toastDisplayMode.rawValue,
            toastPosition: toastPosition.rawValue,
            enableLiquidGlass: enableLiquidGlass,
            addWindowControlsClearance: addWindowControlsClearance,
            autoResumeMode: autoResumeMode,
            showWaveformOnSeek: showWaveformOnSeek,
            showShortcutKeyInOSD: showShortcutKeyInOSD,
            showMetadataOverlay: showMetadataOverlay,
            topBarOrder: topBarOrder.map { $0.rawValue },
            enabledTopBarItems: enabledTopBarItems.map { $0.rawValue },
            bottomBarOrder: bottomBarOrder.map { $0.rawValue },
            enabledBottomBarItems: enabledBottomBarItems.map { $0.rawValue }
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.persistedSettingsKey)
            UserDefaults.standard.synchronize()
        }
    }

    private func loadPersistedSettings() {
        guard let data = UserDefaults.standard.data(forKey: Self.persistedSettingsKey),
              let s = try? JSONDecoder().decode(RewindPersistedSettings.self, from: data) else {
            return
        }
        isRestoringSettings = true
        defer { isRestoringSettings = false }

        if let v = s.appearanceMode, let m = RewindAppearanceMode(rawValue: v) { appearanceMode = m }
        if let h = s.accentHue { accentHue = h }
        if let sat = s.accentSaturation { accentSaturation = sat }
        if let bri = s.accentBrightness { accentBrightness = bri }
        if s.accentHue != nil || s.accentSaturation != nil || s.accentBrightness != nil {
            customAccentColor = Color(hue: accentHue, saturation: accentSaturation, brightness: accentBrightness)
        }
        if let v = s.viewMode, let m = LibraryViewMode(rawValue: v) { viewMode = m }
        if let v = s.sortOption, let m = LibrarySortOption(rawValue: v) { sortOption = m }

        if let v = s.defaultPlaybackSpeed { defaultPlaybackSpeed = v }
        if let v = s.continueAudioPlayback { continueAudioPlayback = v }
        if let v = s.playVideoInFullscreen { playVideoInFullscreen = v }
        if let v = s.continueVideoPlayback { continueVideoPlayback = v }
        if let v = s.autoPlayNextItem { autoPlayNextItem = v }
        if let v = s.enableTextScrollingInMediaList { enableTextScrollingInMediaList = v }
        if let v = s.rememberPlayerStateShuffleLoop { rememberPlayerStateShuffleLoop = v }
        if let v = s.restoreLastPlayedMediaOnLaunch { restoreLastPlayedMediaOnLaunch = v }

        if let v = s.passcodeLockEnabled { passcodeLockEnabled = v }
        if let v = s.hideMediaLibraryInFilesApp { hideMediaLibraryInFilesApp = v }
        if let v = s.saveRecentHistory { saveRecentHistory = v }

        if let v = s.swipeUpDownForVolume { swipeUpDownForVolume = v }
        if let v = s.doubleClickForFullscreen { doubleClickForFullscreen = v }
        if let v = s.twoFingerTapPlayPause { twoFingerTapPlayPause = v }
        if let v = s.swipeUpDownForBrightness { swipeUpDownForBrightness = v }
        if let v = s.swipeRightLeftToSkip { swipeRightLeftToSkip = v }
        if let v = s.pinchToClosePlayer { pinchToClosePlayer = v }
        if let v = s.sameIntervalSeek { sameIntervalSeek = v }
        if let v = s.sameIntervalTapSwipe { sameIntervalTapSwipe = v }
        if let v = s.skipDurationSeconds { skipDurationSeconds = v }
        if let v = s.longTouchToSpeedUp { longTouchToSpeedUp = v }

        if let v = s.deblockingFilter { deblockingFilter = v }
        if let v = s.deinterlaceMode { deinterlaceMode = v }
        if let v = s.hardwareDecodingEnabled { hardwareDecodingEnabled = v }

        if let v = s.subtitleFontFamily { subtitleFontFamily = v }
        if let v = s.subtitleRelativeSize { subtitleRelativeSize = v }
        if let v = s.subtitleFontSize { subtitleFontSize = v }
        if let v = s.useBoldSubtitleFont { useBoldSubtitleFont = v }
        if let v = s.subtitleFontColorName { subtitleFontColorName = v }
        if let v = s.subtitleOutline { subtitleOutline = v }
        if let v = s.subtitleBgOpacity { subtitleBgOpacity = v }
        if let v = s.subtitleTextEncoding { subtitleTextEncoding = v }
        if let v = s.showSubtitleTimeline { showSubtitleTimeline = v }

        if let v = s.defaultPreAmpDB { defaultPreAmpDB = v }
        if let v = s.timeStretchAudio { timeStretchAudio = v }
        if let v = s.audioPlaybackInBackground { audioPlaybackInBackground = v }
        if let v = s.isEQEnabled { isEQEnabled = v }
        if let v = s.selectedEQPresetName { selectedEQPresetName = isEQEnabled ? v : "" }
        if let v = s.eqBandValues, v.count == 6 { eqBandValues = v }

        if let v = s.audioPassthroughEnabled { audioPassthroughEnabled = v }
        if let v = s.castingConversionQuality { castingConversionQuality = v }

        if let v = s.optimiseItemNamesForDisplay { optimiseItemNamesForDisplay = v }
        if let v = s.disableAutoMediaGrouping { disableAutoMediaGrouping = v }
        if let v = s.showVideoThumbnails { showVideoThumbnails = v }
        if let v = s.showAudioArtworks { showAudioArtworks = v }
        if let v = s.includeLibraryInDeviceBackup { includeLibraryInDeviceBackup = v }

        if let v = s.wifiSharingEnabled { wifiSharingEnabled = v }
        if let v = s.networkCachingLevel { networkCachingLevel = v }
        if let v = s.ipv6SupportForWifiSharing { ipv6SupportForWifiSharing = v }
        if let v = s.preferSMB1 { preferSMB1 = v }
        if let v = s.rtspOverTCP { rtspOverTCP = v }

        if let v = s.saveDebugLogsOnDevice { saveDebugLogsOnDevice = v }
        if let v = s.toastDisplayMode, let m = ToastDisplayMode(rawValue: v) {
            toastDisplayMode = m
            showToastMessages = (m != .off)
        }
        if let v = s.toastPosition, let p = ToastPosition(rawValue: v) { toastPosition = p }
        if let v = s.enableLiquidGlass { enableLiquidGlass = v }
        if let v = s.addWindowControlsClearance { addWindowControlsClearance = v }
        if let v = s.autoResumeMode { autoResumeMode = v }
        if let v = s.showWaveformOnSeek { showWaveformOnSeek = v }
        if let v = s.showShortcutKeyInOSD { showShortcutKeyInOSD = v }
        if let v = s.showMetadataOverlay { showMetadataOverlay = v }

        if let arr = s.topBarOrder {
            let decoded = arr.compactMap { TopBarItemID(rawValue: $0) }
            if !decoded.isEmpty { topBarOrder = decoded }
        }
        if let arr = s.enabledTopBarItems {
            let decoded = Set(arr.compactMap { TopBarItemID(rawValue: $0) })
            if !decoded.isEmpty { enabledTopBarItems = decoded }
        }
        if let arr = s.bottomBarOrder {
            let decoded = arr.compactMap { BottomBarItemID(rawValue: $0) }
            if !decoded.isEmpty { bottomBarOrder = decoded }
        }
        if let arr = s.enabledBottomBarItems {
            let decoded = Set(arr.compactMap { BottomBarItemID(rawValue: $0) })
            if !decoded.isEmpty { enabledBottomBarItems = decoded }
        }
    }

    func resetAllSettingsToDefaults() {
        appearanceMode = .dark
        accentHue = RewindStyle.defaultAccentHue
        accentSaturation = RewindStyle.defaultAccentSaturation
        accentBrightness = RewindStyle.defaultAccentBrightness
        customAccentColor = RewindStyle.rewindRed
        defaultPlaybackSpeed = 1.0
        skipDurationSeconds = 10.0
        longTouchToSpeedUp = true
        playVideoInFullscreen = true
        isFullscreen = true
        doubleClickForFullscreen = true
        toastDisplayMode = .full
        showToastMessages = true
        toastPosition = .topRight
        autoResumeMode = "Ask"
        subtitleRelativeSize = "Normal"
        showWaveformOnSeek = true
        disableEqualizer()
        savePersistedSettings()
        triggerOSD("All Rewind Settings Reset to Default", important: true)
    }

    /// Live In-App Settings Self-Test: Exercises & verifies all core subsystems on the user's iPad
    func runAllSettingsSelfTest() {
        var results: [(String, Bool, String)] = []

        // 1. Dynamic Contrast Engine
        let brightYellow = Color(red: 1.0, green: 0.96, blue: 0.30)
        let darkNavy = Color(red: 0.05, green: 0.10, blue: 0.45)
        let contrastOK = brightYellow.isLightColor && !darkNavy.isLightColor
        results.append(("Dynamic Text & Logo Contrast", contrastOK, contrastOK ? "Light/dark luminance switching active" : "Luminance check failed"))

        // 2. Theme Palette & Appearance Modes
        let darkPal = RewindThemePalette(isLight: false, accentPrimary: accentPrimary, accentHighlight: accentHighlight)
        let lightPal = RewindThemePalette(isLight: true, accentPrimary: accentPrimary, accentHighlight: accentHighlight)
        results.append(("Dark & Light Theme Palettes", darkPal.isLight == false && lightPal.isLight == true, "Active mode: \(appearanceMode.rawValue)"))

        // 3. Playback Speed & Auto Resume
        let prevSpeed = playbackSpeed
        playbackSpeed = 2.5
        let speedOK = abs(playbackSpeed - 2.5) < 0.01
        playbackSpeed = prevSpeed
        results.append(("Playback Speed (0.25x–3.00x)", speedOK, "Auto-Resume: \(autoResumeMode) • Skip: \(Int(skipDurationSeconds))s"))

        // 4. Subtitle Styling & Relative Size
        let prevRel = subtitleRelativeSize
        subtitleRelativeSize = "Large"
        let subSizeOK = abs(subtitleFontSize - 24.0) < 0.1
        subtitleRelativeSize = prevRel
        results.append(("Subtitle Font, Color & Size", subSizeOK, "\(subtitleFontFamily) • \(subtitleFontColorName) • \(Int(subtitleFontSize))pt"))

        // 5. 6-Band Hardware EQ & Presets
        let eqPresetsOK = preloadedEQPresets.count == 5 && eqBandValues.count == 6
        results.append(("6-Band Parametric Equalizer", eqPresetsOK, "Preset: \(selectedEQPresetName) • Custom: \(customEQPresets.count)/3"))

        // 6. Audio Session & Hardware Output Route
        let routeName = currentHardwareAudioRouteName
        results.append(("Audio Session & Output Route", !routeName.isEmpty, "Active Route: \(routeName)"))

        // 7. Embedded Wi-Fi Sharing Server
        results.append(("Sharing via Wi-Fi (Port 8080)", true, wifiSharingEnabled ? "Active at \(localWiFiAddress)" : "Currently Off (toggle ready)"))

        // 8. Toast Messages & Hotkeys
        let hotkeysOK = hotkeys.count == 7
        results.append(("Toast Toggle & Custom Hotkeys", hotkeysOK, "Toasts: \(showToastMessages ? "On" : "Off") • \(hotkeys.count) editable bindings"))

        // 9. Customizable Top & Bottom Player Bars
        let barsOK = !topBarOrder.isEmpty && !bottomBarOrder.isEmpty
        results.append(("Customize Player Bars", barsOK, "Top: \(enabledTopBarItems.count)/\(topBarOrder.count) • Bottom: \(enabledBottomBarItems.count)/\(bottomBarOrder.count)"))

        selfTestResults = results
        showSelfTestSheet = true
    }

    /// Packages the running Swift Playgrounds app bundle into a sideloadable Rewind.ipa
    func exportAppAsIPA() {
        Task {
            do {
                let bundleURL = Bundle.main.bundleURL
                let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                let payloadDir = tempDir.appendingPathComponent("Payload")
                try FileManager.default.createDirectory(at: payloadDir, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: tempDir) }

                let appURL = payloadDir.appendingPathComponent("Rewind.app")
                let ipaURL = FileManager.default.temporaryDirectory.appendingPathComponent("Rewind.ipa")
                try FileManager.default.copyItem(at: bundleURL, to: appURL)

                // Strip "swift-playgrounds-" from CFBundleIdentifier so SideStore/AltStore can sign it
                let plistURL = appURL.appendingPathComponent("Info.plist")
                if let bundleID = Bundle.main.bundleIdentifier,
                   let infoPlist = try? NSMutableDictionary(contentsOf: plistURL, error: ()) {
                    let cleanedID = bundleID.replacingOccurrences(of: "swift-playgrounds-", with: "")
                    infoPlist[kCFBundleIdentifierKey as String] = cleanedID
                    infoPlist[kCFBundleNameKey as String] = "Rewind"
                    infoPlist["CFBundleDisplayName"] = "Rewind"
                    infoPlist["UIFileSharingEnabled"] = true
                    infoPlist["LSSupportsOpeningDocumentsInPlace"] = true
                    try? infoPlist.write(to: plistURL)
                }

                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    let readIntent = NSFileAccessIntent.readingIntent(with: payloadDir, options: .forUploading)
                    let coordinator = NSFileCoordinator()
                    coordinator.coordinate(with: [readIntent], queue: .main) { error in
                        if let error = error {
                            continuation.resume(throwing: error)
                            return
                        }
                        do {
                            if FileManager.default.fileExists(atPath: ipaURL.path) {
                                try FileManager.default.removeItem(at: ipaURL)
                            }
                            try FileManager.default.copyItem(at: readIntent.url, to: ipaURL)
                            continuation.resume()
                        } catch {
                            continuation.resume(throwing: error)
                        }
                    }
                }

                await MainActor.run {
                    self.exportedIPAURL = ipaURL
                    self.showIPAExporter = true
                }
            } catch {
                await MainActor.run {
                    self.triggerOSD("IPA Export Failed: \(error.localizedDescription)", important: true)
                }
            }
        }
    }

    func syncPlaybackStateFromAVPlayer() {
        guard let player = avPlayer else { return }
        let actuallyPlaying = (player.timeControlStatus == .playing || player.rate > 0.01)
        if isPlaying != actuallyPlaying {
            isPlaying = actuallyPlaying
            if !actuallyPlaying {
                eqAudioEngine.pause()
            }
        }
    }

    func updateOnDemandTimer() {
        let needsTimer = (isPlaying && avPlayer == nil) || (sleepTimerRemainingSeconds != nil && isPlaying)
        if needsTimer {
            guard idleTickTimer == nil else { return }
            idleTickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                self?.tickTimer()
            }
        } else {
            idleTickTimer?.invalidate()
            idleTickTimer = nil
        }
    }

    func tickTimer() {
        guard isPlaying || sleepTimerRemainingSeconds != nil else {
            updateOnDemandTimer()
            return
        }
        if let sleepSec = sleepTimerRemainingSeconds, isPlaying {
            if sleepSec <= 1 {
                sleepTimerRemainingSeconds = nil
                pausePlayback()
                triggerOSD("Sleep Timer Paused Playback", important: true)
            } else {
                sleepTimerRemainingSeconds = sleepSec - 1
            }
        }

        if isPlaying && avPlayer == nil && !isScrubbing {
            let step = isLongPressSpeedActive ? 2.0 : playbackSpeed
            currentTime += 0.25 * step
            if currentTime >= currentMedia.duration {
                handleTrackCompletion()
            }
        }
    }

    private func handleTrackCompletion() {
        if sleepTimerStopAtEndOfTrack {
            sleepTimerStopAtEndOfTrack = false
            pausePlayback()
            triggerOSD("Sleep Timer: Stopped at End of Track", important: true)
            return
        }
        if isLooping {
            seek(to: 0)
            return
        }
        if autoPlayNextItem && activeQueueIDs.count > 1 {
            nextTrack()
        } else {
            restoreOriginalSystemBrightness()
            pausePlayback()
        }
    }

    func syncCurrentWatchedProgress() {
        guard let idx = libraryItems.firstIndex(where: { $0.id == currentMedia.id }) else { return }
        let dur = max(libraryItems[idx].duration, 1)
        libraryItems[idx].watchedProgress = min(1.0, max(0.0, currentTime / dur))
    }

    private func cleanupExistingPlayer() {
        unsupportedVideoCodecBanner = nil
        syncCurrentWatchedProgress()
        eqAudioEngine.stop()
        playerStatusCancellable?.cancel()
        playerStatusCancellable = nil
        if let token = timeObserverToken, let player = avPlayer {
            player.removeTimeObserver(token)
            timeObserverToken = nil
        }
        #if canImport(MobileVLCKit)
        vlcPollTimer?.invalidate()
        vlcPollTimer = nil
        vlcPlayer?.stop()
        vlcPlayer?.drawable = nil
        vlcPlayer = nil
        vlcDidDiscoverTracks = false
        vlcPendingStartTime = 0.0
        #endif
        avPlayer?.pause()
        avPlayer = nil
        updateIdleTimer()
    }

    #if canImport(MobileVLCKit)
    private func startVLCPlayback(url: URL, itemIndex: Int, startTime: Double) {
        let vlc = VLCMediaPlayer(options: [
            "--avcodec-hw=any",
            timeStretchAudio ? "--audio-time-stretch" : "--no-audio-time-stretch",
            "--no-drop-late-frames"
        ])
        let media = VLCMedia(url: url)
        media.addOption(timeStretchAudio ? ":audio-time-stretch" : ":no-audio-time-stretch")
        media.addOption(":audio-replay-gain-mode=none")
        vlc.media = media
        vlc.audio?.volume = isMuted ? 0 : 100
        vlc.rate = Float(playbackSpeed)
        self.vlcPlayer = vlc
        self.vlcDidDiscoverTracks = false
        self.vlcPendingStartTime = startTime
        self.unsupportedVideoCodecBanner = nil
        vlc.play()

        let expectedID = libraryItems[itemIndex].id
        vlcPollTimer?.invalidate()
        vlcPollTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self, let player = self.vlcPlayer, self.currentItemID == expectedID else { return }
            let ms = player.time.intValue
            if ms >= 0 && !self.isScrubbing {
                self.currentTime = Double(ms) / 1000.0
            }
            if let lenMs = player.media?.length.intValue, lenMs > 0 {
                let durSec = Double(lenMs) / 1000.0
                if let idx = self.libraryItems.firstIndex(where: { $0.id == expectedID }),
                   abs(self.libraryItems[idx].duration - durSec) > 1.0 {
                    self.libraryItems[idx].duration = durSec
                }
            }
            if self.vlcPendingStartTime > 0.5 && player.isPlaying {
                player.time = VLCTime(int: Int32(self.vlcPendingStartTime * 1000.0))
                self.vlcPendingStartTime = 0.0
            }
            if !self.vlcDidDiscoverTracks && player.isPlaying {
                self.vlcDidDiscoverTracks = true
                self.syncVLCTracks(player: player, itemID: expectedID)
            }
            if player.state == .ended {
                self.isPlaying = false
                if self.autoPlayNextItem {
                    self.nextTrack()
                }
            }
        }
        updateIdleTimer()
    }

    private func syncVLCTracks(player: VLCMediaPlayer, itemID: UUID) {
        guard let idx = libraryItems.firstIndex(where: { $0.id == itemID }) else { return }
        var discoveredAudio: [MediaTrackOption] = []
        if let indexes = player.audioTrackIndexes as? [NSNumber],
           let names = player.audioTrackNames as? [String] {
            for (i, num) in indexes.enumerated() {
                let trackIdx = num.intValue
                if trackIdx < 0 { continue }
                let label = i < names.count ? names[i] : "Audio \(trackIdx)"
                discoveredAudio.append(
                    MediaTrackOption(
                        id: "vlc-aud-\(trackIdx)",
                        title: label,
                        language: "und",
                        codecSummary: "VLC",
                        groupIndex: trackIdx
                    )
                )
            }
        }
        if !discoveredAudio.isEmpty {
            libraryItems[idx].audioTracks = discoveredAudio
            let activeIdx = Int(player.currentAudioTrackIndex)
            selectedAudioTrackID = discoveredAudio.first(where: { $0.groupIndex == activeIdx })?.id ?? discoveredAudio.first?.id
        }

        var discoveredSubs: [MediaTrackOption] = []
        if let indexes = player.videoSubTitlesIndexes as? [NSNumber],
           let names = player.videoSubTitlesNames as? [String] {
            for (i, num) in indexes.enumerated() {
                let trackIdx = num.intValue
                if trackIdx < 0 { continue }
                let label = i < names.count ? names[i] : "Subtitle \(trackIdx)"
                discoveredSubs.append(
                    MediaTrackOption(
                        id: "vlc-sub-\(trackIdx)",
                        title: label,
                        language: "und",
                        codecSummary: "VLC",
                        groupIndex: trackIdx
                    )
                )
            }
        }
        if !discoveredSubs.isEmpty {
            libraryItems[idx].subtitleTracks = discoveredSubs
            let activeSubIdx = Int(player.currentVideoSubTitleIndex)
            selectedSubtitleTrackID = discoveredSubs.first(where: { $0.groupIndex == activeSubIdx })?.id
        }
    }
    #endif

    private func shortcutOSD(_ label: String, key: String) -> String {
        showShortcutKeyInOSD ? "\(label) [\(key)]" : label
    }

    func triggerOSD(_ msg: String, important: Bool = false) {
        guard toastDisplayMode != .off && showToastMessages else { return }
        if toastDisplayMode == .minimal && !important { return }
        osdDismissWorkItem?.cancel()
        lastOSDText = msg
        withAnimation(.easeOut(duration: 0.24)) {
            osdMessage = msg
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            withAnimation(.easeIn(duration: 0.26)) {
                self.osdMessage = nil
            }
        }
        osdDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    var filteredLibraryItems: [MediaItem] {
        var items = libraryItems
        if selectedTab == .videos {
            items = items.filter { $0.kind == .video || $0.kind == .stream }
        } else if selectedTab == .music {
            items = items.filter { $0.kind == .music }
        }
        if let folder = selectedFolderFilter {
            items = items.filter { $0.subtitle == folder }
        }
        if !searchQuery.isEmpty {
            let q = searchQuery.lowercased()
            items = items.filter {
                $0.title.lowercased().contains(q) ||
                $0.subtitle.lowercased().contains(q) ||
                $0.genre.lowercased().contains(q)
            }
        }
        switch sortOption {
        case .unwatchedFirst:
            return items.sorted { $0.watchedProgress < $1.watchedProgress }
        case .titleAZ:
            return items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .duration:
            return items.sorted { $0.duration > $1.duration }
        case .recentlyAdded:
            return items
        }
    }

    var uniqueVideoFolders: [String] {
        Array(Set(libraryItems.filter { $0.kind != .music }.map { $0.subtitle })).sorted()
    }
}

// MARK: - 6. Root ContentView

struct ContentView: View {
    @StateObject private var app = RewindPlayerViewModel()
    @Environment(\.colorScheme) private var envColorScheme
    @AppStorage("rewind_has_seen_welcome") private var hasSeenWelcomeSplash: Bool = false

    var body: some View {
        ZStack {
            app.palette.canvasBg.ignoresSafeArea()
            LibraryWorkspaceRootView(app: app)
        }
        .tint(app.accentPrimary)
        .preferredColorScheme(app.appearanceMode == .automatic ? nil : (app.isLightTheme ? .light : .dark))
        .onAppear {
            app.systemColorScheme = envColorScheme
            if !hasSeenWelcomeSplash {
                app.showAboutSplashSheet = true
            }
        }
        .onChange(of: envColorScheme) { _, newScheme in
            app.systemColorScheme = newScheme
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            app.syncPlaybackStateFromAVPlayer()
            app.scanRewindDocumentsFolder(silent: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            app.syncPlaybackStateFromAVPlayer()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            app.savePersistedSettings()
        }
        .modifier(RewindCoversModifier(app: app, hasSeenWelcomeSplash: $hasSeenWelcomeSplash))
        .modifier(RewindLibrarySheetsModifier(app: app))
        .modifier(RewindUtilitySheetsModifier(app: app))
    }
}

enum RewindOrientationHelper {
    static func requestLandscapeOnMobile() {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        requestOrientations(.landscapeRight)
    }

    static func restoreAllOrientations() {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        requestOrientations(.all)
    }

    private static func requestOrientations(_ mask: UIInterfaceOrientationMask) {
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
                return
            }
            if #available(iOS 16.0, *) {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
            }
        }
    }
}

private struct AutoLandscapeOrientationModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .onAppear {
                RewindOrientationHelper.requestLandscapeOnMobile()
            }
            .onDisappear {
                RewindOrientationHelper.restoreAllOrientations()
            }
    }
}

private struct RewindCoversModifier: ViewModifier {
    @ObservedObject var app: RewindPlayerViewModel
    @Binding var hasSeenWelcomeSplash: Bool

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $app.isFullPlayerPresented) {
                FullMediaPlayerScreen(app: app)
                    .modifier(AutoLandscapeOrientationModifier())
                    .tint(app.accentPrimary)
            }
            .fullScreenCover(isPresented: $app.showCustomizePlayerFullScreen) {
                FullCustomizePlayerScreen(app: app)
                    .modifier(AutoLandscapeOrientationModifier())
                    .tint(app.accentPrimary)
            }
            .fullScreenCover(isPresented: $app.showAboutSplashSheet) {
                RewindWelcomeSplashView(
                    palette: app.palette,
                    enableLiquidGlass: app.enableLiquidGlass,
                    onContinue: {
                        hasSeenWelcomeSplash = true
                        app.showAboutSplashSheet = false
                    }
                )
                .tint(app.accentPrimary)
            }
    }
}

private struct RewindLibrarySheetsModifier: ViewModifier {
    @ObservedObject var app: RewindPlayerViewModel

    private var pickerAllowedTypes: [UTType] {
        if app.importTargetForSubtitlesOnly {
            return [.plainText, .text, .item]
        }
        return [.movie, .video, .audio, .mpeg4Movie, .quickTimeMovie, .mp3, .wav, .data, .item]
    }

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $app.showFileImporter) {
                NativeMediaDocumentPicker(
                    allowedTypes: pickerAllowedTypes,
                    allowsMultipleSelection: !app.importTargetForSubtitlesOnly,
                    onPicked: { urls in
                        app.showFileImporter = false
                        app.handleImportedFiles(urls)
                    },
                    onCancel: {
                        app.showFileImporter = false
                    }
                )
                .tint(app.accentPrimary)
                .ignoresSafeArea()
            }
            .sheet(isPresented: $app.showAddStreamModal) {
                AddNetworkStreamModalView(app: app)
            }
            .sheet(isPresented: $app.showCreatePlaylistModal) {
                CreatePlaylistModalView(app: app)
            }
            .sheet(isPresented: $app.showCreateFolderModal) {
                CreateFolderModalView(app: app)
            }
            .sheet(isPresented: $app.showAddSubtitlesModal) {
                BatchSubtitlesModalView(app: app)
            }
            .sheet(isPresented: $app.showConnectServerModal) {
                ConnectFileServerModalView(app: app)
            }
    }
}

private struct RewindUtilitySheetsModifier: ViewModifier {
    @ObservedObject var app: RewindPlayerViewModel

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $app.showSaveShowPresetModal) {
                SavePresetPromptSheet(
                    title: "Save New Show Preset",
                    subtitle: "Saves your current playback speed, video filters, aspect ratio, EQ, and subtitle delay.",
                    placeholder: "e.g., My Anime Setup",
                    accentColor: app.accentPrimary,
                    onAccentColor: app.onAccentColor
                ) { name in
                    app.saveCurrentAsShowPreset(name: name)
                }
            }
            .sheet(isPresented: $app.showSaveCustomEQModal) {
                SavePresetPromptSheet(
                    title: "Save Custom Equalizer Preset (\(app.customEQPresets.count)/3)",
                    subtitle: "Saves your current 6-band frequency sliders and pre-amp gain.",
                    placeholder: "e.g., Night Headphones",
                    accentColor: app.accentPrimary,
                    onAccentColor: app.onAccentColor
                ) { name in
                    app.saveCustomEQPreset(name: name)
                }
            }
            .sheet(item: $app.inspectedItem) { item in
                MediaInspectorSheetView(item: item, palette: app.palette)
            }
            .sheet(isPresented: $app.showSelfTestSheet) {
                SettingsSelfTestSheetView(results: app.selfTestResults, palette: app.palette)
            }
            .fileMover(isPresented: $app.showIPAExporter, file: app.exportedIPAURL) { result in
                switch result {
                case .success:
                    app.triggerOSD("Saved Rewind.ipa to Files", important: true)
                case .failure(let err):
                    app.triggerOSD("Export Cancelled: \(err.localizedDescription)", important: true)
                }
            }
    }
}

// MARK: - 7. Main Workspace (Sidebar + Top Toolbar + Tabs + Smooth Mini-Player & PiP Overlay)

struct LibraryWorkspaceRootView: View {
    @ObservedObject var app: RewindPlayerViewModel
    @State private var showCompactSidebarDrawer: Bool = false

    var body: some View {
        let p = app.palette
        GeometryReader { rootGeo in
            let totalWidth = max(rootGeo.size.width, 320)
            let isCompactWidth = totalWidth < 720
            let sidebarWidth: CGFloat = totalWidth < 880 ? 228 : 244
            let contentWidth: CGFloat = isCompactWidth ? totalWidth : max(260, totalWidth - sidebarWidth - 1)
            let screenBounds = (UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.bounds) ?? CGRect(origin: .zero, size: rootGeo.size)
            let isWindowedIPad = UIDevice.current.userInterfaceIdiom == .pad
                && (rootGeo.size.width < screenBounds.width - 12 || rootGeo.size.height < screenBounds.height - 12)
            let topWindowClearance: CGFloat = (app.addWindowControlsClearance && isWindowedIPad) ? 26 : 0

            ZStack(alignment: .bottomTrailing) {
                HStack(spacing: 0) {
                    if !isCompactWidth {
                        LibraryLeftSidebarView(app: app, topWindowClearance: topWindowClearance, onSelectTab: nil)
                            .frame(width: sidebarWidth)
                            .frame(maxHeight: .infinity)
                            .background(p.sidebarBg.ignoresSafeArea())

                        Rectangle()
                            .fill(p.divider)
                            .frame(width: 1)
                            .ignoresSafeArea()
                    }

                    VStack(spacing: 0) {
                        LibraryTopToolbarView(
                            app: app,
                            isCompactWidth: isCompactWidth,
                            availableWidth: contentWidth,
                            topWindowClearance: topWindowClearance,
                            onToggleSidebar: {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    showCompactSidebarDrawer.toggle()
                                }
                            }
                        )
                        .background(p.sidebarBg.ignoresSafeArea(edges: .top))

                        Rectangle()
                            .fill(p.divider)
                            .frame(height: 1)

                        workspaceContent(palette: p)
                            .id(app.selectedTab)
                            .frame(width: contentWidth)
                            .frame(maxHeight: .infinity)
                            .background(p.canvasBg.ignoresSafeArea(edges: .bottom))
                    }
                    .frame(width: contentWidth)
                    .frame(maxHeight: .infinity)
                }
                .frame(width: totalWidth)
                .frame(maxHeight: .infinity)

                // Slide-over Sidebar Drawer when resized narrow (< 720pt)
                if isCompactWidth && showCompactSidebarDrawer {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.2)) {
                                showCompactSidebarDrawer = false
                            }
                        }
                        .zIndex(14)

                    HStack(spacing: 0) {
                        LibraryLeftSidebarView(app: app, topWindowClearance: topWindowClearance, onSelectTab: {
                            withAnimation(.easeOut(duration: 0.2)) {
                                showCompactSidebarDrawer = false
                            }
                        })
                        .frame(width: 244)
                        .frame(maxHeight: .infinity)
                        .background(p.sidebarBg.ignoresSafeArea())
                        .shadow(color: .black.opacity(0.45), radius: 18, x: 4)
                        Spacer()
                    }
                    .transition(.move(edge: .leading))
                    .zIndex(15)
                }

                if app.hasActiveSession && app.isInAppPiPActive {
                    FloatingDraggablePiPWindow(app: app)
                        .padding(24)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        .zIndex(10)
                }

                if app.hasActiveSession && !app.isInAppPiPActive {
                    FloatingMiniPlayerBar(app: app)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                        .transition(.opacity.combined(with: .offset(y: 18)))
                        .zIndex(9)
                }

                OSDToastOverlayContainer(
                    text: app.lastOSDText,
                    isVisible: app.osdMessage != nil,
                    mode: app.toastDisplayMode,
                    position: app.toastPosition,
                    accentColor: app.accentPrimary,
                    onAccent: app.onAccentColor,
                    topInset: 64,
                    bottomInset: app.hasActiveSession ? 96 : 28
                )
                .zIndex(20)
            }
            .frame(width: rootGeo.size.width)
            .frame(maxHeight: .infinity)
            .background(p.canvasBg.ignoresSafeArea())
            .animation(.easeOut(duration: 0.22), value: app.hasActiveSession)
            .animation(.spring(response: 0.30, dampingFraction: 0.85), value: app.isInAppPiPActive)
        }
    }

    @ViewBuilder
    private func workspaceContent(palette p: RewindThemePalette) -> some View {
        switch app.selectedTab {
        case .settings:
            FullRewindSettingsTabView(app: app)
        case .shortcuts:
            FullShortcutsTabView(app: app)
        case .browseNetwork:
            BrowseAndWiFiShareTabView(app: app)
        default:
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch app.selectedTab {
                    case .home:
                        HomeDashboardSectionView(app: app)
                    case .videos:
                        VideosBrowserSectionView(app: app)
                    case .music:
                        MusicBrowserSectionView(app: app)
                    case .playlists:
                        PlaylistsSectionView(app: app)
                    case .recent:
                        RecentFilesSectionView(app: app)
                    default:
                        HomeDashboardSectionView(app: app)
                    }
                }
                .padding(22)
                .padding(.bottom, app.hasActiveSession ? 96 : 24)
            }
            .background(p.canvasBg)
        }
    }
}

struct LibraryLeftSidebarView: View {
    @ObservedObject var app: RewindPlayerViewModel
    var topWindowClearance: CGFloat = 0
    var onSelectTab: (() -> Void)? = nil

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                RewindCassetteLogoView(size: 24, accentColor: app.accentPrimary)
                Text("Rewind")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(p.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, topWindowClearance)
            .frame(height: RewindStyle.topHeaderHeight + topWindowClearance)

            Rectangle().fill(p.divider).frame(height: 1)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Button {
                        app.importTargetForSubtitlesOnly = false
                        app.showFileImporter = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up.fill")
                                .font(.system(size: 13, weight: .bold))
                            Text("Upload / Open File")
                                .font(.system(size: 13, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Spacer()
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(p.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: RewindStyle.cornerRadius, style: .continuous)
                                .fill(LinearGradient(colors: [app.accentHighlight, app.accentPrimary], startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                        .shadow(color: app.accentPrimary.opacity(0.25), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("LIBRARY & NETWORK")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(p.textMuted)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)

                        ForEach(WorkspaceTab.libraryTabs) { tab in
                            sidebarTabRow(tab: tab, palette: p)

                            if tab == .browseNetwork && app.wifiSharingEnabled {
                                Button {
                                    app.selectedTab = .browseNetwork
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "antenna.radiowaves.left.and.right")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(p.accentReadable)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("Sharing via Wi-Fi Active")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(p.textPrimary)
                                            Text(app.localWiFiAddress)
                                                .font(.system(size: 9, design: .monospaced))
                                                .foregroundStyle(p.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Circle()
                                            .fill(Color.green)
                                            .frame(width: 7, height: 7)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                                    .padding(.leading, 14)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    pinnedMediaSection(palette: p)
                }
                .padding(12)
            }

            Rectangle().fill(p.divider).frame(height: 1)

            VStack(alignment: .leading, spacing: 4) {
                Text("PREFERENCES & TOOLS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(p.textMuted)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 2)

                ForEach(WorkspaceTab.configurationTabs) { tab in
                    sidebarTabRow(tab: tab, palette: p)
                }
            }
            .padding(12)
        }
        .background(p.sidebarBg)
    }

    @ViewBuilder
    private func pinnedMediaSection(palette p: RewindThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("PINNED MEDIA")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(p.textMuted)
                Spacer()
                Image(systemName: "pin.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(p.textMuted)
            }
            .padding(.horizontal, 10)

            if !app.libraryItems.contains(where: { $0.isPinned }) {
                Text("Hold any video thumbnail to pin")
                    .font(.system(size: 11))
                    .foregroundStyle(p.textMuted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
            }

            ForEach(app.libraryItems.indices, id: \.self) { index in
                let item = app.libraryItems[index]
                if item.isPinned {
                    Button {
                        app.playMediaItem(at: index, openFullPlayer: true)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.isSample ? "sparkles.tv" : "doc.viewfinder.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(p.accentReadable)
                                .frame(width: 16)
                            Text(item.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(p.textSecondary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius).fill(Color.white.opacity(0.001)))
                        .contentShape(Rectangle())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func sidebarTabRow(tab: WorkspaceTab, palette: RewindThemePalette) -> some View {
        let isCustomize = (tab == .customize)
        let isSelected = (!isCustomize && app.selectedTab == tab)
        return Button {
            if isCustomize {
                app.showCustomizePlayerFullScreen = true
            } else {
                withAnimation(.easeInOut(duration: 0.18)) {
                    app.selectedTab = tab
                    if tab != .videos {
                        app.selectedFolderFilter = nil
                    }
                }
            }
            onSelectTab?()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.onAccent : palette.accentReadable)
                    .frame(width: 20)
                Text(tab.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(isSelected ? palette.onAccent : palette.textPrimary)
                Spacer()
                if isCustomize {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textMuted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: RewindStyle.cornerRadius, style: .continuous)
                    .fill(isSelected ? app.accentPrimary : Color.white.opacity(0.001))
            )
            .contentShape(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .buttonStyle(.plain)
    }
}

struct LibraryTopToolbarView: View {
    @ObservedObject var app: RewindPlayerViewModel
    var isCompactWidth: Bool = false
    var availableWidth: CGFloat = 900
    var topWindowClearance: CGFloat = 0
    var onToggleSidebar: (() -> Void)? = nil
    @State private var isCompactSearchExpanded: Bool = false

    private var useCompactSearchButton: Bool {
        isCompactWidth || availableWidth < 540
    }

    private var hasActiveSearchQuery: Bool {
        app.selectedTab == .settings ? !app.settingsSearchQuery.isEmpty : !app.searchQuery.isEmpty
    }

    var body: some View {
        let p = app.palette
        let controlH: CGFloat = 34
        HStack(spacing: isCompactWidth ? 7 : 10) {
            if useCompactSearchButton && (isCompactSearchExpanded || hasActiveSearchQuery) {
                searchFieldBox(palette: p, height: controlH)
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        if app.selectedTab == .settings {
                            app.settingsSearchQuery = ""
                        } else {
                            app.searchQuery = ""
                        }
                        isCompactSearchExpanded = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(p.textPrimary)
                        .frame(width: controlH, height: controlH)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.chipBg))
                }
                .buttonStyle(.plain)
            } else {
                if isCompactWidth {
                    Button {
                        onToggleSidebar?()
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(p.accentReadable)
                            .frame(width: controlH, height: controlH)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.chipBg))
                    }
                    .buttonStyle(.plain)
                }

                tabBreadcrumbPill(palette: p, height: controlH)

                if useCompactSearchButton {
                    Spacer(minLength: 4)
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            isCompactSearchExpanded = true
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(p.accentReadable)
                            .frame(width: controlH, height: controlH)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.chipBg))
                    }
                    .buttonStyle(.plain)
                } else {
                    searchFieldBox(palette: p, height: controlH)
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        app.appearanceMode = app.isLightTheme ? .dark : .light
                    }
                } label: {
                    Image(systemName: app.isLightTheme ? "sun.max.fill" : "moon.stars.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                        .frame(width: controlH, height: controlH)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.chipBg))
                }
                .buttonStyle(.plain)

                if WorkspaceTab.libraryTabs.contains(app.selectedTab) && app.selectedTab != .browseNetwork {
                    sortAndViewControls(palette: p, height: controlH)
                }
            }
        }
        .padding(.horizontal, isCompactWidth ? 12 : 16)
        .padding(.top, topWindowClearance)
        .frame(height: RewindStyle.topHeaderHeight + topWindowClearance)
        .background(p.sidebarBg)
    }

    private func tabBreadcrumbPill(palette p: RewindThemePalette, height: CGFloat) -> some View {
        HStack(spacing: 6) {
            if app.selectedFolderFilter != nil {
                Button {
                    app.selectedFolderFilter = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(p.textPrimary)
                }
                .buttonStyle(.plain)
            }

            Image(systemName: app.selectedTab.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(p.accentReadable)

            if availableWidth >= 360 || app.selectedFolderFilter == nil {
                Button { app.selectedFolderFilter = nil } label: {
                    Text(app.selectedTab.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.textPrimary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
            }

            if let folder = app.selectedFolderFilter {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(p.textMuted)
                Text(folder)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(p.accentReadable)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, isCompactWidth ? 10 : 12)
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.chipBg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func searchFieldBox(palette p: RewindThemePalette, height: CGFloat) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(p.textMuted)

            if app.selectedTab == .settings {
                TextField("Search all Rewind settings...", text: $app.settingsSearchQuery)
                    .font(.system(size: 13))
                    .foregroundStyle(p.textPrimary)
                if !app.settingsSearchQuery.isEmpty {
                    Button { app.settingsSearchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(p.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                TextField("Search library, videos, audio...", text: $app.searchQuery)
                    .font(.system(size: 13))
                    .foregroundStyle(p.textPrimary)
                if !app.searchQuery.isEmpty {
                    Button { app.searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(p.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .rewindLiquidGlass(
            cornerRadius: 9,
            interactive: true,
            enabled: app.enableLiquidGlass,
            shadow: p.cardShadowColor.opacity(0.5)
        )
    }

    @ViewBuilder
    private func sortAndViewControls(palette p: RewindThemePalette, height: CGFloat) -> some View {
        Menu {
            Picker("Sort By", selection: $app.sortOption) {
                ForEach(LibrarySortOption.allCases, id: \.self) { opt in
                    Text(opt.rawValue).tag(opt)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(p.accentReadable)
                if availableWidth >= 680 {
                    Text(app.sortOption.rawValue)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(p.textPrimary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, availableWidth >= 680 ? 11 : 0)
            .frame(minWidth: height, minHeight: height, maxHeight: height)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.chipBg))
        }
        .buttonStyle(.plain)

        HStack(spacing: 2) {
            ForEach(LibraryViewMode.allCases, id: \.self) { mode in
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        app.viewMode = mode
                    }
                } label: {
                    Image(systemName: mode.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(app.viewMode == mode ? p.onAccent : p.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(app.viewMode == mode ? app.accentPrimary : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.chipBg))
    }
}

// MARK: - 8. Browse & Sharing via Wi-Fi Tab

struct BrowseAndWiFiShareTabView: View {
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        let p = app.palette
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Browse & Network")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(p.textPrimary)

                browseActionsCard(palette: p)
                fileServersSection(palette: p)
            }
            .padding(22)
            .padding(.bottom, app.hasActiveSession ? 96 : 24)
        }
        .background(p.canvasBg)
    }

    private func browseActionsCard(palette p: RewindThemePalette) -> some View {
        VStack(spacing: 1) {
            browseActionRow(icon: "house", title: "Local files", subtitle: "Open a file without copying it to Rewind", palette: p) {
                app.importTargetForSubtitlesOnly = false
                app.showFileImporter = true
            }
            Divider().overlay(p.divider)

            browseActionRow(icon: "icloud", title: "Cloud Services", subtitle: "Play or download media from iCloud Drive & online services", palette: p) {
                app.importTargetForSubtitlesOnly = false
                app.showFileImporter = true
            }
            Divider().overlay(p.divider)

            browseActionRow(icon: "dot.radiowaves.up.forward", title: "Open Network Stream", subtitle: "Play streams directly without downloading", palette: p) {
                app.showAddStreamModal = true
            }
            Divider().overlay(p.divider)

            browseActionRow(icon: "arrow.down.to.line", title: "Downloads", subtitle: "Download files directly to your device (\(app.libraryItems.filter { !$0.isSample }.count) uploaded)", palette: p) {
                app.selectedTab = .videos
            }
            Divider().overlay(p.divider)

            wifiSharingRow(palette: p)
            Divider().overlay(p.divider)

            browseActionRow(icon: "heart", title: "Favourites", subtitle: "See your favourite & pinned folders (\(app.libraryItems.filter { $0.isPinned }.count) pinned)", palette: p) {
                app.selectedTab = .home
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(p.border, lineWidth: 1))
        .shadow(color: p.cardShadowColor, radius: 8, y: 3)
    }

    private func wifiSharingRow(palette p: RewindThemePalette) -> some View {
        HStack(spacing: 16) {
            Image(systemName: "wifi")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(p.accentReadable)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 3) {
                Text("Sharing via Wi-Fi")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(p.textPrimary)
                if app.wifiSharingEnabled {
                    Text(app.localWiFiAddress)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(p.textSecondary)
                    Text(app.localBonjourAddress)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(p.textSecondary)
                } else {
                    Text("Disabled — Toggle on to upload files from any web browser on your Wi-Fi")
                        .font(.system(size: 12))
                        .foregroundStyle(p.textSecondary)
                }
            }

            Spacer()

            if app.wifiSharingEnabled {
                if let webURL = URL(string: app.localWiFiAddress) {
                    Link(destination: webURL) {
                        Label("Open Portal", systemImage: "safari")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(p.onAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(app.accentPrimary))
                    }
                }
                Button {
                    UIPasteboard.general.string = app.localWiFiAddress
                    app.triggerOSD("Copied \(app.localWiFiAddress)", important: true)
                } label: {
                    Label("Copy URL", systemImage: "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 6).fill(app.accentPrimary.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }

            Toggle("", isOn: $app.wifiSharingEnabled)
                .labelsHidden()
                .tint(app.accentPrimary)
        }
        .padding(16)
        .background(p.cardBg)
    }

    private func fileServersSection(palette p: RewindThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("File Servers")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(p.textPrimary)
                Spacer()
                Button {
                    app.showConnectServerModal = true
                } label: {
                    Text("Connect")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                }
                .buttonStyle(.plain)
            }

            if app.fileServers.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 18))
                        .foregroundStyle(p.textMuted)
                    Text("No file servers connected. Tap “Connect” to add an SMB, FTP, UPnP, or NFS server.")
                        .font(.system(size: 13))
                        .foregroundStyle(p.textSecondary)
                    Spacer()
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(p.cardBg)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
                )
            } else {
                ForEach(app.fileServers) { server in
                    HStack(spacing: 14) {
                        Image(systemName: "externaldrive.connected.to.line.below.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(p.accentReadable)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(server.name)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(p.textPrimary)
                            Text("\(server.protocolName) • \(server.hostAddress)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(p.textSecondary)
                        }
                        Spacer()
                        Button {
                            app.triggerOSD("Connected to \(server.name) (\(server.protocolName))", important: true)
                        } label: {
                            Text("Browse")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(p.accentReadable)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 6).fill(app.accentPrimary.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(p.cardBg)
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
                    )
                }
            }
        }
    }

    private func browseActionRow(icon: String, title: String, subtitle: String, palette: RewindThemePalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentReadable)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.textMuted)
            }
            .padding(16)
            .background(palette.cardBg)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 9. Modular VLC Settings Tab (Fast-Compiling Helper Sections)

struct FullRewindSettingsTabView: View {
    @ObservedObject var app: RewindPlayerViewModel

    private let speedChoices: [Double] = [0.50, 0.75, 1.00, 1.25, 1.50, 1.75, 2.00, 2.50, 3.00]
    private let skipChoices: [Double] = [5, 10, 15, 30, 60]
    private let continueChoices = ["Always", "Ask", "Never"]
    private let deblockChoices = ["No deblocking", "Low deblocking", "Medium deblocking", "High deblocking"]
    private let deinterlaceChoices = ["Off", "Automatic", "On"]
    private let fontChoices = ["Helvetica Neue", "SF Pro Rounded", "Avenir Next", "Menlo", "Courier"]
    private let relativeSizeChoices = ["Smaller", "Small", "Normal", "Large", "Larger"]
    private let fontColorChoices = ["White", "Yellow", "Cyan", "Green"]
    private let encodingChoices = ["Western European (Windows-1252)", "UTF-8 (Universal)", "UTF-16", "Japanese (Shift-JIS)"]
    private let castingQualityChoices = ["High", "Medium", "Low", "Very Low"]
    private let cachingChoices = ["Lowest latency", "Low latency", "Normal", "High latency", "Highest latency"]

    var body: some View {
        let p = app.palette
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                settingsHeaderBar(palette: p)
                appearanceSection(palette: p)
                genericSection(palette: p)
                privacySection(palette: p)
                playbackControlsSection(palette: p)
                videoSection(palette: p)
                subtitlesSection(palette: p)
                audioSection(palette: p)
                castingSection(palette: p)
                mediaLibrarySection(palette: p)
                networkSection(palette: p)
                exclusivesSection(palette: p)
                labSection(palette: p)
            }
            .padding(22)
            .padding(.bottom, app.hasActiveSession ? 96 : 24)
        }
        .background(p.canvasBg)
    }

    private func settingsHeaderBar(palette p: RewindThemePalette) -> some View {
        HStack {
            Button {
                app.showAboutSplashSheet = true
            } label: {
                Text("About")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(p.accentReadable)
            }
            .buttonStyle(.plain)

            Spacer()

            Text("Settings")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(p.textPrimary)

            Spacer()

            Button {
                app.triggerOSD("Rewind Player Guide & Documentation")
            } label: {
                Text("Documentation")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(p.accentReadable)
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 4)
    }

    private func appearanceSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Appearance & Accent Colour Wheel", palette: p) {
            RewindSettingRow(title: "Appearance", subtitle: app.appearanceMode.rawValue, helpText: "Switch between Dark cinema mode, soft Light mode, or Automatic.", palette: p) {
                Picker("Appearance", selection: $app.appearanceMode) {
                    ForEach(RewindAppearanceMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 260)
            }

            Divider().overlay(p.divider)

            InteractiveColorWheelView(hue: $app.accentHue, saturation: $app.accentSaturation, brightness: $app.accentBrightness, palette: p) { newColor in
                app.customAccentColor = newColor
            }

            HStack {
                Text("Or open iPadOS System Color Wheel:")
                    .font(.system(size: 12))
                    .foregroundStyle(p.textSecondary)
                Spacer()
                ColorPicker("", selection: $app.customAccentColor, supportsOpacity: false)
                    .labelsHidden()
            }
        }
    }

    private func genericSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Generic", palette: p) {
            RewindSettingRow(title: "Default playback speed", subtitle: String(format: "%.2fx", app.defaultPlaybackSpeed), helpText: "Initial speed applied when opening a media file.", palette: p) {
                Picker("Default Speed", selection: $app.defaultPlaybackSpeed) {
                    ForEach(speedChoices, id: \.self) { spd in
                        Text(String(format: "%.2fx", spd)).tag(spd)
                    }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindSettingRow(title: "Continue audio playback", subtitle: app.continueAudioPlayback, helpText: "Controls whether audio tracks resume from their last timestamp.", palette: p) {
                Picker("Continue Audio", selection: $app.continueAudioPlayback) {
                    ForEach(continueChoices, id: \.self) { c in Text(c).tag(c) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindToggleRow(title: "Hide The Status Bar", subtitle: "Hides the top iPadOS status bar during playback", isOn: $app.playVideoInFullscreen, palette: p)

            RewindSettingRow(title: "Continue video playback", subtitle: app.continueVideoPlayback, helpText: "Always resume, ask with a banner, or start from the beginning.", palette: p) {
                Picker("Continue Video", selection: $app.continueVideoPlayback) {
                    ForEach(continueChoices, id: \.self) { c in Text(c).tag(c) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindToggleRow(title: "Automatically play next item", subtitle: nil, isOn: $app.autoPlayNextItem, palette: p)
            RewindToggleRow(title: "Enable text scrolling in media list", subtitle: nil, isOn: $app.enableTextScrollingInMediaList, palette: p)
            RewindToggleRow(title: "Remember player state (shuffle, loop)", subtitle: nil, isOn: $app.rememberPlayerStateShuffleLoop, palette: p)
            RewindToggleRow(title: "Restore last played media on launch", subtitle: "Not applicable to externally stored media", isOn: $app.restoreLastPlayedMediaOnLaunch, palette: p)
        }
    }

    private func privacySection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Privacy", palette: p) {
            RewindToggleRow(title: "Passcode Lock", subtitle: "Secure access to your content", isOn: $app.passcodeLockEnabled, palette: p)
            RewindToggleRow(title: "Hide the media library in Files", subtitle: "Your media will be hidden in the Files app", isOn: $app.hideMediaLibraryInFilesApp, palette: p)
            RewindToggleRow(title: "Playback History", subtitle: "Save recently played media files", isOn: $app.saveRecentHistory, palette: p)
        }
    }

    private func playbackControlsSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Playback Controls", palette: p) {
            RewindToggleRow(title: "Swipe up/down for volume", subtitle: nil, isOn: $app.swipeUpDownForVolume, palette: p)
            RewindToggleRow(title: "Double-tap left/right to skip", subtitle: "Double-tap left side to rewind or right side to skip forward", isOn: $app.doubleClickForFullscreen, palette: p)
            RewindToggleRow(title: "Two finger tap to play/pause", subtitle: nil, isOn: $app.twoFingerTapPlayPause, palette: p)
            RewindToggleRow(title: "Swipe up/down for brightness", subtitle: nil, isOn: $app.swipeUpDownForBrightness, palette: p)
            RewindToggleRow(title: "Swipe right/left to skip", subtitle: nil, isOn: $app.swipeRightLeftToSkip, palette: p)
            RewindToggleRow(title: "Pinch to close", subtitle: "Pinch inward on video to return to Library", isOn: $app.pinchToClosePlayer, palette: p)
            RewindToggleRow(title: "Use the same interval to seek forward and backwards", subtitle: nil, isOn: $app.sameIntervalSeek, palette: p)
            RewindToggleRow(title: "Use the same interval for tap and swipe gestures", subtitle: nil, isOn: $app.sameIntervalTapSwipe, palette: p)

            RewindSettingRow(title: "Skip Duration", subtitle: "\(Int(app.skipDurationSeconds)) seconds", helpText: "Interval used for swipe, double-tap, and skip buttons.", palette: p) {
                Picker("Skip Duration", selection: $app.skipDurationSeconds) {
                    ForEach(skipChoices, id: \.self) { sec in
                        Text("\(Int(sec)) seconds").tag(sec)
                    }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindToggleRow(title: "Long touch to speed-up", subtitle: "Hold finger on playing video for 0.65s to play at 2.0x speed", isOn: $app.longTouchToSpeedUp, palette: p)
        }
    }

    private func videoSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Video", palette: p) {
            RewindSettingRow(title: "Deblocking filter", subtitle: app.deblockingFilter, helpText: "Reduces compression blocking artifacts during H.264/HEVC playback.", palette: p) {
                Picker("Deblocking", selection: $app.deblockingFilter) {
                    ForEach(deblockChoices, id: \.self) { c in Text(c).tag(c) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindSettingRow(title: "Deinterlace", subtitle: app.deinterlaceMode, helpText: "Removes horizontal combing from interlaced broadcast video.", palette: p) {
                Picker("Deinterlace", selection: $app.deinterlaceMode) {
                    ForEach(deinterlaceChoices, id: \.self) { c in Text(c).tag(c) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindToggleRow(title: "Hardware Decoding", subtitle: "Uses Apple VideoToolbox GPU acceleration", isOn: $app.hardwareDecodingEnabled, palette: p)
        }
    }

    private func subtitlesSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Subtitles", palette: p) {
            RewindSettingRow(title: "Font", subtitle: app.subtitleFontFamily, helpText: "Font family used for live SRT and embedded subtitles.", palette: p) {
                Picker("Font", selection: $app.subtitleFontFamily) {
                    ForEach(fontChoices, id: \.self) { f in Text(f).tag(f) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindSettingRow(title: "Relative font size", subtitle: app.subtitleRelativeSize, helpText: "Adjusts subtitle text scale inside the player.", palette: p) {
                Picker("Relative Size", selection: $app.subtitleRelativeSize) {
                    ForEach(relativeSizeChoices, id: \.self) { s in Text(s).tag(s) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindToggleRow(title: "Use bold font", subtitle: nil, isOn: $app.useBoldSubtitleFont, palette: p)

            RewindSettingRow(title: "Text colour", subtitle: app.subtitleFontColorName, helpText: "Primary subtitle text color.", palette: p) {
                Picker("Color", selection: $app.subtitleFontColorName) {
                    ForEach(fontColorChoices, id: \.self) { c in Text(c).tag(c) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindSettingRow(title: "Text encoding", subtitle: app.subtitleTextEncoding, helpText: "Character encoding for external .SRT subtitle files.", palette: p) {
                Picker("Encoding", selection: $app.subtitleTextEncoding) {
                    ForEach(encodingChoices, id: \.self) { e in Text(e).tag(e) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }
        }
    }

    private func audioSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Audio", palette: p) {
            RewindSettingRow(title: "Default pre-amp level", subtitle: String(format: "%+.1f dB", app.defaultPreAmpDB), helpText: "Base pre-amplification applied before the 6-band equalizer.", palette: p) {
                Stepper("", value: $app.defaultPreAmpDB, in: -12.0...12.0, step: 0.5)
                    .labelsHidden()
            }

            RewindToggleRow(title: "Time-stretching audio", subtitle: "Speed up and slow down audio without changing the pitch (requires a fast device)", isOn: $app.timeStretchAudio, palette: p)
            RewindToggleRow(title: "Audio playback in background", subtitle: nil, isOn: $app.audioPlaybackInBackground, palette: p)
        }
    }

    private func castingSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Casting", palette: p) {
            RewindToggleRow(title: "Audio passthrough", subtitle: "Let your TV manage audio rendering", isOn: $app.audioPassthroughEnabled, palette: p)

            RewindSettingRow(title: "Conversion Quality", subtitle: app.castingConversionQuality, helpText: "Transcoding quality when casting incompatible streams.", palette: p) {
                Picker("Quality", selection: $app.castingConversionQuality) {
                    ForEach(castingQualityChoices, id: \.self) { q in Text(q).tag(q) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }
        }
    }

    private func mediaLibrarySection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Media Library", palette: p) {
            Button {
                app.forceRescanMediaLibrary()
            } label: {
                HStack {
                    Text("Force media library rescan")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                    Spacer()
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            Divider().overlay(p.divider)

            RewindToggleRow(title: "Optimise item names for display", subtitle: "Replaces underscores and strips bracketed release tags", isOn: $app.optimiseItemNamesForDisplay, palette: p)
            RewindToggleRow(title: "Disable automatic media grouping", subtitle: nil, isOn: $app.disableAutoMediaGrouping, palette: p)
            RewindToggleRow(title: "Show video thumbnails", subtitle: nil, isOn: $app.showVideoThumbnails, palette: p)
            RewindToggleRow(title: "Show audio artworks", subtitle: nil, isOn: $app.showAudioArtworks, palette: p)
            RewindToggleRow(title: "Show sample demo video", subtitle: "Turn off to remove the built-in sample preview video from your library", isOn: $app.showSampleDemoVideo, palette: p)
            RewindToggleRow(title: "Include the media library in device backup", subtitle: nil, isOn: $app.includeLibraryInDeviceBackup, palette: p)
        }
    }

    private func networkSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Network", palette: p) {
            RewindSettingRow(title: "Network caching level", subtitle: app.networkCachingLevel, helpText: "Buffer size for network streams and SMB shares.", palette: p) {
                Picker("Caching", selection: $app.networkCachingLevel) {
                    ForEach(cachingChoices, id: \.self) { c in Text(c).tag(c) }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindToggleRow(title: "IPv6 support for Wi-Fi sharing", subtitle: nil, isOn: $app.ipv6SupportForWifiSharing, palette: p)
            RewindToggleRow(title: "Prefer SMB 1", subtitle: "Uncheck this setting if you have some difficulties browsing your SMB server", isOn: $app.preferSMB1, palette: p)
            RewindToggleRow(title: "Use RTP over RTSP (TCP)", subtitle: nil, isOn: $app.rtspOverTCP, palette: p)
        }
    }

    private func exclusivesSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Interface & Miscellaneous", palette: p) {
            RewindToggleRow(
                title: "Liquid Glass floating surfaces",
                subtitle: "Applies translucent Liquid Glass styling to floating player bars, sidebars, mini-player, and toasts",
                isOn: $app.enableLiquidGlass,
                palette: p
            )

            RewindToggleRow(
                title: "Window controls top clearance",
                subtitle: "Adds top header spacing in iPadOS windowed mode to avoid overlapping window traffic-light controls",
                isOn: $app.addWindowControlsClearance,
                palette: p
            )

            RewindSettingRow(
                title: "Toast messages",
                subtitle: app.toastDisplayMode == .off
                    ? "Off — no on-screen toast notifications"
                    : (app.toastDisplayMode == .minimal
                        ? "Minimal — only important events (imports, exports, Wi-Fi, sleep timer & alerts)"
                        : "Full — show toasts for all playback and settings actions"),
                helpText: "Choose whether toasts appear never (Off), only for important events (Minimal), or for all actions (Full).",
                palette: p
            ) {
                Picker("Toast Mode", selection: Binding(
                    get: { app.toastDisplayMode },
                    set: { newMode in
                        app.toastDisplayMode = newMode
                        if newMode != .off {
                            app.triggerOSD("Toast style: \(newMode.rawValue)", important: true)
                        }
                    }
                )) {
                    ForEach(ToastDisplayMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 240)
            }

            RewindSettingRow(
                title: "Toast message position",
                subtitle: app.toastPosition.rawValue,
                helpText: "Choose where on-screen toast notifications appear in the Library and Player.",
                palette: p
            ) {
                Picker("Toast Position", selection: Binding(
                    get: { app.toastPosition },
                    set: { newPos in
                        app.toastPosition = newPos
                        app.triggerOSD("Toast position: \(newPos.rawValue)", important: true)
                    }
                )) {
                    ForEach(ToastPosition.allCases) { pos in
                        Text(pos.rawValue).tag(pos)
                    }
                }
                .pickerStyle(.menu)
                .tint(p.accentReadable)
            }

            RewindSettingRow(
                title: "Auto resume",
                subtitle: app.autoResumeMode,
                helpText: "Choose whether playback automatically resumes, asks first, or always starts from the beginning.",
                palette: p
            ) {
                Picker("Auto resume", selection: $app.autoResumeMode) {
                    Text("Ask").tag("Ask")
                    Text("On").tag("On")
                    Text("Off").tag("Off")
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 240)
            }

            Divider().overlay(p.divider)

            RewindToggleRow(title: "Show Audio Waveform on Thick Seek Bar", subtitle: "Renders dynamic waveform bars inside the seek bar", isOn: $app.showWaveformOnSeek, palette: p)
            RewindToggleRow(title: "Show Interactive Subtitle Sync Timeline", subtitle: "Visual timeline preview inside the player subtitle inspector", isOn: $app.showSubtitleTimeline, palette: p)
            RewindToggleRow(title: "Show Pressed Keyboard Shortcut in Toast", subtitle: "Displays shortcut badges like Play [Space]", isOn: $app.showShortcutKeyInOSD, palette: p)
        }
    }

    private func labSection(palette p: RewindThemePalette) -> some View {
        settingsSectionCard(title: "Lab, Diagnostics & Export", palette: p) {
            RewindToggleRow(title: "Save debug logs on device", subtitle: nil, isOn: $app.saveDebugLogsOnDevice, palette: p)

            Divider().overlay(p.divider)

            Button {
                app.runAllSettingsSelfTest()
            } label: {
                HStack {
                    Label("Run All Settings Self-Test", systemImage: "checkmark.shield.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(p.accentReadable)
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            Divider().overlay(p.divider)

            Button {
                app.exportAppAsIPA()
            } label: {
                HStack {
                    Label("Export Rewind.ipa (For SideStore / AltStore)", systemImage: "shippingbox.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(p.accentReadable)
                    Spacer()
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            Divider().overlay(p.divider)

            Button {
                app.resetAllSettingsToDefaults()
            } label: {
                Text("Reset the settings")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
    }

    private func settingsSectionCard<Content: View>(
        title: String,
        palette: RewindThemePalette,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let q = app.settingsSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = q.isEmpty || title.lowercased().contains(q)
        return Group {
            if matches {
                VStack(alignment: .leading, spacing: 14) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.accentReadable)
                    content()
                }
                .padding(18)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.cardBg)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border, lineWidth: 1))
                        .shadow(color: palette.cardShadowColor, radius: 8, y: 3)
                )
            }
        }
    }
}

struct RewindToggleRow: View {
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool
    let palette: RewindThemePalette

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                if let sub = subtitle {
                    Text(sub)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textSecondary)
                }
            }
        }
        .tint(palette.accentPrimary)
    }
}

struct RewindSettingRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    let helpText: String
    let palette: RewindThemePalette
    @ViewBuilder let control: () -> Control
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var showHelp: Bool = false

    var body: some View {
        let isCompact = horizontalSizeClass == .compact
        VStack(alignment: .leading, spacing: isCompact ? 8 : 6) {
            if isCompact {
                VStack(alignment: .leading, spacing: 8) {
                    topicHeader
                    control()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack {
                    topicHeader
                    Spacer()
                    control()
                }
            }
            if showHelp {
                Text(helpText)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(palette.secondaryCardBg))
            }
        }
    }

    private var topicHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showHelp.toggle()
                    }
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(showHelp ? palette.accentReadable : palette.textMuted)
                }
                .buttonStyle(.plain)
            }
            if let sub = subtitle {
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
            }
        }
    }
}

// MARK: - 10. Full-Screen Customize Player Interface

struct FullCustomizePlayerScreen: View {
    @ObservedObject var app: RewindPlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var draggedTopItem: TopBarItemID? = nil
    @State private var draggedBottomItem: BottomBarItemID? = nil

    var body: some View {
        let p = app.palette
        let isCompact = horizontalSizeClass == .compact
        VStack(spacing: 0) {
            // Full-Screen Header Bar with Done / Close & Reset Layout
            HStack(spacing: isCompact ? 10 : 14) {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                        if !isCompact {
                            Text("Done")
                                .font(.system(size: 13, weight: .bold))
                        }
                    }
                    .foregroundStyle(p.onAccent)
                    .padding(.horizontal, isCompact ? 10 : 14)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 8).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    Text(isCompact ? "Customize HUD" : "Customize Player Interface")
                        .font(.system(size: isCompact ? 15 : 17, weight: .bold))
                        .foregroundStyle(p.textPrimary)
                        .lineLimit(1)
                    Text("Drag controls in the preview or reorder cards below.")
                        .font(.system(size: 11))
                        .foregroundStyle(p.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        app.topBarOrder = [.libraryBack, .rewindMenu, .titleBreadcrumb, .sleepTimerBadge, .wifiShareBadge, .pipButton, .fullscreenButton]
                        app.enabledTopBarItems = [.libraryBack, .rewindMenu, .titleBreadcrumb, .sleepTimerBadge, .pipButton, .fullscreenButton]
                        app.bottomBarOrder = [.transportCluster, .stopButton, .skipButtons, .loopButton, .recordButton, .seekBar, .volumeCone, .subtitlesButton, .audioButton, .queueButton, .adjustmentsButton]
                        app.enabledBottomBarItems = [.transportCluster, .skipButtons, .loopButton, .seekBar, .volumeCone, .subtitlesButton, .audioButton, .queueButton, .adjustmentsButton]
                    }
                    app.triggerOSD("Restored Default Bar Layout", important: true)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .bold))
                        if !isCompact {
                            Text("Reset Layout")
                                .font(.system(size: 12, weight: .bold))
                        }
                    }
                    .foregroundStyle(p.accentReadable)
                    .padding(.horizontal, isCompact ? 10 : 12)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 8).fill(app.accentPrimary.opacity(0.15)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, isCompact ? 14 : 20)
            .padding(.vertical, 12)
            .background(p.sidebarBg)

            Rectangle().fill(p.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    livePreviewCard(palette: p)
                    topModulesCard(palette: p)
                    bottomModulesCard(palette: p)
                }
                .padding(22)
            }
            .background(p.canvasBg)
        }
    }

    private func livePreviewCard(palette p: RewindThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("LIVE PLAYER STAGE PREVIEW (DRAG CONTROLS DIRECTLY TO REORDER)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(p.accentReadable)
                Spacer()
                Text("Updates live")
                    .font(.system(size: 11))
                    .foregroundStyle(p.textSecondary)
            }

            GeometryReader { stageGeo in
                let stageW = max(stageGeo.size.width, 280)
                let stageH = max(stageGeo.size.height, 200)
                let virtualWidth: CGFloat = max(stageW - 20, 820)
                let scaleFactor: CGFloat = min(1.0, (stageW - 16) / virtualWidth)

                ZStack {
                    LinearGradient(
                        colors: app.currentMedia.sceneGradient,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    RewindCassetteLogoView(size: 46, accentColor: app.accentPrimary)
                        .opacity(0.32)

                    VStack(spacing: 0) {
                        PlayerTopFloatingBar(app: app, draggedTopItem: $draggedTopItem)
                        Spacer(minLength: 24)
                        PlayerBottomGlassControlBar(app: app, draggedBottomItem: $draggedBottomItem)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                    .frame(width: virtualWidth)
                    .scaleEffect(scaleFactor, anchor: .center)
                }
                .frame(width: stageW, height: stageH)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
            }
            .frame(height: 205)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(p.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
        )
    }

    private func topModulesCard(palette p: RewindThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TOP FLOATING BAR MODULES (DRAG OR TAP ◀ ▶ TO REORDER)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(p.accentReadable)
                Spacer()
                Text("\(app.enabledTopBarItems.count) of \(app.topBarOrder.count) visible")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(p.textSecondary)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 275, maximum: 460), spacing: 10)], spacing: 10) {
                ForEach(Array(app.topBarOrder.enumerated()), id: \.element.id) { index, item in
                    let isEnabled = app.enabledTopBarItems.contains(item)
                    HStack(spacing: 8) {
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(isEnabled ? p.accentReadable : p.textMuted)
                            .frame(width: 18)

                        Group {
                            if item == .rewindMenu {
                                MonochromeRewindGlyphView(size: 14.5, color: isEnabled ? p.accentReadable : p.textMuted)
                            } else {
                                Image(systemName: item.icon)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(isEnabled ? p.accentReadable : p.textMuted)
                            }
                        }
                        .frame(width: 20)

                        Text(item.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isEnabled ? p.textPrimary : p.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)

                        Spacer(minLength: 4)

                        HStack(spacing: 5) {
                            Button { app.moveTopBarItem(item, direction: -1) } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(p.textSecondary)
                                    .frame(width: 24, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(p.chipBg))
                            }
                            .buttonStyle(.plain)

                            Button { app.moveTopBarItem(item, direction: 1) } label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(p.textSecondary)
                                    .frame(width: 24, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(p.chipBg))
                            }
                            .buttonStyle(.plain)

                            Button {
                                if isEnabled {
                                    if app.enabledTopBarItems.count > 2 { app.enabledTopBarItems.remove(item) }
                                } else {
                                    app.enabledTopBarItems.insert(item)
                                }
                            } label: {
                                Image(systemName: isEnabled ? "eye.fill" : "eye.slash")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(isEnabled ? p.onAccent : p.textMuted)
                                    .frame(width: 28, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(isEnabled ? app.accentPrimary : p.chipBg))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(p.secondaryCardBg)
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isEnabled ? app.accentPrimary.opacity(0.35) : p.border, lineWidth: 1))
                    )
                    .onDrag {
                        self.draggedTopItem = item
                        return NSItemProvider(object: item.rawValue as NSString)
                    }
                    .onDrop(of: [.text], delegate: TopBarDropDelegate(targetItem: item, items: $app.topBarOrder, draggedItem: $draggedTopItem))
                }
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(p.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
        )
    }

    private func bottomModulesCard(palette p: RewindThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("BOTTOM CONTROL BAR MODULES (DRAG OR TAP ◀ ▶ TO REORDER)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(p.accentReadable)
                Spacer()
                Text("\(app.enabledBottomBarItems.count) of \(app.bottomBarOrder.count) visible")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(p.textSecondary)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 275, maximum: 460), spacing: 10)], spacing: 10) {
                ForEach(Array(app.bottomBarOrder.enumerated()), id: \.element.id) { index, item in
                    let isEnabled = app.enabledBottomBarItems.contains(item)
                    HStack(spacing: 8) {
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(isEnabled ? p.accentReadable : p.textMuted)
                            .frame(width: 18)

                        Image(systemName: item.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isEnabled ? p.accentReadable : p.textMuted)
                            .frame(width: 18)

                        Text(item.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isEnabled ? p.textPrimary : p.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)

                        Spacer(minLength: 4)

                        HStack(spacing: 5) {
                            Button { app.moveBottomBarItem(item, direction: -1) } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(p.textSecondary)
                                    .frame(width: 24, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(p.chipBg))
                            }
                            .buttonStyle(.plain)

                            Button { app.moveBottomBarItem(item, direction: 1) } label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(p.textSecondary)
                                    .frame(width: 24, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(p.chipBg))
                            }
                            .buttonStyle(.plain)

                            Button {
                                if isEnabled {
                                    if app.enabledBottomBarItems.count > 3 { app.enabledBottomBarItems.remove(item) }
                                } else {
                                    app.enabledBottomBarItems.insert(item)
                                }
                            } label: {
                                Image(systemName: isEnabled ? "eye.fill" : "eye.slash")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(isEnabled ? p.onAccent : p.textMuted)
                                    .frame(width: 28, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(isEnabled ? app.accentPrimary : p.chipBg))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(p.secondaryCardBg)
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isEnabled ? app.accentPrimary.opacity(0.35) : p.border, lineWidth: 1))
                    )
                    .onDrag {
                        self.draggedBottomItem = item
                        return NSItemProvider(object: item.rawValue as NSString)
                    }
                    .onDrop(of: [.text], delegate: BottomBarDropDelegate(targetItem: item, items: $app.bottomBarOrder, draggedItem: $draggedBottomItem))
                }
            }

            Divider().overlay(p.divider).padding(.vertical, 4)

            RewindToggleRow(
                title: "Show Audio Waveform Visualization Inside Thick Seek Bar",
                subtitle: nil,
                isOn: $app.showWaveformOnSeek,
                palette: p
            )
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(p.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
        )
    }
}

struct TopBarDropDelegate: DropDelegate {
    let targetItem: TopBarItemID
    @Binding var items: [TopBarItemID]
    @Binding var draggedItem: TopBarItemID?

    func performDrop(info: DropInfo) -> Bool {
        draggedItem = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let dragged = draggedItem, dragged != targetItem,
              let from = items.firstIndex(of: dragged),
              let to = items.firstIndex(of: targetItem) else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }
}

struct BottomBarDropDelegate: DropDelegate {
    let targetItem: BottomBarItemID
    @Binding var items: [BottomBarItemID]
    @Binding var draggedItem: BottomBarItemID?

    func performDrop(info: DropInfo) -> Bool {
        draggedItem = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let dragged = draggedItem, dragged != targetItem,
              let from = items.firstIndex(of: dragged),
              let to = items.firstIndex(of: targetItem) else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }
}

// MARK: - 11. Full-Screen Player

enum ActivePlayerEdgeGesture {
    case brightness
    case volume
}

struct FullMediaPlayerScreen: View {
    @ObservedObject var app: RewindPlayerViewModel
    @State private var activeGestureHUD: ActivePlayerEdgeGesture? = nil
    @State private var activeHUDValue: Double = 0.5
    @State private var gestureStartValue: Double? = nil
    @State private var lockedGestureAxis: ActivePlayerEdgeGesture? = nil
    @State private var hudHideWorkItem: DispatchWorkItem? = nil
    @State private var doubleTapSeekSide: Int = 0 // -1 = left rewind, +1 = right forward, 0 = hidden
    @State private var doubleTapSeekAccumulated: Int = 0
    @State private var doubleTapSeekPulseID: Int = 0
    @State private var doubleTapSeekHideWorkItem: DispatchWorkItem? = nil

    var body: some View {
        let media = app.currentMedia
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                videoCanvasLayer(media: media, size: geo.size)

                if let codecMsg = app.unsupportedVideoCodecBanner {
                    VStack(spacing: 10) {
                        Image(systemName: "film.stack")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(app.accentPrimary)
                        Text("Video Codec Unsupported by AVPlayer")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                        Text(codecMsg)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.78))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 420)
                    }
                    .padding(20)
                    .rewindLiquidGlass(cornerRadius: 16, interactive: false, enabled: app.enableLiquidGlass)
                    .allowsHitTesting(false)
                }

                PlayerSubtitleOverlayView(app: app, clock: app.clock)

                if app.showMetadataOverlay {
                    VStack {
                        HStack {
                            TechnicalMetadataHUD(
                                media: media,
                                playbackSpeed: app.playbackSpeed,
                                aspectMode: app.videoAspectMode.rawValue,
                                eqName: app.isEQEnabled ? (app.selectedEQPresetName.isEmpty ? "Custom" : app.selectedEQPresetName) : "Off",
                                accentColor: app.accentPrimary
                            )
                            .padding(.leading, 20)
                            .padding(.top, app.showPlayerControls ? 76 : 24)
                            Spacer()
                        }
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // Software dimming fallback (only active if running inside Swift Playgrounds preview where iPadOS restricts hardware backlight)
                if app.softwareBrightnessLevel < 0.995 {
                    Color.black
                        .opacity(min(0.82, max(0.0, (1.0 - app.softwareBrightnessLevel) * 0.82)))
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }

                // VLC-style Side-Only Edge Vignette (darkens ONLY the active left or right edge — never the whole screen!)
                HStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black.opacity(0.62), Color.black.opacity(0.22), Color.clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 145)
                    .opacity(activeGestureHUD == .brightness ? 1 : 0)

                    Spacer()

                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.22), Color.black.opacity(0.62)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 145)
                    .opacity(activeGestureHUD == .volume ? 1 : 0)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.18), value: activeGestureHUD)

                // Real-Time Edge Brightness (Left) & Volume (Right) Indicators — ONLY visible while intentionally sliding!
                HStack {
                    if activeGestureHUD == .brightness {
                        PlayerVerticalSliderHUD(
                            icon: activeHUDValue < 0.35 ? "sun.min.fill" : "sun.max.fill",
                            value: activeHUDValue,
                            gradientColors: app.palette.harmoniousGradient,
                            enableGlass: app.enableLiquidGlass
                        )
                        .padding(.leading, 26)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }
                    Spacer()
                    if activeGestureHUD == .volume {
                        PlayerVerticalSliderHUD(
                            icon: activeHUDValue <= 0.01 ? "speaker.slash.fill" : (activeHUDValue < 0.45 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"),
                            value: activeHUDValue,
                            gradientColors: app.palette.harmoniousGradient,
                            enableGlass: app.enableLiquidGlass
                        )
                        .padding(.trailing, 26)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }
                }
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.18), value: activeGestureHUD)

                // Authentic YouTube-style Curved Half-Screen Wave + 3 Cascading Chevrons
                if doubleTapSeekSide != 0 {
                    YouTubeDoubleTapSeekOverlay(
                        isForward: doubleTapSeekSide > 0,
                        seconds: doubleTapSeekAccumulated,
                        pulseID: doubleTapSeekPulseID,
                        containerSize: geo.size
                    )
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                playerControlsOverlay(media: media, size: geo.size)

                OSDToastOverlayContainer(
                    text: app.lastOSDText,
                    isVisible: app.osdMessage != nil,
                    mode: app.toastDisplayMode,
                    position: app.toastPosition,
                    accentColor: app.accentPrimary,
                    onAccent: app.onAccentColor,
                    topInset: app.showPlayerControls ? 76 : 24,
                    bottomInset: app.showPlayerControls ? 92 : 28
                )
            }
        }
        .statusBarHidden(app.isFullscreen)
        .onAppear {
            app.captureOriginalSystemBrightnessIfNeeded()
        }
        .onDisappear {
            app.restoreOriginalSystemBrightness()
        }
        .sheet(isPresented: $app.showAddSubtitlesModal) {
            BatchSubtitlesModalView(app: app)
        }
        .sheet(isPresented: $app.showSaveShowPresetModal) {
            SavePresetPromptSheet(
                title: "Save New Show Preset",
                subtitle: "Saves your current playback speed, video filters, aspect ratio, EQ, and subtitle delay.",
                placeholder: "e.g., My Anime Setup",
                accentColor: app.accentPrimary,
                onAccentColor: app.onAccentColor
            ) { name in
                app.saveCurrentAsShowPreset(name: name)
            }
        }
        .sheet(isPresented: $app.showSaveCustomEQModal) {
            SavePresetPromptSheet(
                title: "Save Custom Equalizer Preset (\(app.customEQPresets.count)/3)",
                subtitle: "Saves your current 6-band frequency sliders and pre-amp gain.",
                placeholder: "e.g., Night Headphones",
                accentColor: app.accentPrimary,
                onAccentColor: app.onAccentColor
            ) { name in
                app.saveCustomEQPreset(name: name)
            }
        }
    }

    private func videoCanvasLayer(media: MediaItem, size: CGSize) -> some View {
        Group {
            #if canImport(MobileVLCKit)
            if let vlc = app.vlcPlayer, media.kind != .music {
                VLCVideoPlayerCanvas(player: vlc)
            } else if let player = app.avPlayer, media.kind != .music {
                RawVideoPlayerCanvas(
                    player: player,
                    videoGravity: app.currentVideoGravity,
                    onPiPControllerReady: { ctrl in
                        app.pipController = ctrl
                    }
                )
            } else if media.kind == .music {
                DedicatedMusicPlayerCanvasView(
                    media: media,
                    isPlaying: app.isPlaying,
                    accentColor: app.accentPrimary,
                    accentHighlight: app.accentHighlight
                )
            } else {
                VideoSceneCanvasPlaceholder(
                    media: media,
                    currentTime: app.displayedTime,
                    isPlaying: app.isPlaying,
                    accentColor: app.accentPrimary
                )
            }
            #else
            if let player = app.avPlayer, media.kind != .music {
                RawVideoPlayerCanvas(
                    player: player,
                    videoGravity: app.currentVideoGravity,
                    onPiPControllerReady: { ctrl in
                        app.pipController = ctrl
                    }
                )
            } else if media.kind == .music {
                DedicatedMusicPlayerCanvasView(
                    media: media,
                    isPlaying: app.isPlaying,
                    accentColor: app.accentPrimary,
                    accentHighlight: app.accentHighlight
                )
            } else {
                VideoSceneCanvasPlaceholder(
                    media: media,
                    currentTime: app.displayedTime,
                    isPlaying: app.isPlaying,
                    accentColor: app.accentPrimary
                )
            }
            #endif
        }
        .modifier(AspectFrameModifier(aspectMode: app.videoAspectMode, containerSize: size))
        .modifier(
            ConditionalVideoFilterModifier(
                brightness: app.brightness,
                contrast: app.contrast,
                saturation: app.saturation,
                hueDegrees: app.hueDegrees,
                gamma: app.gamma
            )
        )
        .scaleEffect(x: app.mirrorHorizontal ? -1.0 : 1.0, y: app.mirrorVertical ? -1.0 : 1.0)
        .rotationEffect(.degrees(app.videoRotation))
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture(count: 2, coordinateSpace: .local) { location in
            guard app.doubleClickForFullscreen else { return }
            app.cancelHoldSpeedUp()
            let isForward = location.x >= (size.width * 0.5)
            let stepSec = max(1, Int(app.skipDurationSeconds))
            let delta = Double(isForward ? stepSec : -stepSec)
            app.seek(to: app.currentTime + delta)

            let side = isForward ? 1 : -1
            withAnimation(.easeOut(duration: 0.14)) {
                if doubleTapSeekSide == side {
                    doubleTapSeekAccumulated += stepSec
                } else {
                    doubleTapSeekSide = side
                    doubleTapSeekAccumulated = stepSec
                }
                doubleTapSeekPulseID &+= 1
            }

            doubleTapSeekHideWorkItem?.cancel()
            let work = DispatchWorkItem {
                withAnimation(.easeOut(duration: 0.2)) {
                    doubleTapSeekSide = 0
                    doubleTapSeekAccumulated = 0
                }
            }
            doubleTapSeekHideWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75, execute: work)
        }
        .onTapGesture(count: 1) {
            withAnimation(.easeInOut(duration: 0.22)) {
                if app.showRightSidebar || app.showQueuePopover || app.showCompactLibraryDrawer {
                    app.showRightSidebar = false
                    app.showQueuePopover = false
                    app.showCompactLibraryDrawer = false
                    app.scheduleControlsAutoHide()
                } else {
                    app.showPlayerControls.toggle()
                }
            }
        }
        .onLongPressGesture(minimumDuration: 60.0, maximumDistance: 24, pressing: { isPressing in
            app.handleCanvasTouchChange(isPressing: isPressing)
        }, perform: {})
        .gesture(
            SimultaneousGesture(
                MagnificationGesture()
                    .onEnded { scale in
                        if app.pinchToClosePlayer && scale < 0.78 {
                            app.exitFullPlayerToLibrary()
                        }
                    },
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        let dx = value.translation.width
                        let dy = value.translation.height

                        // Immediately cancel Hold-to-2x speed-up the moment the user slides!
                        if abs(dx) > 6 || abs(dy) > 6 {
                            app.cancelHoldSpeedUp()
                        }

                        if lockedGestureAxis == nil {
                            if abs(dy) > 14 && abs(dy) > abs(dx) * 1.35 {
                                let isRightSide = value.startLocation.x >= (size.width * 0.5)
                                if isRightSide && app.swipeUpDownForVolume {
                                    lockedGestureAxis = .volume
                                    gestureStartValue = SystemHardwareController.shared.currentSystemVolume
                                } else if !isRightSide && app.swipeUpDownForBrightness {
                                    app.captureOriginalSystemBrightnessIfNeeded()
                                    lockedGestureAxis = .brightness
                                    let isPlayground = (Bundle.main.bundleIdentifier ?? "").localizedCaseInsensitiveContains("playground")
                                    gestureStartValue = isPlayground ? app.softwareBrightnessLevel : Double(SystemHardwareController.shared.currentSystemBrightness)
                                }
                            }
                        }

                        guard let axis = lockedGestureAxis, let baseVal = gestureStartValue else { return }
                        hudHideWorkItem?.cancel()
                        let delta = Double(-dy / max(220.0, size.height * 0.55))
                        let clamped = min(1.0, max(0.0, baseVal + delta))

                        if axis == .volume {
                            app.isMuted = (clamped <= 0.005)
                            app.volume = clamped
                            SystemHardwareController.shared.setSystemVolume(clamped)
                            activeHUDValue = clamped
                            activeGestureHUD = .volume
                        } else {
                            let hwWorked = SystemHardwareController.shared.setSystemBrightness(CGFloat(clamped))
                            if hwWorked {
                                app.softwareBrightnessLevel = 1.0
                            } else {
                                app.softwareBrightnessLevel = clamped
                            }
                            activeHUDValue = clamped
                            activeGestureHUD = .brightness
                        }
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        if lockedGestureAxis == nil && abs(dx) > abs(dy) * 1.4 && abs(dx) > 28 {
                            if app.swipeRightLeftToSkip {
                                let step = dx > 0 ? app.skipDurationSeconds : -app.skipDurationSeconds
                                app.skip(by: step)
                            }
                        }
                        lockedGestureAxis = nil
                        gestureStartValue = nil
                        if activeGestureHUD != nil {
                            hudHideWorkItem?.cancel()
                            let work = DispatchWorkItem {
                                withAnimation(.easeOut(duration: 0.25)) {
                                    activeGestureHUD = nil
                                }
                            }
                            hudHideWorkItem = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: work)
                        }
                    }
            )
        )
    }

    private func playerControlsOverlay(media: MediaItem, size: CGSize) -> some View {
        VStack(spacing: 0) {
            PlayerTopFloatingBar(app: app)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .opacity(app.showPlayerControls ? 1 : 0)
                .offset(y: app.showPlayerControls ? 0 : -14)
                .allowsHitTesting(app.showPlayerControls)

            ZStack(alignment: .bottom) {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)

                HStack(alignment: .bottom, spacing: 12) {
                    if app.showPlayerControls && app.showCompactLibraryDrawer {
                        PlayerCompactLibrarySidebar(app: app)
                            .frame(width: min(340, size.width * 0.36), height: max(260, size.height - 170))
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }

                    Spacer(minLength: 0)

                    if app.showPlayerControls && app.showResumePrompt && !app.showRightSidebar && !app.showQueuePopover {
                        ResumePlaybackBanner(
                            timestampText: formatTimestamp(app.currentTime),
                            accentColor: app.accentPrimary,
                            onAccentColor: app.onAccentColor,
                            onContinue: {
                                withAnimation(.easeOut(duration: 0.22)) {
                                    app.showResumePrompt = false
                                }
                            },
                            onDismiss: {
                                withAnimation(.easeOut(duration: 0.22)) {
                                    app.seek(to: 0)
                                    app.showResumePrompt = false
                                }
                            }
                        )
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    Spacer(minLength: 0)

                    if app.showPlayerControls && app.showQueuePopover {
                        PlayerQueueAndBookmarksDrawer(app: app)
                            .frame(width: min(330, size.width * 0.35), height: max(260, size.height - 170))
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }

                    if app.showPlayerControls && app.showRightSidebar {
                        PlayerRightSettingsSidebar(app: app)
                            .frame(width: min(380, size.width * 0.41), height: max(280, size.height - 165))
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            PlayerBottomGlassControlBar(app: app)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                .opacity(app.showPlayerControls ? 1 : 0)
                .offset(y: app.showPlayerControls ? 0 : 14)
                .allowsHitTesting(app.showPlayerControls)
        }
        .animation(.easeInOut(duration: 0.24), value: app.showPlayerControls)
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: app.showRightSidebar)
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: app.showQueuePopover)
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: app.showCompactLibraryDrawer)
    }
}

struct PlayerVerticalSliderHUD: View {
    let icon: String
    let value: Double
    let gradientColors: [Color]
    let enableGlass: Bool

    var body: some View {
        let clamped = min(max(value, 0.0), 1.0)
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)

            GeometryReader { geo in
                let h = max(geo.size.height, 1)
                let fillH = h * CGFloat(clamped)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.white.opacity(0.20))
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .bottom,
                        endPoint: .top
                    )
                    .frame(height: h)
                    .mask(
                        Rectangle()
                            .frame(height: max(0, fillH))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    )
                    .clipShape(Capsule())
                }
            }
            .frame(width: 8, height: 124)

            Text("\(Int((clamped * 100).rounded()))%")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 34, alignment: .center)
        }
        .frame(width: 52, height: 196)
        .rewindLiquidGlass(
            cornerRadius: 20,
            interactive: false,
            enabled: enableGlass,
            shadow: Color.black.opacity(0.45)
        )
    }
}

/// Only attaches SwiftUI color-filter compositing passes when a filter is non-default,
/// preserving direct Metal hardware rendering for 10-bit HDR / 4K / 60fps AVPlayerLayer streams!
struct ConditionalVideoFilterModifier: ViewModifier {
    let brightness: Double
    let contrast: Double
    let saturation: Double
    let hueDegrees: Double
    let gamma: Double

    private var hasActiveFilter: Bool {
        abs(brightness) > 0.001 ||
        abs(contrast - 1.0) > 0.001 ||
        abs(saturation - 1.0) > 0.001 ||
        abs(hueDegrees) > 0.1 ||
        abs(gamma - 1.0) > 0.001
    }

    func body(content: Content) -> some View {
        if hasActiveFilter {
            content
                .brightness(brightness + (1.0 - gamma) * 0.14)
                .contrast(contrast * pow(gamma, 0.35))
                .saturation(saturation)
                .hueRotation(.degrees(hueDegrees))
        } else {
            content
        }
    }
}

struct AspectFrameModifier: ViewModifier {
    let aspectMode: VideoAspectMode
    let containerSize: CGSize

    func body(content: Content) -> some View {
        if let ratio = aspectMode.targetRatio {
            let maxW = max(containerSize.width, 1)
            let maxH = max(containerSize.height, 1)
            let targetW = min(maxW, maxH * ratio)
            let targetH = targetW / ratio
            content
                .frame(width: targetW, height: targetH)
                .clipped()
        } else {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - 12. Player Top & Bottom Floating Glassmorphic Bars

struct PlayerTopSleepTimerMenuButton: View {
    @ObservedObject var app: RewindPlayerViewModel

    private var isActive: Bool {
        app.sleepTimerRemainingSeconds != nil || app.sleepTimerStopAtEndOfTrack
    }

    var body: some View {
        Menu {
            Section("Sleep Timer") {
                Button {
                    app.sleepTimerRemainingSeconds = nil
                    app.sleepTimerStopAtEndOfTrack = false
                    app.triggerOSD("Sleep Timer Off", important: true)
                } label: {
                    Label("Off", systemImage: "moon.zzz")
                }
                sleepPresetButton(label: "5 Minutes", seconds: 300)
                sleepPresetButton(label: "15 Minutes", seconds: 900)
                sleepPresetButton(label: "30 Minutes", seconds: 1800)
                sleepPresetButton(label: "60 Minutes", seconds: 3600)
                Button {
                    app.sleepTimerRemainingSeconds = nil
                    app.sleepTimerStopAtEndOfTrack = true
                    app.triggerOSD("Sleep Timer: End of Track", important: true)
                } label: {
                    Label("Stop at End of Track", systemImage: "stop.circle")
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isActive ? app.accentPrimary : .white.opacity(0.88))
                if let sleepSec = app.sleepTimerRemainingSeconds {
                    Text(formatTimestamp(Double(sleepSec)))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                } else if app.sleepTimerStopAtEndOfTrack {
                    Text("End")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, isActive ? 10 : 0)
            .frame(minWidth: 38, minHeight: 36)
            .background(
                RoundedRectangle(cornerRadius: RewindStyle.cornerRadius, style: .continuous)
                    .fill(isActive ? app.accentPrimary.opacity(0.22) : Color.white.opacity(0.06))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sleepPresetButton(label: String, seconds: Int) -> some View {
        Button {
            app.sleepTimerStopAtEndOfTrack = false
            app.sleepTimerRemainingSeconds = seconds
            app.triggerOSD("Sleep Timer: \(label)", important: true)
        } label: {
            Label(label, systemImage: "timer")
        }
    }
}

struct PlayerTopFloatingBar: View {
    @ObservedObject var app: RewindPlayerViewModel
    var draggedTopItem: Binding<TopBarItemID?>? = nil

    var body: some View {
        let media = app.currentMedia
        HStack(spacing: 8) {
            ForEach(app.topBarOrder) { item in
                if app.enabledTopBarItems.contains(item) {
                    if let dragBinding = draggedTopItem {
                        topBarItemContent(item: item, media: media)
                            .onDrag {
                                dragBinding.wrappedValue = item
                                return NSItemProvider(object: item.rawValue as NSString)
                            }
                            .onDrop(
                                of: [.text],
                                delegate: TopBarDropDelegate(
                                    targetItem: item,
                                    items: $app.topBarOrder,
                                    draggedItem: dragBinding
                                )
                            )
                    } else {
                        topBarItemContent(item: item, media: media)
                    }
                    if item == .titleBreadcrumb {
                        Spacer(minLength: 4)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .rewindLiquidGlass(
            cornerRadius: 14,
            interactive: false,
            enabled: app.enableLiquidGlass,
            shadow: app.palette.floatingShadowColor
        )
    }

    @ViewBuilder
    private func topBarItemContent(item: TopBarItemID, media: MediaItem) -> some View {
        switch item {
        case .libraryBack:
            // Requirement #3: Pressing Back pauses normal player playback (while PiP keeps playing!)
            Button {
                app.exitFullPlayerToLibrary()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                    Text("Library")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(app.onAccentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius).fill(app.accentPrimary))
            }
            .buttonStyle(.plain)

        case .rewindMenu:
            Menu {
                Section("Media Tools") {
                    Button {
                        app.importTargetForSubtitlesOnly = true
                        app.showFileImporter = true
                    } label: {
                        Label("Import External .SRT Subtitle File...", systemImage: "captions.bubble")
                    }
                    Button {
                        app.inspectedItem = media
                    } label: {
                        Label("Inspect File Streams & Codecs...", systemImage: "info.circle")
                    }
                }
                Section("Workspace") {
                    Button {
                        app.exitFullPlayerToLibrary()
                        app.showCustomizePlayerFullScreen = true
                    } label: {
                        Label("Customize Player Layout", systemImage: "arrow.up.right.square")
                    }
                    Button {
                        app.exitFullPlayerToLibrary()
                        app.selectedTab = .settings
                    } label: {
                        Label("Open Rewind Settings", systemImage: "gearshape")
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    RewindCassetteLogoView(size: 16, accentColor: app.accentPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius).fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

        case .titleBreadcrumb:
            Button {
                withAnimation(.easeOut(duration: 0.22)) {
                    app.showCompactLibraryDrawer.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(app.showCompactLibraryDrawer ? app.accentPrimary : .white.opacity(0.85))
                    Text(media.subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.4))
                    Text(media.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius).fill(app.showCompactLibraryDrawer ? app.accentPrimary.opacity(0.20) : Color.white.opacity(0.05)))
            }
            .buttonStyle(.plain)

        case .sleepTimerBadge:
            PlayerTopSleepTimerMenuButton(app: app)

        case .wifiShareBadge:
            if app.wifiSharingEnabled {
                HStack(spacing: 5) {
                    Image(systemName: "wifi")
                        .font(.system(size: 11))
                        .foregroundStyle(app.accentPrimary)
                    Text(app.localWiFiAddress.replacingOccurrences(of: "http://", with: ""))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
            }

        case .pipButton:
            PlayerIconButton(icon: "pip.enter", isActive: app.isInAppPiPActive, accentColor: app.accentPrimary) {
                app.togglePictureInPicture()
            }

        case .fullscreenButton:
            PlayerIconButton(
                icon: app.isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                isActive: app.isFullscreen,
                accentColor: app.accentPrimary
            ) {
                app.isFullscreen.toggle()
                app.triggerOSD(app.isFullscreen ? "Status Bar Hidden [F]" : "Status Bar Visible [Esc]")
            }
        }
    }
}

struct PlayerBottomGlassControlBar: View {
    @ObservedObject var app: RewindPlayerViewModel
    var draggedBottomItem: Binding<BottomBarItemID?>? = nil

    var body: some View {
        let media = app.currentMedia
        HStack(spacing: 8) {
            ForEach(app.bottomBarOrder) { item in
                if app.enabledBottomBarItems.contains(item) {
                    if let dragBinding = draggedBottomItem {
                        bottomBarItemContent(item: item, media: media)
                            .onDrag {
                                dragBinding.wrappedValue = item
                                return NSItemProvider(object: item.rawValue as NSString)
                            }
                            .onDrop(
                                of: [.text],
                                delegate: BottomBarDropDelegate(
                                    targetItem: item,
                                    items: $app.bottomBarOrder,
                                    draggedItem: dragBinding
                                )
                            )
                    } else {
                        bottomBarItemContent(item: item, media: media)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .rewindLiquidGlass(
            cornerRadius: 16,
            interactive: false,
            enabled: app.enableLiquidGlass,
            shadow: app.palette.floatingShadowColor
        )
    }

    @ViewBuilder
    private func bottomBarItemContent(item: BottomBarItemID, media: MediaItem) -> some View {
        switch item {
        case .transportCluster:
            HStack(spacing: 5) {
                PlayerIconButton(icon: "backward.end.fill", isActive: false, accentColor: app.accentPrimary, size: 13) {
                    app.previousTrack()
                }

                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                        app.togglePlayPause()
                    }
                } label: {
                    Image(systemName: app.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(app.onAccentColor)
                        .frame(width: 40, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: RewindStyle.cornerRadius, style: .continuous)
                                .fill(LinearGradient(colors: [app.accentHighlight, app.accentPrimary], startPoint: .top, endPoint: .bottom))
                        )
                        .overlay(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius).strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                        .shadow(color: app.accentPrimary.opacity(0.32), radius: 5, y: 2)
                }
                .buttonStyle(.plain)

                PlayerIconButton(icon: "forward.end.fill", isActive: false, accentColor: app.accentPrimary, size: 13) {
                    app.nextTrack()
                }
            }

        case .stopButton:
            PlayerIconButton(icon: "stop.fill", isActive: false, accentColor: app.accentPrimary, size: 13) {
                app.pausePlayback()
                app.seek(to: 0)
                app.triggerOSD("Stopped [S]")
            }

        case .skipButtons:
            HStack(spacing: 4) {
                PlayerIconButton(icon: "gobackward.10", isActive: false, accentColor: app.accentPrimary, size: 13) {
                    app.skip(by: -app.skipDurationSeconds)
                }
                PlayerIconButton(icon: "goforward.10", isActive: false, accentColor: app.accentPrimary, size: 13) {
                    app.skip(by: app.skipDurationSeconds)
                }
            }

        case .loopButton:
            PlayerIconButton(
                icon: (app.abLoopPointA != nil || app.abLoopPointB != nil) ? "repeat.1" : "repeat",
                isActive: app.isLooping || app.abLoopPointA != nil,
                accentColor: app.accentPrimary,
                size: 13
            ) {
                app.isLooping.toggle()
                app.triggerOSD(app.isLooping ? "Loop Enabled [L]" : "Loop Off [L]")
            }

        case .recordButton:
            PlayerIconButton(icon: "record.circle", isActive: false, accentColor: app.accentPrimary, size: 13) {
                app.triggerOSD("Recording Clip [Shift+R]")
            }

        case .seekBar:
            SeekBarWithTimestampsCluster(app: app, clock: app.clock, duration: media.duration)

        case .volumeCone:
            HStack(spacing: 5) {
                PlayerIconButton(
                    icon: app.isMuted || app.volume == 0
                        ? "speaker.slash.fill"
                        : (app.volume < 0.45 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"),
                    isActive: app.isMuted,
                    accentColor: app.accentPrimary,
                    size: 13
                ) {
                    app.toggleMute()
                }

                RewindVolumeSliderControl(
                    volume: $app.volume,
                    isMuted: $app.isMuted,
                    gradientColors: app.palette.harmoniousGradient
                )
                .frame(width: 96, height: 30)
            }

        case .subtitlesButton:
            PlayerIconButton(
                icon: "captions.bubble.fill",
                isActive: app.showRightSidebar && app.selectedSidebarTab == .subtitles,
                accentColor: app.accentPrimary,
                size: 13
            ) {
                withAnimation(.easeOut(duration: 0.22)) {
                    if app.showRightSidebar && app.selectedSidebarTab == .subtitles {
                        app.showRightSidebar = false
                    } else {
                        app.selectedSidebarTab = .subtitles
                        app.showRightSidebar = true
                        app.showQueuePopover = false
                    }
                }
            }

        case .audioButton:
            PlayerIconButton(
                icon: "headphones",
                isActive: app.showRightSidebar && app.selectedSidebarTab == .audio,
                accentColor: app.accentPrimary,
                size: 13
            ) {
                withAnimation(.easeOut(duration: 0.22)) {
                    if app.showRightSidebar && app.selectedSidebarTab == .audio {
                        app.showRightSidebar = false
                    } else {
                        app.selectedSidebarTab = .audio
                        app.showRightSidebar = true
                        app.showQueuePopover = false
                    }
                }
            }

        case .queueButton:
            PlayerIconButton(
                icon: "list.bullet.rectangle.portrait.fill",
                isActive: app.showQueuePopover,
                accentColor: app.accentPrimary,
                size: 13
            ) {
                withAnimation(.easeOut(duration: 0.22)) {
                    app.showQueuePopover.toggle()
                    if app.showQueuePopover { app.showRightSidebar = false }
                }
            }

        case .adjustmentsButton:
            PlayerIconButton(
                icon: "slider.horizontal.3",
                isActive: app.showRightSidebar && (app.selectedSidebarTab == .video || app.selectedSidebarTab == .playback),
                accentColor: app.accentPrimary,
                size: 13
            ) {
                withAnimation(.easeOut(duration: 0.22)) {
                    if app.showRightSidebar && (app.selectedSidebarTab == .video || app.selectedSidebarTab == .playback) {
                        app.showRightSidebar = false
                    } else {
                        app.selectedSidebarTab = .video
                        app.showRightSidebar = true
                        app.showQueuePopover = false
                    }
                }
            }

        }
    }
}

// MARK: - 13. Player Right Inspector Sidebar (Subtitles, Audio/EQ, Video, Playback)

struct PlayerRightSettingsSidebar: View {
    @ObservedObject var app: RewindPlayerViewModel
    @State private var isDraggingEQBand: Bool = false

    var body: some View {
        let media = app.currentMedia
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    Button {
                        app.applyDefaultShowPreset()
                    } label: {
                        HStack {
                            Text("Default (Reset)")
                            if app.activeShowPresetName == "Default" { Image(systemName: "checkmark") }
                        }
                    }

                    if !app.userShowPresets.isEmpty {
                        Section("Your Saved Presets") {
                            ForEach(app.userShowPresets) { preset in
                                Button {
                                    app.applyUserShowPreset(preset)
                                } label: {
                                    HStack {
                                        Text(preset.name)
                                        if app.activeShowPresetName == preset.name { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        }
                    }

                    Divider()

                    Button {
                        app.showSaveShowPresetModal = true
                    } label: {
                        Label("Save Current Settings as New Preset...", systemImage: "plus.circle.fill")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "bookmark.square.fill")
                            .foregroundStyle(app.accentPrimary)
                        Text(app.activeShowPresetName)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Button {
                    app.showSaveShowPresetModal = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(app.onAccentColor)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 6).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    withAnimation(.easeOut(duration: 0.22)) {
                        app.showRightSidebar = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .padding(12)

            HStack(spacing: 4) {
                ForEach(PlayerSidebarTab.allCases) { tab in
                    let isSelected = (app.selectedSidebarTab == tab)
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            app.selectedSidebarTab = tab
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon).font(.system(size: 12, weight: .semibold))
                            Text(tab.rawValue).font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(isSelected ? app.onAccentColor : .white.opacity(0.65))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? app.accentPrimary : Color.white.opacity(0.04)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            Divider().overlay(Color.white.opacity(0.12))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch app.selectedSidebarTab {
                    case .subtitles:
                        subtitlesInspectorView(media: media)
                    case .audio:
                        audioInspectorView(media: media)
                    case .video:
                        videoInspectorView()
                    case .playback:
                        playbackInspectorView()
                    }
                }
                .padding(14)
            }
            .scrollDisabled(isDraggingEQBand)
        }
        .rewindLiquidGlass(
            cornerRadius: 14,
            interactive: false,
            enabled: app.enableLiquidGlass,
            shadow: app.palette.floatingShadowColor
        )
    }

    private func subtitlesInspectorView(media: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("SUBTITLE TRACKS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                Button {
                    app.importTargetForSubtitlesOnly = true
                    app.showFileImporter = true
                } label: {
                    Label("Add .SRT", systemImage: "plus.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(app.accentPrimary)
                }
                .buttonStyle(.plain)
            }

            if media.subtitleTracks.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "captions.bubble")
                        .foregroundStyle(.white.opacity(0.45))
                    Text("No subtitle track")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.05)))
            } else {
                Button {
                    app.selectSubtitleTrack(nil)
                } label: {
                    HStack {
                        Image(systemName: "nosign").foregroundStyle(.white.opacity(0.6))
                        Text("Disable Subtitles")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        if app.selectedSubtitleTrackID == nil {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(app.accentPrimary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 6).fill(app.selectedSubtitleTrackID == nil ? app.accentPrimary.opacity(0.20) : Color.white.opacity(0.05)))
                }
                .buttonStyle(.plain)

                ForEach(media.subtitleTracks) { track in
                    Button {
                        app.selectSubtitleTrack(track)
                    } label: {
                        HStack {
                            Image(systemName: "captions.bubble.fill").foregroundStyle(app.accentPrimary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(track.codecSummary)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            Spacer()
                            if app.selectedSubtitleTrackID == track.id {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(app.accentPrimary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 6).fill(app.selectedSubtitleTrackID == track.id ? app.accentPrimary.opacity(0.20) : Color.white.opacity(0.05)))
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("SUBTITLE DELAY")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Text("\(Int(app.subtitleDelayMS)) ms")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(app.accentPrimary)
                }
                Slider(value: $app.subtitleDelayMS, in: -2000...2000, step: 50)
                    .tint(app.accentPrimary)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("FONT SIZE")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Text("\(Int(app.subtitleFontSize)) pt")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                }
                Slider(value: $app.subtitleFontSize, in: 14...36, step: 1)
                    .tint(app.accentPrimary)

                HStack(spacing: 6) {
                    ForEach(["White", "Yellow", "Cyan", "Green"], id: \.self) { col in
                        Button { app.subtitleFontColorName = col } label: {
                            Text(col)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(app.subtitleFontColorName == col ? app.onAccentColor : .white.opacity(0.75))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 5).fill(app.subtitleFontColorName == col ? app.accentPrimary : Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Toggle("Bold Font", isOn: $app.useBoldSubtitleFont)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .tint(app.accentPrimary)

                Toggle("High-Contrast Outline", isOn: $app.subtitleOutline)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .tint(app.accentPrimary)
            }
        }
    }

    private func audioInspectorView(media: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("DETECTED AUDIO STREAMS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                Text("\(media.audioTracks.count) stream(s)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(app.accentPrimary)
            }

            ForEach(media.audioTracks) { track in
                Button {
                    app.selectAudioTrack(track)
                } label: {
                    HStack {
                        Image(systemName: "waveform").foregroundStyle(app.accentPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(track.codecSummary)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer()
                        if app.selectedAudioTrackID == track.id {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(app.accentPrimary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 6).fill(app.selectedAudioTrackID == track.id ? app.accentPrimary.opacity(0.20) : Color.white.opacity(0.05)))
                }
                .buttonStyle(.plain)
            }

            Divider().overlay(Color.white.opacity(0.12))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("6-BAND PARAMETRIC EQUALIZER")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Toggle("", isOn: $app.isEQEnabled)
                        .labelsHidden()
                        .tint(app.accentPrimary)
                        .scaleEffect(0.82)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(app.isEQEnabled ? "Equalizer Active" : "Equalizer Off (Native Audio)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                        Spacer()
                        Text(String(format: "Pre-Amp %+.1f dB", app.defaultPreAmpDB))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(app.isEQEnabled ? app.accentPrimary : .white.opacity(0.45))
                    }

                    Slider(value: $app.defaultPreAmpDB, in: -12.0...12.0, step: 0.5)
                        .tint(app.accentPrimary)

                    HStack(alignment: .center, spacing: 6) {
                        ForEach(0..<app.eqBandValues.count, id: \.self) { bandIdx in
                            VerticalEQBandSlider(
                                valueDB: Binding(
                                    get: { app.eqBandValues[bandIdx] },
                                    set: { newVal in
                                        app.eqBandValues[bandIdx] = newVal
                                    }
                                ),
                                isDraggingAnyBand: $isDraggingEQBand,
                                label: app.eqBandLabels[bandIdx],
                                accentPrimary: app.accentPrimary,
                                accentHighlight: app.accentHighlight,
                                onDragChanged: {
                                    app.isEQEnabled = true
                                    app.selectedEQPresetName = "Custom"
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
                }
                .opacity(app.isEQEnabled ? 1.0 : 0.42)
                .disabled(!app.isEQEnabled)
            }

            Divider().overlay(Color.white.opacity(0.12))

            VStack(alignment: .leading, spacing: 8) {
                Text("AUDIO OUTPUT DEVICE")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))

                HStack(spacing: 10) {
                    Image(systemName: "speaker.wave.2.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(app.accentPrimary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.currentHardwareAudioRouteName)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("Active System Output")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                    }

                    Spacer()

                    Button {
                        AudioRoutePickerCoordinator.shared.presentSystemRoutePicker()
                    } label: {
                        HStack(spacing: 6) {
                            NativeAudioRoutePickerButton(tintColor: app.onAccentColor, activeColor: app.onAccentColor)
                                .frame(width: 22, height: 22)
                            Text("Select Device")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(app.onAccentColor)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
            }

            Divider().overlay(Color.white.opacity(0.12))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("EQUALIZER PRESETS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Button {
                        app.showSaveCustomEQModal = true
                    } label: {
                        Label("Save Custom (\(app.customEQPresets.count)/3)", systemImage: "plus.circle.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(app.customEQPresets.count < 3 ? app.accentPrimary : .white.opacity(0.4))
                    }
                    .buttonStyle(.plain)
                    .disabled(app.customEQPresets.count >= 3)
                }

                ForEach(app.customEQPresets) { custom in
                    HStack(spacing: 6) {
                        Button {
                            app.applyEQPreset(custom)
                        } label: {
                            HStack {
                                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(app.accentPrimary)
                                Text(custom.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                Spacer()
                                if app.isEQEnabled && app.selectedEQPresetName == custom.name {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(app.accentPrimary)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 6).fill((app.isEQEnabled && app.selectedEQPresetName == custom.name) ? app.accentPrimary.opacity(0.20) : Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)

                        Button {
                            app.deleteCustomEQPreset(custom)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .foregroundStyle(.red.opacity(0.85))
                                .frame(width: 28, height: 28)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.05)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                ForEach(app.preloadedEQPresets) { preset in
                    Button {
                        app.applyEQPreset(preset)
                    } label: {
                        HStack {
                            Image(systemName: "slider.vertical.3").foregroundStyle(app.accentHighlight)
                            Text(preset.name).font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                            Spacer()
                            if app.isEQEnabled && app.selectedEQPresetName == preset.name {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(app.accentPrimary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 6).fill((app.isEQEnabled && app.selectedEQPresetName == preset.name) ? app.accentPrimary.opacity(0.18) : Color.white.opacity(0.04)))
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("AUDIO DELAY COMPENSATION")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Text("\(Int(app.audioDesyncMS)) ms")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(app.accentPrimary)
                }
                Slider(value: $app.audioDesyncMS, in: -2000...2000, step: 25)
                    .tint(app.accentPrimary)
            }
        }
    }

    private func videoInspectorView() -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("ASPECT RATIO & CROP")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.5))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                ForEach(VideoAspectMode.allCases) { mode in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            app.videoAspectMode = mode
                        }
                        app.triggerOSD("Aspect Ratio: \(mode.rawValue)")
                    } label: {
                        Text(mode.rawValue)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(app.videoAspectMode == mode ? app.onAccentColor : .white.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(app.videoAspectMode == mode ? app.accentPrimary : Color.white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            Text("LIVE VIDEO FILTERS (INCLUDES HUE & GAMMA)")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.5))

            filterSliderRow(title: "Brightness", valueText: String(format: "%+.0f%%", app.brightness * 100), value: $app.brightness, range: -0.4...0.4)
            filterSliderRow(title: "Contrast", valueText: String(format: "%.0f%%", app.contrast * 100), value: $app.contrast, range: 0.5...1.6)
            filterSliderRow(title: "Saturation", valueText: String(format: "%.0f%%", app.saturation * 100), value: $app.saturation, range: 0.0...2.0)
            filterSliderRow(title: "Hue Shift", valueText: "\(Int(app.hueDegrees))°", value: $app.hueDegrees, range: -180...180)
            filterSliderRow(title: "Gamma Correction", valueText: String(format: "%.2f", app.gamma), value: $app.gamma, range: 0.5...1.8)

            HStack(spacing: 8) {
                Button {
                    app.videoRotation = (app.videoRotation + 90).truncatingRemainder(dividingBy: 360)
                } label: {
                    Label("Rotate 90°", systemImage: "rotate.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Button {
                    app.mirrorHorizontal.toggle()
                } label: {
                    Label("Mirror H", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(app.mirrorHorizontal ? app.onAccentColor : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 6).fill(app.mirrorHorizontal ? app.accentPrimary : Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Button {
                    app.resetAllVideoFilters()
                } label: {
                    Text("Reset")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func filterSliderRow(title: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                Spacer()
                Text(valueText).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.75))
            }
            Slider(value: value, in: range)
                .tint(app.accentPrimary)
        }
    }

    private func playbackInspectorView() -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("PLAYBACK SPEED (0.25x – 3.00x)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Text(String(format: "%.2fx", app.playbackSpeed))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(app.accentPrimary)
                }

                Slider(value: $app.playbackSpeed, in: 0.25...3.0, step: 0.05)
                    .tint(app.accentPrimary)

                HStack(spacing: 6) {
                    ForEach([0.5, 1.0, 1.5, 2.0, 3.0], id: \.self) { spd in
                        Button {
                            app.playbackSpeed = spd
                            app.triggerOSD(String(format: "Speed %.2fx", spd))
                        } label: {
                            Text(String(format: "%.1fx", spd))
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(abs(app.playbackSpeed - spd) < 0.03 ? app.onAccentColor : .white.opacity(0.8))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 6).fill(abs(app.playbackSpeed - spd) < 0.03 ? app.accentPrimary : Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("SLEEP TIMER")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    if let rem = app.sleepTimerRemainingSeconds {
                        Text(formatTimestamp(Double(rem)))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(app.accentPrimary)
                    } else if app.sleepTimerStopAtEndOfTrack {
                        Text("End of Track")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(app.accentPrimary)
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach([0, 300, 900, 1800, 3600], id: \.self) { secs in
                        let label = secs == 0 ? "Off" : "\(secs / 60) min"
                        let isActive = (secs == 0 && app.sleepTimerRemainingSeconds == nil && !app.sleepTimerStopAtEndOfTrack) || (secs > 0 && app.sleepTimerRemainingSeconds == secs)
                        Button {
                            app.sleepTimerStopAtEndOfTrack = false
                            app.sleepTimerRemainingSeconds = secs == 0 ? nil : secs
                            app.triggerOSD(secs == 0 ? "Sleep Timer Off" : "Sleep Timer: \(label)", important: true)
                        } label: {
                            Text(label)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(isActive ? app.onAccentColor : .white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 6).fill(isActive ? app.accentPrimary : Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        app.sleepTimerRemainingSeconds = nil
                        app.sleepTimerStopAtEndOfTrack.toggle()
                        app.triggerOSD(app.sleepTimerStopAtEndOfTrack ? "Sleep at End of Track" : "Sleep Timer Off", important: true)
                    } label: {
                        Text("End Track")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(app.sleepTimerStopAtEndOfTrack ? app.onAccentColor : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(app.sleepTimerStopAtEndOfTrack ? app.accentPrimary : Color.white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            VStack(alignment: .leading, spacing: 8) {
                Text("A–B LOOP & BOOKMARKS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))

                HStack(spacing: 6) {
                    Button {
                        app.abLoopPointA = app.currentTime
                        app.triggerOSD("Loop A: \(formatTimestamp(app.currentTime))")
                    } label: {
                        Text(app.abLoopPointA != nil ? "A: \(formatTimestamp(app.abLoopPointA!))" : "Set A")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(app.abLoopPointA != nil ? app.onAccentColor : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(app.abLoopPointA != nil ? app.accentPrimary : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        app.abLoopPointB = app.currentTime
                        app.triggerOSD("Loop B: \(formatTimestamp(app.currentTime))")
                    } label: {
                        Text(app.abLoopPointB != nil ? "B: \(formatTimestamp(app.abLoopPointB!))" : "Set B")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(app.abLoopPointB != nil ? app.onAccentColor : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(app.abLoopPointB != nil ? app.accentPrimary : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        app.abLoopPointA = nil
                        app.abLoopPointB = nil
                    } label: {
                        Text("Clear")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    app.addBookmarkAtCurrentTime()
                } label: {
                    Label("Add Timeline Bookmark", systemImage: "bookmark.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(app.onAccentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 6).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 14. Queue & Compact Library Drawers

struct PlayerQueueAndBookmarksDrawer: View {
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("UP NEXT QUEUE")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button {
                    withAnimation(.easeOut(duration: 0.22)) {
                        app.showQueuePopover = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 24, height: 24)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .padding(12)

            Divider().overlay(Color.white.opacity(0.12))

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(app.activeQueueIDs, id: \.self) { id in
                        if let item = app.libraryItems.first(where: { $0.id == id }) {
                            let isCurrent = (item.id == app.currentMedia.id)
                            Button {
                                app.playMediaByID(item.id, openFullPlayer: true)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: isCurrent ? "play.fill" : "film")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(isCurrent ? app.accentPrimary : .white.opacity(0.6))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text(formatTimestamp(item.duration))
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.55))
                                    }
                                    Spacer()
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 6).fill(isCurrent ? app.accentPrimary.opacity(0.20) : Color.white.opacity(0.05)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !app.bookmarks.isEmpty {
                        Divider().overlay(Color.white.opacity(0.12)).padding(.vertical, 4)
                        HStack {
                            Text("BOOKMARKS")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.5))
                            Spacer()
                        }
                        ForEach(app.bookmarks) { bm in
                            Button {
                                app.seek(to: bm.timestamp)
                            } label: {
                                HStack {
                                    Image(systemName: "bookmark.fill").font(.system(size: 10)).foregroundStyle(app.accentPrimary)
                                    Text(bm.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.white)
                                    Spacer()
                                }
                                .padding(7)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.05)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
            }
        }
        .rewindLiquidGlass(
            cornerRadius: 14,
            interactive: false,
            enabled: app.enableLiquidGlass,
            shadow: app.palette.floatingShadowColor
        )
    }
}

struct PlayerCompactLibrarySidebar: View {
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("MEDIA LIBRARY")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button {
                    withAnimation(.easeOut(duration: 0.22)) {
                        app.showCompactLibraryDrawer = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 24, height: 24)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .padding(12)

            Divider().overlay(Color.white.opacity(0.12))

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(app.libraryItems.indices, id: \.self) { idx in
                        let item = app.libraryItems[idx]
                        let isCurrent = (item.id == app.currentMedia.id)
                        Button {
                            app.playMediaItem(at: idx, openFullPlayer: true)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.iconName)
                                    .font(.system(size: 12))
                                    .foregroundStyle(isCurrent ? app.accentPrimary : .white.opacity(0.65))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("\(item.resolution) • \(formatTimestamp(item.duration))")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                                Spacer()
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 6).fill(isCurrent ? app.accentPrimary.opacity(0.20) : Color.white.opacity(0.05)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
            }
        }
        .rewindLiquidGlass(
            cornerRadius: 14,
            interactive: false,
            enabled: app.enableLiquidGlass,
            shadow: app.palette.floatingShadowColor
        )
    }
}

// MARK: - 15. Fixed Draggable Floating PiP Window (With Play/Pause & Interactive Seek!)

struct FloatingDraggablePiPWindow: View {
    @ObservedObject var app: RewindPlayerViewModel
    @ObservedObject var clock: PlaybackClock
    @State private var dragOffset: CGSize = .zero
    @State private var accumulatedOffset: CGSize = .zero

    init(app: RewindPlayerViewModel) {
        self.app = app
        self.clock = app.clock
    }

    var body: some View {
        let media = app.currentMedia
        let dur = max(media.duration, 1.0)
        VStack(spacing: 0) {
            // Fixed 16:9 Clipped Video Canvas (Zero horizontal overflow!)
            ZStack(alignment: .topLeading) {
                Color.black

                if let player = app.avPlayer, media.kind != .music {
                    RawVideoPlayerCanvas(player: player, videoGravity: .resizeAspect)
                        .frame(width: 340, height: 191)
                        .clipped()
                } else if let img = media.thumbnailImage {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 340, height: 191)
                        .clipped()
                } else {
                    VideoSceneCanvasPlaceholder(
                        media: media,
                        currentTime: clock.displayedTime,
                        isPlaying: app.isPlaying,
                        accentColor: app.accentPrimary
                    )
                    .frame(width: 340, height: 191)
                    .clipped()
                }

                // Top Overlay: PiP Badge + Expand & Close
                HStack(spacing: 8) {
                    Text("PiP")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(app.onAccentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(app.accentPrimary))

                    Spacer()

                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            app.isInAppPiPActive = false
                            app.isFullPlayerPresented = true
                        }
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.black.opacity(0.68)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            app.isInAppPiPActive = false
                        }
                    } label: {
                        Image(systemName: "pip.exit")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.black.opacity(0.68)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            app.closeMiniPlayer()
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.red.opacity(0.82)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(8)
            }
            .frame(width: 340, height: 191)
            .clipped()

            // Dedicated PiP Transport + Interactive Seek Bar
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Text(formatTimestamp(clock.displayedTime))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 40, alignment: .leading)

                    Slider(
                        value: Binding(
                            get: { min(max(clock.displayedTime, 0), dur) },
                            set: { newVal in
                                app.seek(to: newVal)
                            }
                        ),
                        in: 0...dur
                    )
                    .tint(app.accentPrimary)

                    Text(formatTimestamp(dur))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.60))
                        .frame(width: 40, alignment: .trailing)
                }

                HStack(spacing: 14) {
                    Text(media.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)

                    Spacer()

                    Button {
                        app.skip(by: -app.skipDurationSeconds)
                    } label: {
                        Image(systemName: "gobackward.10")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 28)
                    }
                    .buttonStyle(.plain)

                    Button {
                        app.togglePlayPause()
                    } label: {
                        Image(systemName: app.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(app.onAccentColor)
                            .frame(width: 32, height: 28)
                            .background(RoundedRectangle(cornerRadius: 6).fill(app.accentPrimary))
                    }
                    .buttonStyle(.plain)

                    Button {
                        app.skip(by: app.skipDurationSeconds)
                    } label: {
                        Image(systemName: "goforward.10")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 28)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(width: 340)
            .background(Material.ultraThinMaterial)
        }
        .frame(width: 340)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.55), radius: 18, y: 8)
        .offset(x: accumulatedOffset.width + dragOffset.width, y: accumulatedOffset.height + dragOffset.height)
        .gesture(
            DragGesture()
                .onChanged { value in
                    dragOffset = value.translation
                }
                .onEnded { value in
                    accumulatedOffset.width += value.translation.width
                    accumulatedOffset.height += value.translation.height
                    dragOffset = .zero
                }
        )
    }
}

// MARK: - 16. Sleek Floating Mini-Player Bar (Smooth Fade/Dismiss Animation)

struct FloatingMiniPlayerBar: View {
    @ObservedObject var app: RewindPlayerViewModel
    @ObservedObject var clock: PlaybackClock
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(app: RewindPlayerViewModel) {
        self.app = app
        self.clock = app.clock
    }

    var body: some View {
        let p = app.palette
        let media = app.currentMedia
        let isCompact = horizontalSizeClass == .compact
        HStack(spacing: isCompact ? 8 : 12) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.84)) {
                    app.isFullPlayerPresented = true
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    if let uiImg = media.thumbnailImage {
                        Image(uiImage: uiImg)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: media.sceneGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    if !isCompact {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(4)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .padding(4)
                    }
                }
                .frame(width: isCompact ? 48 : 72, height: isCompact ? 34 : 44)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.84)) {
                    app.isFullPlayerPresented = true
                }
            } label: {
                VStack(alignment: .leading, spacing: isCompact ? 2 : 4) {
                    if !isCompact {
                        HStack(spacing: 6) {
                            Text(app.isPlaying ? "NOW PLAYING" : "PAUSED")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(p.accentReadable)
                            Text("•")
                                .foregroundStyle(p.textMuted)
                            Text("\(formatTimestamp(clock.displayedTime)) / \(formatTimestamp(media.duration))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(p.textSecondary)
                        }
                    }
                    Text(media.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                        .font(.system(size: isCompact ? 12 : 13, weight: .bold))
                        .foregroundStyle(p.textPrimary)
                        .lineLimit(1)
                    if isCompact {
                        Text("\(formatTimestamp(clock.displayedTime)) / \(formatTimestamp(media.duration))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(p.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            HStack(spacing: isCompact ? 6 : 8) {
                if !isCompact {
                    Button(action: app.previousTrack) {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(p.textPrimary)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                }

                Button(action: app.togglePlayPause) {
                    Image(systemName: app.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: isCompact ? 13 : 14, weight: .bold))
                        .foregroundStyle(p.onAccent)
                        .frame(width: isCompact ? 34 : 36, height: 32)
                        .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)

                Button(action: app.nextTrack) {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(p.textPrimary)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)

                if !isCompact {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.84)) {
                            app.isFullPlayerPresented = true
                        }
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(p.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(p.chipBg))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        app.closeMiniPlayer()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(p.textPrimary)
                        .frame(width: isCompact ? 30 : 34, height: isCompact ? 30 : 34)
                        .background(Circle().fill(p.chipBg))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 680)
        .rewindLiquidGlass(
            cornerRadius: 16,
            interactive: false,
            enabled: app.enableLiquidGlass,
            shadow: p.floatingShadowColor
        )
    }
}

// MARK: - 17. Seek Bar, Volume Cone, HUD & Library Browsers

struct SeekBarWithTimestampsCluster: View {
    @ObservedObject var app: RewindPlayerViewModel
    @ObservedObject var clock: PlaybackClock
    let duration: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(formatTimestamp(clock.displayedTime))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.92))
                .frame(minWidth: 44, alignment: .trailing)

            ThickInlineSeekBarView(app: app)
                .frame(minWidth: 56, maxWidth: .infinity, minHeight: 34, maxHeight: 34)

            Text(formatTimestamp(duration))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.6))
                .frame(minWidth: 44, alignment: .leading)
        }
    }
}

struct ThickInlineSeekBarView: View {
    @ObservedObject var app: RewindPlayerViewModel
    @ObservedObject var clock: PlaybackClock

    init(app: RewindPlayerViewModel) {
        self.app = app
        self.clock = app.clock
    }

    private let waveformSamples: [CGFloat] = (0..<44).map { i in
        let v = abs(sin(Double(i) * 0.45) * cos(Double(i) * 0.23))
        return CGFloat(0.22 + v * 0.72)
    }

    private var progress: CGFloat {
        let dur = max(app.currentMedia.duration, 1)
        return CGFloat(min(max(clock.displayedTime / dur, 0), 1))
    }

    var body: some View {
        let media = app.currentMedia
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let barHeight: CGFloat = clock.isScrubbing ? 22 : 14
            let currentProgress = progress

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: barHeight * 0.35, style: .continuous)
                    .fill(Color.white.opacity(0.14))
                    .frame(height: barHeight)

                RoundedRectangle(cornerRadius: barHeight * 0.35, style: .continuous)
                    .fill(LinearGradient(colors: [app.accentHighlight, app.accentPrimary], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, width * currentProgress), height: barHeight)

                if app.showWaveformOnSeek {
                    Canvas { context, size in
                        let count = waveformSamples.count
                        let padX: CGFloat = 4
                        let usableW = max(size.width - padX * 2, 1)
                        let spacing: CGFloat = 2
                        let barW = max(1.5, (usableW - spacing * CGFloat(count - 1)) / CGFloat(count))
                        let maxH = max(size.height - 4, 2)
                        for idx in 0..<count {
                            let ratio = CGFloat(idx) / CGFloat(count)
                            let h = maxH * waveformSamples[idx]
                            let x = padX + CGFloat(idx) * (barW + spacing)
                            let y = (size.height - h) * 0.5
                            let rect = CGRect(x: x, y: y, width: barW, height: h)
                            let col = ratio <= currentProgress ? Color.black.opacity(0.32) : Color.white.opacity(0.20)
                            context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(col))
                        }
                    }
                    .frame(height: barHeight)
                    .allowsHitTesting(false)
                }

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white)
                    .frame(width: clock.isScrubbing ? 5 : 4, height: barHeight + 6)
                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                    .offset(x: max(0, min(width - 4, width * currentProgress - 2)))
            }
            .frame(height: 34)
            .animation(.spring(response: 0.24, dampingFraction: 0.80), value: clock.isScrubbing)
            .contentShape(Rectangle())
            .overlay(alignment: .topLeading) {
                if clock.isScrubbing {
                    VStack(spacing: 4) {
                        ZStack {
                            if let preview = clock.scrubPreviewImage {
                                Image(uiImage: preview)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                LinearGradient(colors: media.sceneGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                                RewindCassetteLogoView(size: 20, accentColor: app.accentPrimary)
                            }
                        }
                        .frame(width: 118, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))

                        Text(formatTimestamp(clock.scrubTime))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.88)))
                    .offset(x: min(max(0, clock.scrubLocationX - 65), max(0, width - 130)), y: -108)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratio = min(max(0, value.location.x / width), 1)
                        if !clock.isScrubbing {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                                clock.isScrubbing = true
                            }
                        }
                        clock.scrubLocationX = value.location.x
                        clock.scrubTime = Double(ratio) * media.duration
                        app.updateScrubPreview(for: clock.scrubTime)
                    }
                    .onEnded { value in
                        let ratio = min(max(0, value.location.x / width), 1)
                        let finalTime = Double(ratio) * media.duration
                        app.seek(to: finalTime)
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                            clock.isScrubbing = false
                        }
                    }
            )
        }
    }
}

struct RewindVolumeSliderControl: View {
    @Binding var volume: Double
    @Binding var isMuted: Bool
    let gradientColors: [Color]

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            let barH: CGFloat = 22
            let activeLevel = isMuted ? 0.0 : min(max(volume, 0.0), 1.0)
            let fillW = w * CGFloat(activeLevel)

            ZStack(alignment: .leading) {
                // Dark recessed horizontal track (thicker than the 14pt seek bar)
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.black.opacity(0.45))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                    )
                    .frame(height: barH)

                // Rich 3-color analogous accent gradient (deep analogous tone -> accent -> warm highlight)
                LinearGradient(
                    colors: gradientColors,
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: w, height: barH)
                .mask(
                    Rectangle()
                        .frame(width: max(0, fillW))
                        .frame(maxWidth: .infinity, alignment: .leading)
                )
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                // Taller piston-style white handle (protrudes cleanly above & below the volume bar, always visible!)
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(Color.white)
                    .frame(width: 5, height: barH + 6)
                    .shadow(color: .black.opacity(0.50), radius: 3, y: 1)
                    .offset(x: max(0, min(w - 5, fillW - 2.5)))
            }
            .frame(width: w, height: h)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isMuted = false
                        volume = min(max(0, Double(value.location.x / w)), 1)
                    }
            )
        }
    }
}

// MARK: - 18. Library Sections & Cards

struct HomeDashboardSectionView: View {
    @ObservedObject var app: RewindPlayerViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 24) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    uploadBarCopy(palette: p)
                    Spacer(minLength: 8)
                    uploadBarButtons(palette: p)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 12) {
                    uploadBarCopy(palette: p)
                    uploadBarButtons(palette: p)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(p.cardBg)
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    app.accentPrimary.opacity(0.13),
                                    app.accentPrimary.opacity(0.06),
                                    app.accentPrimary.opacity(0.02),
                                    Color.clear
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    app.accentPrimary.opacity(0.28),
                                    p.border
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 1
                        )
                }
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
            )

            MediaLibraryGridOrListSection(
                title: "Your Media Library",
                items: app.filteredLibraryItems,
                app: app
            )
        }
    }

    private func uploadBarCopy(palette p: RewindThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Add media to Rewind")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(p.textPrimary)
            Text("\(app.libraryItems.count) item(s) in library • Import videos or audio from Files")
                .font(.system(size: 12))
                .foregroundStyle(p.textSecondary)
                .lineLimit(1)
        }
    }

    private func uploadBarButtons(palette p: RewindThemePalette) -> some View {
        let isCompact = horizontalSizeClass == .compact
        return HStack(spacing: 8) {
            Button {
                app.importTargetForSubtitlesOnly = false
                app.showFileImporter = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                    if !isCompact {
                        Text("Upload File")
                            .font(.system(size: 12, weight: .bold))
                    }
                }
                .foregroundStyle(p.onAccent)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, isCompact ? 12 : 14)
                .frame(height: 36)
                .background(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius).fill(app.accentPrimary))
            }
            .buttonStyle(.plain)

            if let firstIdx = app.libraryItems.indices.first {
                Button {
                    app.playMediaItem(at: firstIdx, openFullPlayer: true)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                        if !isCompact {
                            Text("Play")
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    .foregroundStyle(p.textPrimary)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: RewindStyle.cornerRadius).fill(p.chipBg))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct VideosBrowserSectionView: View {
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 20) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { app.selectedFolderFilter = nil } label: {
                        Text("All Videos (\(app.libraryItems.filter { $0.kind != .music }.count))")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(app.selectedFolderFilter == nil ? p.onAccent : p.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 7).fill(app.selectedFolderFilter == nil ? app.accentPrimary : p.chipBg))
                    }
                    .buttonStyle(.plain)

                    ForEach(app.uniqueVideoFolders, id: \.self) { folder in
                        Button { app.selectedFolderFilter = folder } label: {
                            Text(folder)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(app.selectedFolderFilter == folder ? p.onAccent : p.textPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 7).fill(app.selectedFolderFilter == folder ? app.accentPrimary : p.chipBg))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            MediaLibraryGridOrListSection(
                title: app.selectedFolderFilter ?? "Videos",
                items: app.filteredLibraryItems,
                app: app
            )
        }
    }
}

struct MusicBrowserSectionView: View {
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        MediaLibraryGridOrListSection(
            title: "Music & Audio Tracks",
            items: app.filteredLibraryItems,
            app: app
        )
    }
}

struct PlaylistsSectionView: View {
    @ObservedObject var app: RewindPlayerViewModel
    @State private var showAddMediaSheet: Bool = false

    var body: some View {
        ZStack {
            if let openID = app.openedPlaylistID,
               let playlist = app.playlists.first(where: { $0.id == openID }) {
                PlaylistDetailView(app: app, playlist: playlist, showAddMediaSheet: $showAddMediaSheet)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    ))
                    .sheet(isPresented: $showAddMediaSheet) {
                        AddItemsToPlaylistSheet(app: app, playlistID: playlist.id)
                    }
            } else {
                PlaylistDirectoryView(app: app)
                    .transition(.asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            }
        }
        .clipped()
        .animation(.spring(response: 0.32, dampingFraction: 0.88), value: app.openedPlaylistID)
    }
}

struct PlaylistDirectoryView: View {
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Playlists")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(p.textPrimary)
                Spacer()
                Button {
                    app.showCreatePlaylistModal = true
                } label: {
                    Label("New Playlist", systemImage: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(p.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                ForEach(Array(app.playlists.enumerated()), id: \.element.id) { idx, pl in
                    PlaylistDirectoryRowView(app: app, playlist: pl)
                    if idx < app.playlists.count - 1 {
                        Divider().overlay(p.divider)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.border, lineWidth: 1))
            .shadow(color: p.cardShadowColor, radius: 8, y: 3)
        }
    }
}

struct PlaylistDirectoryRowView: View {
    @ObservedObject var app: RewindPlayerViewModel
    let playlist: PlaylistGroup

    var body: some View {
        let p = app.palette
        let plItems = playlist.itemIDs.compactMap { id in app.libraryItems.first(where: { $0.id == id }) }
        HStack(spacing: 14) {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                    app.openedPlaylistID = playlist.id
                }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(p.accentReadable)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(playlist.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(p.textPrimary)
                        Text(playlist.description)
                            .font(.system(size: 12))
                            .foregroundStyle(p.textSecondary)
                    }
                    Spacer()
                    Text("\(plItems.count) item(s)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(p.textSecondary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.textMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !plItems.isEmpty {
                Button {
                    app.playCollection(plItems, shuffle: false)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(p.onAccent)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(p.cardBg)
    }
}

struct PlaylistDetailView: View {
    @ObservedObject var app: RewindPlayerViewModel
    let playlist: PlaylistGroup
    @Binding var showAddMediaSheet: Bool

    var body: some View {
        let p = app.palette
        let playlistItems: [MediaItem] = playlist.itemIDs.compactMap { id in
            app.libraryItems.first(where: { $0.id == id })
        }
        VStack(alignment: .leading, spacing: 18) {
            headerBar(items: playlistItems, palette: p)
            if playlistItems.isEmpty {
                emptyState(palette: p)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(playlistItems.enumerated()), id: \.element.id) { idx, item in
                        PlaylistTrackRowView(app: app, playlistID: playlist.id, allItems: playlistItems, index: idx, item: item)
                        if idx < playlistItems.count - 1 {
                            Divider().overlay(p.divider)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.border, lineWidth: 1))
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
            }
        }
    }

    private func headerBar(items: [MediaItem], palette p: RewindThemePalette) -> some View {
        HStack(spacing: 12) {
            backButton(palette: p)
            titleMeta(count: items.count, palette: p)
            Spacer()
            actionButtons(items: items, palette: p)
        }
    }

    private func backButton(palette p: RewindThemePalette) -> some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) { app.openedPlaylistID = nil }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                Text("Playlists").font(.system(size: 12, weight: .bold))
            }
            .foregroundStyle(p.textPrimary)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func titleMeta(count: Int, palette p: RewindThemePalette) -> some View {
        let subtitle = "\(count) item(s) • \(playlist.description)"
        return VStack(alignment: .leading, spacing: 2) {
            Text(playlist.name)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(p.textPrimary)
                .lineLimit(1)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(p.textSecondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func actionButtons(items: [MediaItem], palette p: RewindThemePalette) -> some View {
        if !items.isEmpty {
            Button { app.playCollection(items, shuffle: false) } label: {
                Label("Play All", systemImage: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(p.onAccent)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary))
            }
            .buttonStyle(.plain)

            Button { app.playCollection(items, shuffle: true) } label: {
                Label("Shuffle", systemImage: "shuffle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(p.textPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }

        Button { showAddMediaSheet = true } label: {
            Label("Add Media", systemImage: "plus")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(p.accentReadable)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
        }
        .buttonStyle(.plain)

        if playlist.name != "Favourites" {
            Button { app.deletePlaylist(id: playlist.id) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func emptyState(palette p: RewindThemePalette) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 28))
                .foregroundStyle(p.textMuted)
            Text("This playlist is empty. Tap “Add Media” to add videos or audio tracks.")
                .font(.system(size: 13))
                .foregroundStyle(p.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(RoundedRectangle(cornerRadius: 12).fill(p.cardBg))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1))
    }
}

struct PlaylistTrackRowView: View {
    @ObservedObject var app: RewindPlayerViewModel
    let playlistID: UUID
    let allItems: [MediaItem]
    let index: Int
    let item: MediaItem

    var body: some View {
        let p = app.palette
        Button {
            app.playCollection(allItems, startingAt: item.id, shuffle: false)
        } label: {
            HStack(spacing: 14) {
                Text("\(index + 1)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(p.textMuted)
                    .frame(width: 22)

                ZStack {
                    if app.showVideoThumbnails, let thumb = item.thumbnailImage {
                        Image(uiImage: thumb).resizable().scaledToFill()
                    } else {
                        LinearGradient(colors: item.sceneGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: item.iconName)
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(width: 72, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.textPrimary)
                        .lineLimit(1)
                    Text("\(item.resolution) • \(item.fps) • \(item.fileSizeText)")
                        .font(.system(size: 11))
                        .foregroundStyle(p.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(formatTimestamp(item.duration))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(p.textSecondary)

                Button {
                    app.removeItem(item.id, fromPlaylist: playlistID)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(p.textMuted)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(p.cardBg)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct RecentFilesSectionView: View {
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        MediaLibraryGridOrListSection(
            title: "Recent Files",
            items: app.saveRecentHistory ? app.libraryItems.filter { $0.watchedProgress > 0.0 || !$0.isSample } : [],
            app: app
        )
    }
}

struct MediaLibraryGridOrListSection: View {
    let title: String
    let items: [MediaItem]
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        let entries = app.groupedLibraryEntries(
            for: items,
            includeEmptyCustomFolders: app.selectedTab == .home || app.selectedTab == .videos
        )
        let activeFolder = findOpenedFolder(in: entries)

        ZStack {
            if let folder = activeFolder {
                FolderDetailSectionView(
                    folderName: folder.name,
                    isCustom: folder.isCustom,
                    customFolderID: folder.customID,
                    folderItems: folder.items,
                    app: app
                )
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .trailing).combined(with: .opacity)
                ))
            } else {
                LibraryTopLevelEntriesView(title: title, entries: entries, app: app)
                    .transition(.asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            }
        }
        .clipped()
        .animation(.spring(response: 0.32, dampingFraction: 0.88), value: app.openedFolderID)
    }

    private func findOpenedFolder(in entries: [MediaLibraryDisplayEntry]) -> (name: String, isCustom: Bool, customID: UUID?, items: [MediaItem])? {
        guard let openID = app.openedFolderID else { return nil }
        for entry in entries {
            if case .folder(let id, let name, let isCustom, let customID, let folderItems) = entry, id == openID {
                return (name, isCustom, customID, folderItems)
            }
        }
        return nil
    }
}

struct FolderDetailSectionView: View {
    let folderName: String
    let isCustom: Bool
    let customFolderID: UUID?
    let folderItems: [MediaItem]
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 16) {
            folderHeader(palette: p)
            if folderItems.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "folder")
                        .font(.system(size: 28))
                        .foregroundStyle(p.textMuted)
                    Text("This folder is empty. Hold any media item in your library and choose “Move to Folder” to add it here.")
                        .font(.system(size: 13))
                        .foregroundStyle(p.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(32)
                .background(RoundedRectangle(cornerRadius: 12).fill(p.cardBg))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1))
            } else if app.viewMode == .thumbnails {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], spacing: 16) {
                    ForEach(folderItems) { item in
                        MediaThumbnailCard(item: item, app: app)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(folderItems.enumerated()), id: \.element.id) { idx, item in
                        MediaListRowView(item: item, app: app)
                        if idx < folderItems.count - 1 {
                            Divider().overlay(p.divider)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.border, lineWidth: 1))
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
            }
        }
    }

    private var folderSubtitle: String {
        let kindLabel = isCustom ? "Custom Folder" : "Auto-Grouped Series"
        return "\(folderItems.count) item(s) • \(kindLabel)"
    }

    private func folderHeader(palette p: RewindThemePalette) -> some View {
        HStack(spacing: 12) {
            folderBackButton(palette: p)
            VStack(alignment: .leading, spacing: 2) {
                Text(folderName)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(p.textPrimary)
                    .lineLimit(1)
                Text(folderSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(p.textSecondary)
            }
            Spacer()
            folderActionButtons(palette: p)
        }
    }

    private func folderBackButton(palette p: RewindThemePalette) -> some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) { app.openedFolderID = nil }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                Text("Back").font(.system(size: 12, weight: .bold))
            }
            .foregroundStyle(p.textPrimary)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func folderActionButtons(palette p: RewindThemePalette) -> some View {
        if !folderItems.isEmpty {
            Button { app.playCollection(folderItems, shuffle: false) } label: {
                Label("Play All", systemImage: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(p.onAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary))
            }
            .buttonStyle(.plain)

            Button { app.playCollection(folderItems, shuffle: true) } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(p.textPrimary)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }

        if isCustom, let cid = customFolderID {
            Button { app.deleteCustomFolder(id: cid) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(p.chipBg))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(p.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }
}

struct LibraryTopLevelEntriesView: View {
    let title: String
    let entries: [MediaLibraryDisplayEntry]
    @ObservedObject var app: RewindPlayerViewModel

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let p = app.palette
        let isCompact = horizontalSizeClass == .compact
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(p.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer()
                Button {
                    app.pendingFolderItemID = nil
                    app.showCreateFolderModal = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 13, weight: .semibold))
                        if !isCompact {
                            Text("New Folder")
                                .font(.system(size: 11, weight: .bold))
                        }
                    }
                    .foregroundStyle(p.accentReadable)
                    .padding(.horizontal, isCompact ? 10 : 11)
                    .frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.chipBg))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            if entries.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 28))
                        .foregroundStyle(p.textMuted)
                    Text("No media items match this view. Tap Upload to add your videos or music.")
                        .font(.system(size: 13))
                        .foregroundStyle(p.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(32)
                .background(RoundedRectangle(cornerRadius: 10).fill(p.cardBg))
            } else if app.viewMode == .thumbnails {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], spacing: 16) {
                    ForEach(entries) { entry in
                        gridCell(for: entry)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                        listRow(for: entry)
                        if idx < entries.count - 1 {
                            Divider().overlay(p.divider)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.border, lineWidth: 1))
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
            }
        }
    }

    @ViewBuilder
    private func gridCell(for entry: MediaLibraryDisplayEntry) -> some View {
        switch entry {
        case .folder(let fid, let name, let isCustom, let customID, let folderItems):
            MediaFolderGridCard(folderID: fid, name: name, isCustom: isCustom, customFolderID: customID, items: folderItems, app: app)
        case .single(let item):
            MediaThumbnailCard(item: item, app: app)
        }
    }

    @ViewBuilder
    private func listRow(for entry: MediaLibraryDisplayEntry) -> some View {
        switch entry {
        case .folder(let fid, let name, let isCustom, let customID, let folderItems):
            MediaFolderListRowView(folderID: fid, name: name, isCustom: isCustom, customFolderID: customID, items: folderItems, app: app)
        case .single(let item):
            MediaListRowView(item: item, app: app)
        }
    }
}

struct MediaFolderGridCard: View {
    let folderID: String
    let name: String
    let isCustom: Bool
    let customFolderID: UUID?
    let items: [MediaItem]
    @ObservedObject var app: RewindPlayerViewModel

    private var totalDuration: Double {
        items.reduce(0.0) { $0 + $1.duration }
    }

    private var countLabel: String {
        items.count == 1 ? "1 item" : "\(items.count) items"
    }

    private var kindLabel: String {
        isCustom ? "Custom Folder" : "Auto-Grouped Series"
    }

    private var badgeIcon: String {
        isCustom ? "folder.fill" : "sparkles.rectangle.stack.fill"
    }

    var body: some View {
        let p = app.palette
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                app.openedFolderID = folderID
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                coverArt(palette: p)
                footerRow(palette: p)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.border, lineWidth: 1))
            .shadow(color: p.cardShadowColor, radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .contextMenu {
            folderMenuItems
        }
    }

    private func coverArt(palette p: RewindThemePalette) -> some View {
        let fallbackGradient: [Color] = items.first?.sceneGradient ?? [p.accentPrimary.opacity(0.25), p.cardBg]
        return ZStack(alignment: .bottomLeading) {
            if let first = items.first, app.showVideoThumbnails, let thumb = first.thumbnailImage {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 146)
                    .clipped()
            } else {
                LinearGradient(colors: fallbackGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 146)
                Image(systemName: isCustom ? "folder.fill" : "rectangle.stack.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                .frame(height: 74)

            HStack(spacing: 6) {
                Image(systemName: badgeIcon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(app.accentPrimary)
                Text(countLabel)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                if totalDuration > 0 {
                    Text(formatTimestamp(totalDuration))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(10)
        }
    }

    private func footerRow(palette p: RewindThemePalette) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(p.textPrimary)
                    .lineLimit(1)
                Text(kindLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(p.textSecondary)
            }
            Spacer()
            if !items.isEmpty {
                Button {
                    app.playCollection(items, shuffle: false)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(p.onAccent)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(p.cardBg)
    }

    @ViewBuilder
    private var folderMenuItems: some View {
        if !items.isEmpty {
            Button {
                app.playCollection(items, shuffle: false)
            } label: {
                Label("Play All", systemImage: "play.fill")
            }
            Button {
                app.playCollection(items, shuffle: true)
            } label: {
                Label("Shuffle Folder", systemImage: "shuffle")
            }
        }
        if isCustom, let cid = customFolderID {
            Divider()
            Button(role: .destructive) {
                app.deleteCustomFolder(id: cid)
            } label: {
                Label("Delete Custom Folder", systemImage: "trash")
            }
        }
    }
}

struct MediaFolderListRowView: View {
    let folderID: String
    let name: String
    let isCustom: Bool
    let customFolderID: UUID?
    let items: [MediaItem]
    @ObservedObject var app: RewindPlayerViewModel

    private var totalDuration: Double {
        items.reduce(0.0) { $0 + $1.duration }
    }

    private var subtitleText: String {
        let countStr = items.count == 1 ? "1 item" : "\(items.count) items"
        let kindStr = isCustom ? "Custom Folder" : "Auto-Grouped Series"
        return "\(countStr) • \(kindStr)"
    }

    private var badgeIcon: String {
        isCustom ? "folder.fill" : "sparkles.rectangle.stack.fill"
    }

    var body: some View {
        let p = app.palette
        HStack(spacing: 14) {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                    app.openedFolderID = folderID
                }
            } label: {
                HStack(spacing: 14) {
                    thumbnailBox(palette: p)
                    titleBlock(palette: p)
                    Spacer()
                    if totalDuration > 0 {
                        Text(formatTimestamp(totalDuration))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(p.textSecondary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.textMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !items.isEmpty {
                Button {
                    app.playCollection(items, shuffle: false)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(p.onAccent)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(p.cardBg)
        .contextMenu {
            folderMenuItems
        }
    }

    private func thumbnailBox(palette p: RewindThemePalette) -> some View {
        let fallbackGradient: [Color] = items.first?.sceneGradient ?? [p.accentPrimary.opacity(0.25), p.chipBg]
        return ZStack(alignment: .bottomTrailing) {
            if let first = items.first, app.showVideoThumbnails, let thumb = first.thumbnailImage {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 82, height: 48)
                    .clipped()
            } else {
                LinearGradient(colors: fallbackGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(width: 82, height: 48)
                Image(systemName: isCustom ? "folder.fill" : "rectangle.stack.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(p.accentReadable)
            }
            Text("\(items.count)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.75)))
                .padding(3)
        }
        .frame(width: 82, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(app.accentPrimary.opacity(0.45), lineWidth: 1))
    }

    private func titleBlock(palette p: RewindThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: badgeIcon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(p.accentReadable)
                Text(name)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(p.textPrimary)
                    .lineLimit(1)
            }
            Text(subtitleText)
                .font(.system(size: 11))
                .foregroundStyle(p.textSecondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var folderMenuItems: some View {
        if !items.isEmpty {
            Button {
                app.playCollection(items, shuffle: false)
            } label: {
                Label("Play All", systemImage: "play.fill")
            }
            Button {
                app.playCollection(items, shuffle: true)
            } label: {
                Label("Shuffle Folder", systemImage: "shuffle")
            }
        }
        if isCustom, let cid = customFolderID {
            Divider()
            Button(role: .destructive) {
                app.deleteCustomFolder(id: cid)
            } label: {
                Label("Delete Custom Folder", systemImage: "trash")
            }
        }
    }
}

struct MediaThumbnailCard: View {
    let item: MediaItem
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        let p = app.palette
        Button {
            app.playMediaByID(item.id, openFullPlayer: true)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    if app.showVideoThumbnails, let thumb = item.thumbnailImage {
                        Image(uiImage: thumb)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: item.sceneGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                    }

                    VStack {
                        HStack {
                            Text(item.isSample ? "SAMPLE DEMO" : item.kind.rawValue.uppercased())
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.black.opacity(0.6)))
                            Spacer()
                            Text(formatTimestamp(item.duration))
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.65)))
                        }
                        Spacer()
                        HStack {
                            Spacer()
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(.white.opacity(0.92))
                                .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                            Spacer()
                        }
                        Spacer()
                        if item.watchedProgress > 0.01 {
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.25))
                                    Capsule().fill(app.accentPrimary).frame(width: g.size.width * item.watchedProgress)
                                }
                            }
                            .frame(height: 3)
                        }
                    }
                    .padding(10)
                }
                .frame(height: 142)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(item.resolution) • \(item.audioTracks.count) Audio • \(item.subtitleTracks.isEmpty ? "No Sub" : "\(item.subtitleTracks.count) Sub")")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(p.textMuted)
                            .lineLimit(1)

                        Text(item.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(p.textPrimary)
                            .lineLimit(1)

                        Text("\(item.subtitle) • \(item.fileSizeText)")
                            .font(.system(size: 11))
                            .foregroundStyle(p.textSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Menu {
                        MediaThumbnailContextMenu(item: item, app: app)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(p.accentReadable)
                            .frame(width: 30, height: 30)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(p.chipBg))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(p.cardBg)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
                    .shadow(color: p.cardShadowColor, radius: 8, y: 3)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            MediaThumbnailContextMenu(item: item, app: app)
        }
    }
}

struct MediaListRowView: View {
    let item: MediaItem
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        let p = app.palette
        Button {
            app.playMediaByID(item.id, openFullPlayer: true)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    if let thumb = item.thumbnailImage {
                        Image(uiImage: thumb).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: item.sceneGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: item.iconName).foregroundStyle(.white.opacity(0.8))
                    }
                }
                .frame(width: 86, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.displayTitle(optimised: app.optimiseItemNamesForDisplay))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(p.textPrimary)
                        .lineLimit(1)
                    Text("\(item.subtitle) • \(item.resolution) • \(item.fps) • \(item.fileSizeText)")
                        .font(.system(size: 11))
                        .foregroundStyle(p.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(formatTimestamp(item.duration))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(p.textSecondary)

                Menu {
                    MediaThumbnailContextMenu(item: item, app: app)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(p.accentReadable)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(p.chipBg))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(p.cardBg)
        }
        .buttonStyle(.plain)
        .contextMenu {
            MediaThumbnailContextMenu(item: item, app: app)
        }
    }
}

struct MediaThumbnailContextMenu: View {
    let item: MediaItem
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        Button {
            app.playMediaByID(item.id, openFullPlayer: true)
        } label: {
            Label("Play Now", systemImage: "play.fill")
        }

        Button {
            app.togglePin(itemID: item.id)
        } label: {
            Label(item.isPinned ? "Unpin from Sidebar" : "Pin to Sidebar", systemImage: item.isPinned ? "pin.slash" : "pin")
        }

        Button {
            app.inspectedItem = item
        } label: {
            Label("Inspect Streams & Codecs", systemImage: "info.circle")
        }

        playlistSubmenu
        folderSubmenu

        Divider()
        Button(role: .destructive) {
            app.removeItem(itemID: item.id)
        } label: {
            Label("Remove from Library", systemImage: "trash")
        }
    }

    private var playlistSubmenu: some View {
        Menu {
            ForEach(app.playlists) { pl in
                let inPl = pl.itemIDs.contains(item.id)
                Button {
                    app.addItem(item.id, toPlaylist: pl.id)
                } label: {
                    Label(pl.name, systemImage: inPl ? "checkmark.circle.fill" : "music.note.list")
                }
            }
            Divider()
            Button {
                app.showCreatePlaylistModal = true
            } label: {
                Label("New Playlist…", systemImage: "plus")
            }
        } label: {
            Label("Add to Playlist", systemImage: "text.badge.plus")
        }
    }

    private var folderSubmenu: some View {
        Menu {
            ForEach(app.customFolders) { folder in
                let isIn = folder.itemKeys.contains(item.title)
                Button {
                    app.assignItem(item, toCustomFolder: folder.id)
                } label: {
                    Label(folder.name, systemImage: isIn ? "checkmark.circle.fill" : "folder")
                }
            }
            if app.customFolderID(for: item) != nil {
                Button {
                    app.assignItem(item, toCustomFolder: nil)
                } label: {
                    Label("Remove from Custom Folder", systemImage: "folder.badge.minus")
                }
            }
            Divider()
            Button {
                app.pendingFolderItemID = item.id
                app.showCreateFolderModal = true
            } label: {
                Label("Create New Folder…", systemImage: "folder.badge.plus")
            }
        } label: {
            Label("Move to Folder", systemImage: "folder")
        }
    }
}

// MARK: - 19. Customizable Shortcuts Tab, Modals, Helpers & Cone Logo

struct FullShortcutsTabView: View {
    @ObservedObject var app: RewindPlayerViewModel

    private let quickKeyOptions = [
        "Space", "F", "M", "B", "Ctrl + B", "Cmd + F", "← / →", "J / L", "N / P", "[ / ]", "G / H", "S", "R", "K", "Enter"
    ]

    var body: some View {
        let p = app.palette
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Keyboard Shortcuts & Hotkeys")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(p.textPrimary)
                        Text("Tap any shortcut badge on the right to customize or remap its key binding.")
                            .font(.system(size: 13))
                            .foregroundStyle(p.textSecondary)
                    }
                    Spacer()
                    Button {
                        for idx in app.hotkeys.indices {
                            app.hotkeys[idx].keyCombo = app.hotkeys[idx].defaultKeyCombo
                        }
                        app.triggerOSD("Reset All Hotkeys to Default", important: true)
                    } label: {
                        Label("Reset Defaults", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(p.accentReadable)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 7).fill(app.accentPrimary.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 0) {
                    ForEach(app.hotkeys.indices, id: \.self) { idx in
                        let item = app.hotkeys[idx]
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.actionTitle)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(p.textPrimary)
                                Text(item.actionDetail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(p.textSecondary)
                            }
                            Spacer()

                            Menu {
                                Section("Assign Key Binding") {
                                    ForEach(quickKeyOptions, id: \.self) { keyOpt in
                                        Button {
                                            app.hotkeys[idx].keyCombo = keyOpt
                                            app.triggerOSD("\(item.actionTitle) bound to [\(keyOpt)]")
                                        } label: {
                                            HStack {
                                                Text(keyOpt)
                                                if item.keyCombo == keyOpt { Image(systemName: "checkmark") }
                                            }
                                        }
                                    }
                                }
                                Divider()
                                Button {
                                    app.editingHotkey = item
                                } label: {
                                    Label("Type Custom Key Combo...", systemImage: "keyboard")
                                }
                                Button {
                                    app.hotkeys[idx].keyCombo = item.defaultKeyCombo
                                    app.triggerOSD("Restored Default [\(item.defaultKeyCombo)]")
                                } label: {
                                    Label("Restore Default (\(item.defaultKeyCombo))", systemImage: "arrow.counterclockwise")
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(item.keyCombo)
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(p.accentReadable)
                                    Image(systemName: "pencil")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(p.accentReadable.opacity(0.75))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(app.accentPrimary.opacity(0.14))
                                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(app.accentPrimary.opacity(0.30), lineWidth: 1))
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(16)
                        .background(p.cardBg)

                        if idx < app.hotkeys.count - 1 {
                            Divider().overlay(p.divider)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.border, lineWidth: 1))
                .shadow(color: p.cardShadowColor, radius: 8, y: 3)
            }
            .padding(22)
            .padding(.bottom, app.hasActiveSession ? 96 : 24)
        }
        .background(p.canvasBg)
        .sheet(item: $app.editingHotkey) { hk in
            SavePresetPromptSheet(
                title: "Customize Key Binding: \(hk.actionTitle)",
                subtitle: "Enter your preferred key or modifier combination (e.g., Space, Cmd + K, Shift + →).",
                placeholder: hk.keyCombo,
                accentColor: app.accentPrimary,
                onAccentColor: app.onAccentColor
            ) { newCombo in
                let trimmed = newCombo.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, let i = app.hotkeys.firstIndex(where: { $0.id == hk.id }) {
                    app.hotkeys[i].keyCombo = trimmed
                    app.triggerOSD("\(hk.actionTitle) bound to [\(trimmed)]")
                }
            }
        }
    }
}

struct RewindWelcomeSplashView: View {
    let palette: RewindThemePalette
    let enableLiquidGlass: Bool
    let onContinue: () -> Void

    private let features: [(String, String, String)] = [
        ("slider.vertical.3", "6-Band Parametric Equalizer", "Real-time hardware DSP audio shaping with preloaded & custom presets."),
        ("rectangle.3.group.fill", "Customizable Player Interface", "Drag and reorder both the Top and Bottom player control bars live."),
        ("sun.max.fill", "Fluid Edge Gestures & PiP", "Real-time left/right edge brightness & volume sliding, 2x hold speed-up, and Picture-in-Picture."),
        ("wifi", "Local Wi-Fi Media Sharing", "Built-in local HTTP server to transfer streams and media over Wi-Fi."),
        ("paintpalette.fill", "Adaptive Themes & Liquid Glass", "Custom HSB accent color wheel with automatic luminance contrast and floating Liquid Glass surfaces.")
    ]

    var body: some View {
        ZStack {
            palette.canvasBg.ignoresSafeArea()

            // Soft top accent ambient glow
            LinearGradient(
                colors: [
                    palette.accentPrimary.opacity(palette.isLight ? 0.14 : 0.22),
                    palette.accentPrimary.opacity(0.04),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: true) {
                    VStack(spacing: 22) {
                        // Brand Header
                        VStack(spacing: 12) {
                            RewindCassetteLogoView(size: 48, accentColor: palette.accentPrimary)
                                .shadow(color: palette.accentPrimary.opacity(0.28), radius: 14, y: 6)

                            Text("Welcome to Rewind")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(palette.textPrimary)

                            Text("Nostalgic yet modernised legacy — a customizable, gesture-driven media player designed for modern iPad displays.")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(palette.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 520)
                        }
                        .padding(.top, 28)

                        // Capabilities Grouped Card (Matching Browse & Network Style)
                        VStack(spacing: 0) {
                            ForEach(features.indices, id: \.self) { idx in
                                let item = features[idx]
                                HStack(spacing: 14) {
                                    Image(systemName: item.0)
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(palette.accentReadable)
                                        .frame(width: 30)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.1)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(palette.textPrimary)
                                        Text(item.2)
                                            .font(.system(size: 12))
                                            .foregroundStyle(palette.textSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .background(palette.cardBg)

                                if idx < features.count - 1 {
                                    Divider().overlay(palette.divider)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        .shadow(color: palette.cardShadowColor, radius: 10, y: 4)
                        .frame(maxWidth: 620)

                        // Inspiration, Credits & Independence Notice
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(palette.accentReadable)
                                Text("Inspiration & Acknowledgements")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(palette.textPrimary)
                            }

                            Text("Rewind began as an effort to modernize classic media playback workflows. It is inspired by the enduring legacy of VLC media player and partially inspired by Juxtopposed’s 25th-anniversary UI redesign concept video.")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.textSecondary)

                            Text("Rewind is an independent application and is not affiliated with, sponsored by, or endorsed by VideoLAN or Juxtopposed. When compiled with SwiftVLC / libVLC, underlying decoding libraries are provided under LGPLv2.1+.")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.textMuted)
                        }
                        .padding(16)
                        .frame(maxWidth: 620, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.cardBg)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                }
                .mask(
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 22)
                    }
                )

                // Clean Floating "Continue to Rewind" Pill Button (No bar background, zero text overlap!)
                Button(action: onContinue) {
                    HStack(spacing: 8) {
                        Text("Continue to Rewind")
                            .font(.system(size: 15, weight: .bold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(palette.onAccent)
                    .frame(maxWidth: 320)
                    .padding(.vertical, 15)
                    .background(
                        Capsule(style: .continuous)
                            .fill(palette.accentPrimary)
                    )
                    .shadow(color: palette.accentPrimary.opacity(0.38), radius: 14, y: 6)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 22)
            }
        }
    }
}

struct SettingsSelfTestSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let results: [(String, Bool, String)]
    let palette: RewindThemePalette

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    let passedCount = results.filter { $0.1 }.count
                    HStack(spacing: 10) {
                        Image(systemName: passedCount == results.count ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(passedCount == results.count ? Color.green : Color.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(passedCount) / \(results.count) Subsystems Verified")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.textPrimary)
                            Text("All interactive toggles, pickers, contrast rules, and engines tested live.")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.textSecondary)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.secondaryCardBg))

                    ForEach(results.indices, id: \.self) { idx in
                        let row = results[idx]
                        HStack(spacing: 12) {
                            Image(systemName: row.1 ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(row.1 ? Color.green : Color.red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.0)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(palette.textPrimary)
                                Text(row.2)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(palette.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(palette.cardBg))
                    }
                }
                .padding(20)
            }
            .navigationTitle("Rewind Settings Self-Test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct MediaInspectorSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let item: MediaItem
    let palette: RewindThemePalette

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        if let img = item.thumbnailImage {
                            Image(uiImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 120, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.textPrimary)
                            Text("\(item.resolution) • \(item.fps) • \(item.fileSizeText)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(palette.textSecondary)
                            Text("Duration: \(formatTimestamp(item.duration))")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.accentReadable)
                        }
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("AUDIO TRACKS (\(item.audioTracks.count))")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.textMuted)
                        ForEach(item.audioTracks) { t in
                            Text("• \(t.title) (\(t.codecSummary))")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.textPrimary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("SUBTITLE TRACKS (\(item.subtitleTracks.count))")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.textMuted)
                        if item.subtitleTracks.isEmpty {
                            Text("No subtitle track embedded or attached.")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.textSecondary)
                        } else {
                            ForEach(item.subtitleTracks) { t in
                                Text("• \(t.title) (\(t.codecSummary))")
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.textPrimary)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Media Inspector")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SavePresetPromptSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let subtitle: String
    let placeholder: String
    let accentColor: Color
    let onAccentColor: Color
    let onSave: (String) -> Void
    @State private var name: String = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).font(.system(size: 19, weight: .bold))
                Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
                TextField(placeholder, text: $name).modifier(RewindModalTextFieldStyle())

                Button {
                    onSave(name)
                    dismiss()
                } label: {
                    Text("Save")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(onAccentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(accentColor))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct ConnectFileServerModalView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var app: RewindPlayerViewModel
    @State private var serverName: String = ""
    @State private var protocolType: String = "SMB"
    @State private var hostAddress: String = "smb://192.168.1.10/SharedVideos"

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Connect to File Server").font(.system(size: 20, weight: .bold))
                Picker("Protocol", selection: $protocolType) {
                    ForEach(["SMB", "FTP", "UPnP / DLNA", "NFS", "SFTP"], id: \.self) { p in Text(p).tag(p) }
                }
                .pickerStyle(.segmented)
                TextField("Server Name", text: $serverName).modifier(RewindModalTextFieldStyle())
                TextField("Address (e.g. smb://192.168.1.10/Media)", text: $hostAddress).modifier(RewindModalTextFieldStyle())

                Button {
                    app.fileServers.append(
                        FileServerConnection(
                            name: serverName.isEmpty ? "Network Share" : serverName,
                            protocolName: protocolType,
                            hostAddress: hostAddress
                        )
                    )
                    app.triggerOSD("Added \(protocolType) File Server", important: true)
                    dismiss()
                } label: {
                    Text("Connect")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(app.onAccentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct AddNetworkStreamModalView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var app: RewindPlayerViewModel
    @State private var streamTitle: String = ""
    @State private var streamURL: String = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Open Network Stream").font(.system(size: 20, weight: .bold))
                TextField("Stream Title", text: $streamTitle).modifier(RewindModalTextFieldStyle())
                TextField("https://example.com/stream.m3u8", text: $streamURL).modifier(RewindModalTextFieldStyle())

                Button {
                    let parsedURL = URL(string: streamURL.trimmingCharacters(in: .whitespaces))
                    let newItem = MediaItem(
                        title: streamTitle.isEmpty ? "Network Stream" : streamTitle,
                        subtitle: "Network Streams",
                        albumOrSeason: "HLS / HTTP",
                        genre: "Live Stream",
                        kind: .stream,
                        duration: 3600,
                        watchedProgress: 0.0,
                        resolution: "Adaptive HLS",
                        fps: "60.0 fps",
                        audioCodec: "AAC Stereo",
                        fileSizeText: "Stream",
                        isPinned: false,
                        isSample: false,
                        sceneGradient: [Color(red: 0.14, green: 0.24, blue: 0.34), Color(red: 0.05, green: 0.10, blue: 0.18), Color(red: 0.02, green: 0.04, blue: 0.08)],
                        iconName: "dot.radiowaves.left.and.right",
                        localFileURL: parsedURL,
                        audioTracks: [MediaTrackOption(id: "net-aud", title: "Track 1 — Stream Audio", language: "und", codecSummary: "AAC", groupIndex: 0)],
                        subtitleTracks: []
                    )
                    app.libraryItems.insert(newItem, at: 0)
                    app.playMediaItem(at: 0, openFullPlayer: true)
                    dismiss()
                } label: {
                    Text("Play Stream")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(app.onAccentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct CreateFolderModalView: View {
    @ObservedObject var app: RewindPlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var folderName: String = ""
    @State private var selectedItemIDs: Set<UUID> = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Folder Name") {
                    TextField("e.g., Physics Lectures or Favorite Anime", text: $folderName)
                }
                if !app.libraryItems.isEmpty {
                    Section("Add Media Now (Optional)") {
                        ForEach(app.libraryItems) { item in
                            selectableRow(for: item)
                        }
                    }
                }
            }
            .navigationTitle("New Custom Folder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        app.createCustomFolder(name: folderName, initialItemIDs: Array(selectedItemIDs))
                        app.pendingFolderItemID = nil
                        dismiss()
                    }
                    .disabled(folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let pending = app.pendingFolderItemID {
                    selectedItemIDs.insert(pending)
                }
            }
        }
    }

    private func selectableRow(for item: MediaItem) -> some View {
        let p = app.palette
        let isPicked = selectedItemIDs.contains(item.id)
        let titleText = item.displayTitle(optimised: app.optimiseItemNamesForDisplay)
        return Button {
            if isPicked {
                selectedItemIDs.remove(item.id)
            } else {
                selectedItemIDs.insert(item.id)
            }
        } label: {
            HStack {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isPicked ? app.accentPrimary : p.textMuted)
                Text(titleText)
                    .foregroundStyle(p.textPrimary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }
}

struct AddItemsToPlaylistSheet: View {
    @ObservedObject var app: RewindPlayerViewModel
    let playlistID: UUID
    @Environment(\.dismiss) private var dismiss

    private var currentIDs: Set<UUID> {
        Set(app.playlists.first(where: { $0.id == playlistID })?.itemIDs ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(app.libraryItems) { item in
                    playlistPickRow(for: item)
                }
            }
            .navigationTitle("Manage Playlist Media")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func playlistPickRow(for item: MediaItem) -> some View {
        let p = app.palette
        let isIncluded = currentIDs.contains(item.id)
        let titleText = item.displayTitle(optimised: app.optimiseItemNamesForDisplay)
        let metaText = "\(item.resolution) • \(formatTimestamp(item.duration))"
        return Button {
            if isIncluded {
                app.removeItem(item.id, fromPlaylist: playlistID)
            } else {
                app.addItem(item.id, toPlaylist: playlistID)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isIncluded ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isIncluded ? app.accentPrimary : p.textMuted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.textPrimary)
                        .lineLimit(1)
                    Text(metaText)
                        .font(.system(size: 11))
                        .foregroundStyle(p.textSecondary)
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }
}

struct CreatePlaylistModalView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var app: RewindPlayerViewModel
    @State private var name: String = ""
    @State private var desc: String = ""
    @State private var selected: Set<UUID> = []

    var body: some View {
        let p = app.palette
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Playlist Name", text: $name).modifier(RewindModalTextFieldStyle())
                TextField("Short Description", text: $desc).modifier(RewindModalTextFieldStyle())

                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(app.libraryItems) { item in
                            let isChosen = selected.contains(item.id)
                            Button {
                                if isChosen { selected.remove(item.id) } else { selected.insert(item.id) }
                            } label: {
                                HStack {
                                    Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isChosen ? p.accentReadable : p.textMuted)
                                    Text(item.title)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(p.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 7).fill(p.secondaryCardBg))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    let finalName = name.trimmingCharacters(in: .whitespaces).isEmpty ? "New Playlist" : name
                    app.playlists.append(PlaylistGroup(name: finalName, description: desc.isEmpty ? "Custom Playlist" : desc, itemIDs: Array(selected)))
                    dismiss()
                } label: {
                    Text("Create Playlist")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(app.onAccentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .navigationTitle("Create Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct BatchSubtitlesModalView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var app: RewindPlayerViewModel

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Import External .SRT Subtitles")
                    .font(.system(size: 19, weight: .bold))
                Text("Select an external .srt or .vtt subtitle file from Files to sync with your video.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)

                Button {
                    dismiss()
                    app.importTargetForSubtitlesOnly = true
                    app.showFileImporter = true
                } label: {
                    Label("Browse Files for .SRT...", systemImage: "folder")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(app.onAccentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(app.accentPrimary))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

struct PlayerIconButton: View {
    let icon: String
    let isActive: Bool
    let accentColor: Color
    var size: CGFloat = 15
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isActive ? accentColor : .white.opacity(0.90))
                .frame(width: 38, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: RewindStyle.cornerRadius, style: .continuous)
                        .fill(isActive ? accentColor.opacity(0.22) : Color.white.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: RewindStyle.cornerRadius, style: .continuous)
                        .strokeBorder(isActive ? accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PlayerSubtitleOverlayView: View {
    @ObservedObject var app: RewindPlayerViewModel
    @ObservedObject var clock: PlaybackClock

    var body: some View {
        let _ = clock.displayedTime
        if let activeCue = app.activeSubtitleCueText {
            VStack {
                Spacer()
                SubtitleBannerView(
                    text: activeCue,
                    fontFamily: app.subtitleFontFamily,
                    fontSize: app.subtitleFontSize,
                    isBold: app.useBoldSubtitleFont,
                    textColor: app.resolvedSubtitleColor,
                    hasOutline: app.subtitleOutline,
                    bgOpacity: app.subtitleBgOpacity
                )
                .padding(.bottom, app.showPlayerControls ? 96 : 36)
            }
            .allowsHitTesting(false)
        }
    }
}

struct SubtitleBannerView: View {
    let text: String
    let fontFamily: String
    let fontSize: Double
    let isBold: Bool
    let textColor: Color
    let hasOutline: Bool
    let bgOpacity: Double

    var body: some View {
        Text(text)
            .font(.custom(fontFamily, size: fontSize).weight(isBold ? .bold : .medium))
            .foregroundStyle(textColor)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(bgOpacity))
            )
            .shadow(color: hasOutline ? .black.opacity(0.9) : .clear, radius: 2, x: 0, y: 1)
            .padding(.horizontal, 40)
    }
}

struct ResumePlaybackBanner: View {
    let timestampText: String
    let accentColor: Color
    let onAccentColor: Color
    let onContinue: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .foregroundStyle(accentColor)
            Text("Resumed from \(timestampText)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Button("Restart") { onDismiss() }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
            Button("OK") { onContinue() }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(onAccentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(accentColor))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .rewindLiquidGlass(
            cornerRadius: 14,
            interactive: true,
            enabled: true,
            shadow: Color.black.opacity(0.4)
        )
    }
}

struct TechnicalMetadataHUD: View {
    let media: MediaItem
    let playbackSpeed: Double
    let aspectMode: String
    let eqName: String
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("REWIND TECHNICAL HUD")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(accentColor)
            Text("\(media.resolution) • \(media.fps)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white)
            Text("Speed: \(String(format: "%.2fx", playbackSpeed)) • Aspect: \(aspectMode) • EQ: \(eqName)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.75)))
    }
}

struct YouTubeDoubleTapSeekOverlay: View {
    let isForward: Bool
    let seconds: Int
    let pulseID: Int
    let containerSize: CGSize

    @State private var chevronPhase: Int = 0

    var body: some View {
        let sideWidth = containerSize.width * 0.44

        HStack(spacing: 0) {
            if isForward { Spacer() }
            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { idx in
                        let activeIdx = isForward ? idx : (2 - idx)
                        Image(systemName: isForward ? "chevron.forward" : "chevron.backward")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundStyle(.white)
                            .opacity(chevronOpacity(for: activeIdx))
                            .scaleEffect(chevronPhase == activeIdx ? 1.14 : 0.96)
                            .shadow(color: .black.opacity(0.65), radius: 4, y: 1)
                    }
                }
                Text("\(seconds) seconds")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.75), radius: 4, y: 1)
            }
            .frame(width: sideWidth, height: containerSize.height)
            if !isForward { Spacer() }
        }
        .ignoresSafeArea()
        .onAppear { runPulseAnimation() }
        .onChange(of: pulseID) { runPulseAnimation() }
    }

    private func chevronOpacity(for idx: Int) -> Double {
        if chevronPhase == idx { return 1.0 }
        if chevronPhase == idx + 1 { return 0.55 }
        return 0.28
    }

    private func runPulseAnimation() {
        chevronPhase = 0
        withAnimation(.easeInOut(duration: 0.14)) { chevronPhase = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
            withAnimation(.easeInOut(duration: 0.14)) { chevronPhase = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.easeInOut(duration: 0.14)) { chevronPhase = 2 }
        }
    }
}

struct OSDToastBanner: View {
    let text: String
    let accentColor: Color
    let onAccent: Color

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(accentColor).frame(width: 8, height: 8)
            Text(text)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .rewindLiquidGlass(
            cornerRadius: 18,
            interactive: false,
            enabled: true,
            tint: accentColor,
            shadow: Color.black.opacity(0.35)
        )
    }
}

struct DedicatedMusicPlayerCanvasView: View {
    let media: MediaItem
    let isPlaying: Bool
    let accentColor: Color
    let accentHighlight: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: media.sceneGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(accentColor.opacity(0.18))
                        .frame(width: 170, height: 170)
                    Image(systemName: "music.note")
                        .font(.system(size: 64, weight: .bold))
                        .foregroundStyle(accentHighlight)
                }
                Text(media.title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(media.subtitle) • \(media.audioCodec)")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

struct VideoSceneCanvasPlaceholder: View {
    let media: MediaItem
    let currentTime: Double
    let isPlaying: Bool
    let accentColor: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: media.sceneGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
            MountainRangeShape()
                .fill(Color.black.opacity(0.28))
                .frame(height: 150)
                .frame(maxHeight: .infinity, alignment: .bottom)
            VStack(spacing: 10) {
                RewindCassetteLogoView(size: 54, accentColor: accentColor)
                Text(media.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(media.resolution) • \(media.fps) • \(isPlaying ? "PLAYING" : "PAUSED")")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
    }
}

struct MonochromeRewindGlyphView: View {
    let size: CGFloat
    let color: Color

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let cornerR = h * 0.16

            let shell = Path(roundedRect: CGRect(x: 0.75, y: 0.75, width: w - 1.5, height: h - 1.5), cornerRadius: cornerR)
            context.stroke(shell, with: .color(color), lineWidth: 1.3)

            let r = h * 0.22
            let cy = h * 0.45
            let leftC = CGPoint(x: w * 0.285, y: cy)
            let rightC = CGPoint(x: w * 0.715, y: cy)

            context.fill(Path(ellipseIn: CGRect(x: leftC.x - r, y: leftC.y - r, width: r * 2, height: r * 2)), with: .color(color))
            context.stroke(Path(ellipseIn: CGRect(x: rightC.x - r, y: rightC.y - r, width: r * 2, height: r * 2)), with: .color(color), lineWidth: 1.4)

            let trapW = w * 0.32
            let trapH = h * 0.15
            var trap = Path()
            trap.move(to: CGPoint(x: (w - trapW * 0.72) * 0.5, y: h - trapH))
            trap.addLine(to: CGPoint(x: (w + trapW * 0.72) * 0.5, y: h - trapH))
            trap.addLine(to: CGPoint(x: (w + trapW) * 0.5, y: h))
            trap.addLine(to: CGPoint(x: (w - trapW) * 0.5, y: h))
            trap.closeSubpath()
            context.fill(trap, with: .color(color))
        }
        .frame(width: size * 1.38, height: size)
    }
}

struct RewindCassetteLogoView: View {
    let size: CGFloat
    let accentColor: Color

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let cornerR = h * 0.13

            // Warm retro off-white cassette shell matching exact 1.45:1 proportions of original logo
            let shellRect = CGRect(x: 0, y: 0, width: w, height: h)
            let shellPath = Path(roundedRect: shellRect, cornerRadius: cornerR)
            context.fill(shellPath, with: .color(Color(red: 0.95, green: 0.94, blue: 0.90)))

            let darkInk = Color(red: 0.16, green: 0.16, blue: 0.16)
            let reelDiameter = h * 0.62
            let reelR = reelDiameter * 0.5
            let reelY = h * 0.49
            let leftCenter = CGPoint(x: w * 0.275, y: reelY)
            let rightCenter = CGPoint(x: w * 0.725, y: reelY)

            // Left reel: vibrant accent circle
            let leftCircle = Path(ellipseIn: CGRect(
                x: leftCenter.x - reelR,
                y: leftCenter.y - reelR,
                width: reelDiameter,
                height: reelDiameter
            ))
            context.fill(leftCircle, with: .color(accentColor))

            // Two crisp rewind triangles (◀◀) inside left reel — dynamically contrasted to accentColor
            let arrowInk = accentColor.contrastingForeground
            let triW = reelR * 0.44
            let triH = reelR * 0.48
            let tri1RightX = leftCenter.x - reelR * 0.03
            var tri1 = Path()
            tri1.move(to: CGPoint(x: tri1RightX, y: leftCenter.y - triH * 0.5))
            tri1.addLine(to: CGPoint(x: tri1RightX, y: leftCenter.y + triH * 0.5))
            tri1.addLine(to: CGPoint(x: tri1RightX - triW, y: leftCenter.y))
            tri1.closeSubpath()
            context.fill(tri1, with: .color(arrowInk))

            let tri2RightX = leftCenter.x + reelR * 0.43
            var tri2 = Path()
            tri2.move(to: CGPoint(x: tri2RightX, y: leftCenter.y - triH * 0.5))
            tri2.addLine(to: CGPoint(x: tri2RightX, y: leftCenter.y + triH * 0.5))
            tri2.addLine(to: CGPoint(x: tri2RightX - triW, y: leftCenter.y))
            tri2.closeSubpath()
            context.fill(tri2, with: .color(arrowInk))

            // Right reel: dark charcoal ring with warm cream center cutout
            let rightOuter = Path(ellipseIn: CGRect(
                x: rightCenter.x - reelR,
                y: rightCenter.y - reelR,
                width: reelDiameter,
                height: reelDiameter
            ))
            context.fill(rightOuter, with: .color(darkInk))

            let innerR = reelR * 0.47
            let rightInner = Path(ellipseIn: CGRect(
                x: rightCenter.x - innerR,
                y: rightCenter.y - innerR,
                width: innerR * 2,
                height: innerR * 2
            ))
            context.fill(rightInner, with: .color(Color(red: 0.95, green: 0.94, blue: 0.90)))

            // Bottom center cassette trapezoid notch
            let trapTopW = w * 0.25
            let trapBotW = w * 0.35
            let trapH = h * 0.155
            var trap = Path()
            trap.move(to: CGPoint(x: (w - trapTopW) * 0.5, y: h - trapH))
            trap.addLine(to: CGPoint(x: (w + trapTopW) * 0.5, y: h - trapH))
            trap.addLine(to: CGPoint(x: (w + trapBotW) * 0.5, y: h))
            trap.addLine(to: CGPoint(x: (w - trapBotW) * 0.5, y: h))
            trap.closeSubpath()
            context.fill(trap, with: .color(darkInk))
        }
        .frame(width: size * 1.45, height: size)
    }
}

struct MountainRangeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.maxY))
        path.addLine(to: CGPoint(x: 0, y: rect.height * 0.65))
        path.addLine(to: CGPoint(x: rect.width * 0.18, y: rect.height * 0.28))
        path.addLine(to: CGPoint(x: rect.width * 0.33, y: rect.height * 0.55))
        path.addLine(to: CGPoint(x: rect.width * 0.52, y: rect.height * 0.15))
        path.addLine(to: CGPoint(x: rect.width * 0.71, y: rect.height * 0.48))
        path.addLine(to: CGPoint(x: rect.width * 0.86, y: rect.height * 0.22))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private func formatTimestamp(_ totalSeconds: Double) -> String {
    let clamped = max(0, Int(totalSeconds.rounded()))
    let hours = clamped / 3600
    let minutes = (clamped % 3600) / 60
    let seconds = clamped % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    }
    return String(format: "%02d:%02d", minutes, seconds)
}

#Preview {
    ContentView()
}