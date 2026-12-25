import SwiftUI
import AVFoundation

// Only the large preview needs to react to live cursor state. Publishing each
// step on CatModel would also invalidate the grid, controls and coat picker.
final class LivePreview: ObservableObject {
    @Published private(set) var action: CatAction = .idle

    func show(_ next: CatAction) {
        if next != action { action = next }
    }
}

final class CatModel: ObservableObject {
    @Published private(set) var cats = Coat.all()
    @Published private(set) var selection = ""
    @Published private(set) var paused = false
    @Published private(set) var replace = true
    @Published private(set) var size: Double = 58
    @Published private(set) var sound = true
    @Published private(set) var fallback = false
    let live = LivePreview()
    @Published private(set) var previewVisible = false
    @Published private(set) var demo: CatAction? = nil
    private(set) var demoStarted = 0.0
    @Published var hotkeyWorks = false
    var cat: Coat { cats.first { $0.id == selection } ?? cats[0] }
    private let prefs = UserDefaults.standard
    let overlay = Overlay()
    private let volume = VolumeWatcher()
    private var clip: AVAudioPlayer?
    private var lastMeow = -Double.infinity
    private var clearDemo: DispatchWorkItem?
    var onChange: (() -> Void)?
    private var suspended = false

    init() {
        selection = prefs.string(forKey:"coat") ?? cats[0].id
        if !cats.contains(where:{ $0.id == selection }) { selection = cats[0].id }
        size = max(36,min(96,prefs.object(forKey:"size") as? Double ?? 58))
        sound = prefs.object(forKey:"meow") as? Bool ?? true
        replace = prefs.object(forKey:"replace") as? Bool ?? true
        if let url = Bundle.main.url(forResource:"meow",withExtension:"wav") {
            clip = try? AVAudioPlayer(contentsOf:url)
            clip?.volume = 0.80
        }
        volume.onChange = { [weak self] level, muted in
            guard let self, !self.paused && !self.suspended else { return }
            let quiet = muted || level < 0.001
            self.overlay.volume(muted:quiet)
            if !quiet { self.meow() } else { self.clip?.stop() }
        }
        overlay.onHideFailed = { [weak self] in self?.fallback = true }
        overlay.onAction = { [weak self] next in
            guard let self, self.previewVisible, self.demo == nil else { return }
            self.live.show(next)
        }
    }
    func visibilityChanged(_ visible: Bool) {
        guard visible != previewVisible else { return }
        previewVisible = visible
        if visible { live.show(overlay.active) }
    }
    private func meow() {
        let now = ProcessInfo.processInfo.systemUptime
        guard sound, let clip, !clip.isPlaying, now-lastMeow >= 0.8 else { return }
        clip.currentTime = 0
        if clip.play() { lastMeow = now }
    }
    var hasAudio: Bool { clip != nil }
    func start() {
        guard !paused, !suspended else { return }
        overlay.configure(cat:cat,size:size,replace:replace)
        overlay.start(replace:replace)
        fallback = replace && !overlay.hidden
        volume.start()
        onChange?()
    }
    func stop() {
        overlay.stop()
        volume.stop()
        clip?.stop()
        live.show(.idle)
        fallback = false
        onChange?()
    }
    func suspend(_ value: Bool) {
        suspended = value
        if value { stop() } else { start() }
    }
    func resetScreens() {
        stop()
        start()
    }
    func togglePause() {
        paused.toggle()
        if paused { stop() } else { start() }
    }
    func setSound(_ value: Bool) {
        sound = value
        prefs.set(value,forKey:"meow")
        if !value { clip?.stop() }
        onChange?()
    }
    func setSize(_ value: Double) {
        size = min(96,max(36,value.rounded()))
        prefs.set(size,forKey:"size")
        update()
    }
    func setReplace(_ value: Bool) {
        replace = value
        prefs.set(value,forKey:"replace")
        update()
    }
    func choose(_ id: String) {
        guard cats.contains(where: { $0.id == id }) else { return }
        selection = id
        prefs.set(selection,forKey:"coat")
        update()
    }
    func reload() {
        cats = Coat.all()
        choose(cats.contains(where: { $0.id == selection }) ? selection : cats[0].id)
    }
    func revealCoats() {
        do {
            try FileManager.default.createDirectory(at:Coat.library,withIntermediateDirectories:true)
            let sample = Coat.library.appendingPathComponent("花色示例.json.txt")
            if !FileManager.default.fileExists(atPath:sample.path),
               let url = Bundle.main.url(forResource:"Example",withExtension:"txt") {
                try FileManager.default.copyItem(at:url,to:sample)
            }
            NSWorkspace.shared.open(Coat.library)
        } catch { NSAlert(error:error).runModal() }
    }
    private func update() {
        overlay.configure(cat:cat,size:size,replace:replace)
        fallback = !paused && !suspended && replace && !overlay.hidden
        onChange?()
    }
    func preview(_ a:CatAction) {
        clearDemo?.cancel()
        demoStarted = ProcessInfo.processInfo.systemUptime
        demo = a
        if a == .volume { meow() }
        let reset = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.live.show(self.overlay.active)
            self.demo = nil
        }
        clearDemo = reset
        DispatchQueue.main.asyncAfter(deadline:.now() + (a == .move ? 4.0 : 2.6),execute:reset)
    }
}
