import Foundation
import CoreAudio
import AudioToolbox
let defaultID = AudioObjectID(kAudioObjectSystemObject)
let hardware: UInt32 = 200
let stereo: UInt32 = 201
struct Key: Hashable {
    let id, selector, element: UInt32
    init(_ id: UInt32, _ selector: UInt32, _ element: UInt32 = 0) { self.id=id; self.selector=selector; self.element=element }
    init(_ id: UInt32, _ key: AudioObjectPropertyAddress) {self.init(id,key.mSelector,key.mElement)}
}
let outputKey = Key(defaultID, kAudioHardwarePropertyDefaultOutputDevice)
let restartKey = Key(defaultID, kAudioHardwarePropertyServiceRestarted)
let v = Key(hardware, kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
let mute = Key(hardware, kAudioDevicePropertyMute)
let left = Key(stereo, kAudioDevicePropertyVolumeScalar, 1)
let right = Key(stereo, kAudioDevicePropertyVolumeScalar, 2)
let muteL = Key(stereo, kAudioDevicePropertyMute, 1)
let muteR = Key(stereo, kAudioDevicePropertyMute, 2)
var data: [Key:UInt32] = [outputKey:hardware, v: Float(0.2).bitPattern, mute:0, left:Float(0.4).bitPattern, right:Float(0.5).bitPattern, muteL:0, muteR:0]
var listeners: [Key:AudioObjectPropertyListenerBlock] = [:]
func mockHasProperty(_ id: UInt32, _ address: inout AudioObjectPropertyAddress) -> Bool {
    data[Key(id,address)] != nil
}
func mockGetPropertyData(_ id: UInt32, _ address: inout AudioObjectPropertyAddress, _ n: UInt32, _ oldData: UnsafeRawPointer?, _ size: inout UInt32, _ destination: UnsafeMutableRawPointer) -> OSStatus {
    guard size == 4, let value = data[Key(id,address)] else { return -1 }
    destination.storeBytes(of:value, as: UInt32.self)
    return noErr
}
func mockAddPropertyListenerBlock(_ id: UInt32, _ address: inout AudioObjectPropertyAddress, _ queue: DispatchQueue, _ block: @escaping AudioObjectPropertyListenerBlock) -> OSStatus {
    let key = Key(id,address)
    listeners[key] = block
    return noErr
}
@discardableResult func mockRemovePropertyListenerBlock(_ id: UInt32, _ address: inout AudioObjectPropertyAddress, _ queue: DispatchQueue, _ block: @escaping AudioObjectPropertyListenerBlock) -> OSStatus {
    listeners.removeValue(forKey: Key(id,address))
    return noErr
}
func notify(_ key: Key,_ value: UInt32) {
    var address = AudioObjectPropertyAddress(mSelector:key.selector, mScope:kAudioDevicePropertyScopeOutput, mElement:key.element)
    data[key] = value
    listeners[key]?(1,&address)
}
func wait(_ interval: TimeInterval = 0.12) { RunLoop.main.run(until:Date(timeIntervalSinceNow:interval)) }
let watcher = VolumeWatcher()
var events: [(Double, Bool)] = []
watcher.onChange = { value, isMuted in
    precondition(Thread.isMainThread)
    events.append((value, isMuted))
}
watcher.start()
wait()
precondition(events.isEmpty && listeners.count == 4)
notify(v, Float(0.2).bitPattern)
wait()
precondition(events.isEmpty)
notify(v, Float(0.25).bitPattern)
notify(v, Float(0.50).bitPattern)
notify(v, Float(0.75).bitPattern)
wait()
precondition(events.count == 1 && events[0] == (0.75,false))
notify(mute, 1)
wait()
precondition(events.count == 2 && events[1] == (0.75,true))
notify(v, Float(0.8).bitPattern)
notify(outputKey, stereo)
notify(left, Float(0.5).bitPattern)
wait(0.25)
precondition(events.count == 2 && listeners.count == 6)
notify(left, Float(0.75).bitPattern)
notify(right, Float(0.8).bitPattern)
notify(right, Float(0.875).bitPattern)
wait()
precondition(events.count == 3 && events[2] == (0.875,false))
notify(muteL,1)
wait()
precondition(events.count == 3)
notify(muteR,1)
wait()
precondition(events.count == 4 && events[3] == (0.875,true))
notify(restartKey,0)
wait(0.3)
precondition(events.count == 4 && listeners.count == 6)
notify(muteR,0)
watcher.stop()
wait()
precondition(events.count == 4 && listeners.count == 0)
print("OK: baseline, duplicate suppression, coalescing, mute, device switch, channel fallback, restart, pending cancellation.")
