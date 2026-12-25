import CoreGraphics
import Darwin
import Foundation

/// Main-thread owner of at most one outstanding Quartz cursor hide.
final class CursorVisibility {
    private typealias ConnectionID = Int32
    private typealias MainConnection = @convention(c) () -> ConnectionID
    private typealias SetProperty = @convention(c) (ConnectionID, ConnectionID, CFString, CFBoolean) -> Int32

    // This WindowServer property is optional and private. Restrict both connection
    // arguments to this process. No preference, device or cursor scale is changed.
    private static let functions: (connection: MainConnection, set: SetProperty)? = {
        let symbols = UnsafeMutableRawPointer(bitPattern: -2) // Darwin RTLD_DEFAULT
        guard let get = dlsym(symbols, "CGSMainConnectionID"),
              let set = dlsym(symbols, "CGSSetConnectionProperty") else { return nil }
        return (unsafeBitCast(get, to: MainConnection.self), unsafeBitCast(set, to: SetProperty.self))
    }()

    private static let visibility: (@convention(c) () -> Bool)? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"SLCursorIsVisible") else { return nil }
        return unsafeBitCast(symbol,to:(@convention(c) () -> Bool).self)
    }()
    static var systemVisible: Bool? { visibility?() }
    private var owner: ConnectionID?
    private var nextCheck = 0.0
    private var refreshes = 0

    // An app change or a Dock transition can bring back the arrow. Balance the
    // previous request before replacing it. Never stack hide requests.
    func refresh(at time:Double) {
        guard isHidden, time >= nextCheck else { return }
        nextCheck = time + 0.085
        guard Self.systemVisible == true else { refreshes = 0; return }
        restore()
        if !isHidden {
            refreshes += 1
            _ = hide()
            nextCheck = time + min(2.0,0.14 * Double(refreshes))
        }
    }

    /// Tracks our successful hide request. Other apps can still override the cursor.
    var isHidden: Bool { owner != nil }

    @discardableResult
    func hide() -> Bool {
        precondition(Thread.isMainThread)
        if isHidden { return true }
        guard let functions = Self.functions else { return false }
        let id = functions.connection()
        guard id != 0, functions.set(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
        else { return false }
        guard CGDisplayHideCursor(CGMainDisplayID()) == .success else {
            _ = functions.set(id, id, "SetsCursorInBackground" as CFString, kCFBooleanFalse)
            return false
        }
        owner = id
        return true
    }

    func restore() {
        precondition(Thread.isMainThread)
        guard let id = owner, let functions = Self.functions else { return }
        // Preserve our outstanding hide on failure so the next restore can retry.
        guard CGDisplayShowCursor(CGMainDisplayID()) == .success else { return }
        owner = nil
        if functions.connection() == id {
            _ = functions.set(id, id, "SetsCursorInBackground" as CFString, kCFBooleanFalse)
        }
    }

    deinit { restore() }
}
