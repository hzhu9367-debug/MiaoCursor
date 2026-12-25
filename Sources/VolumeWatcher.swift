import Foundation
import CoreAudio
import AudioToolbox

/// Main-thread only. Watches output controls without recording or changing audio.
final class VolumeWatcher {
    var onChange: ((Double, Bool) -> Void)?

    private let system = AudioObjectID(kAudioObjectSystemObject)
    private let output = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private var systemListener: Listener?
    private var restartListener: Listener?
    private var deviceListeners: [Listener] = []
    private var device = AudioDeviceID(kAudioObjectUnknown)
    private var volumes: [AudioObjectPropertyAddress] = []
    private var mutes: [AudioObjectPropertyAddress] = []
    private var last: (volume: Double, muted: Bool)?
    private var pending: DispatchWorkItem?

    func start() {
        stop()
        systemListener = Listener(system, output) { [weak self] in
            self?.scheduleRebind()
        }
        var restart = output
        restart.mSelector = kAudioHardwarePropertyServiceRestarted
        restartListener = Listener(system, restart) { [weak self] in self?.start() }
        bindDevice()
    }

    func stop() {
        systemListener = nil
        restartListener = nil
        unbindDevice()
    }

    private func unbindDevice() {
        pending?.cancel()
        pending = nil
        deviceListeners.removeAll()
        volumes.removeAll()
        mutes.removeAll()
        device = AudioDeviceID(kAudioObjectUnknown)
        last = nil
    }

    private func scheduleRebind() {
        // Let macOS restore the new route's saved volume before taking its
        // baseline. Volume events from the old route must be discarded.
        unbindDevice()
        let job = DispatchWorkItem { [weak self] in
            self?.pending = nil
            self?.bindDevice()
        }
        pending = job
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(180), execute: job)
    }

    private func bindDevice() {
        guard let id: AudioDeviceID = read(system, output), id != kAudioObjectUnknown else { return }
        device = id

        // Hardware varies: a virtual main control, a physical main control,
        // or separate controls for the left and right channels.
        func controls(_ selector: AudioObjectPropertySelector) -> [AudioObjectPropertyAddress] {
            [kAudioObjectPropertyElementMain, 1, 2].compactMap { channel in
                var address = AudioObjectPropertyAddress(mSelector: selector,
                    mScope: kAudioDevicePropertyScopeOutput, mElement: channel)
                return AudioObjectHasProperty(id, &address) ? address : nil
            }
        }
        var main = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        if AudioObjectHasProperty(id, &main) { volumes.append(main) }
        volumes += controls(kAudioDevicePropertyVolumeScalar)
        mutes = controls(kAudioDevicePropertyMute)
        deviceListeners = (volumes + mutes).compactMap { address in
            Listener(id, address) { [weak self] in self?.scheduleUpdate() }
        }
        sample()
    }

    private func scheduleUpdate() {
        // One adjustment may change both channels, virtual volume and mute.
        // Merge notifications, but keep tracking a continuously dragged slider.
        guard pending == nil else { return }
        let job = DispatchWorkItem { [weak self] in
            self?.pending = nil
            self?.sample()
        }
        pending = job
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(65), execute: job)
    }

    private func sample() {
        guard let active: AudioDeviceID = read(system, output), active == device else { return }
        var levels: [Float32] = []
        for address in volumes {
            guard let level: Float32 = read(device, address), level.isFinite else { continue }
            levels.append(level)
            if address.mElement == kAudioObjectPropertyElementMain { break }
        }
        guard let level = levels.max() else { return }
        var flags: [UInt32] = []
        for address in mutes {
            guard let flag: UInt32 = read(device, address) else { continue }
            flags.append(flag)
            if address.mElement == kAudioObjectPropertyElementMain { break }
        }
        guard mutes.isEmpty || !flags.isEmpty else { return }
        let volume = min(1, max(0, Double(level)))
        let muted = !flags.isEmpty && flags.allSatisfy { $0 != 0 }
        let prior = last
        last = (volume, muted)
        guard let prior, prior.muted != muted || abs(prior.volume - volume) > 0.0001 else { return }
        onChange?(volume, muted)
    }

    private func read<T: Numeric>(_ id: AudioObjectID, _ key: AudioObjectPropertyAddress) -> T? {
        var address = key
        var value: T = 0
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutableBytes(of: &value) { bytes in
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, bytes.baseAddress!)
        }
        return status == noErr && size == MemoryLayout<T>.size ? value : nil
    }

    /// Retain the exact same block for removal. Ignore already queued callbacks
    /// as soon as this listener is detached, including during a device switch.
    private final class Listener {
        private let id: AudioObjectID
        private var address: AudioObjectPropertyAddress
        private var block: AudioObjectPropertyListenerBlock?

        init?(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress,
              action: @escaping () -> Void) {
            self.id = id
            self.address = address
            let callback: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                if self != nil { action() }
            }
            guard AudioObjectAddPropertyListenerBlock(id, &self.address, .main, callback) == noErr
            else { return nil }
            block = callback
        }

        deinit {
            if let block { AudioObjectRemovePropertyListenerBlock(id, &address, .main, block) }
        }
    }
}
