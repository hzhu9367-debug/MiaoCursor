import AppKit
import SwiftUI
import Carbon.HIToolbox

private let toggleNote = Notification.Name("local.miaocursor.toggle")
private final class HotKey {
    private var handle: EventHotKeyRef?
    private var listener: EventHandlerRef?
    func register() -> Bool {
        let target = GetApplicationEventTarget()
        var event = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(target,{ _,event,_ in
            var value = EventHotKeyID()
            guard let event, GetEventParameter(event,EventParamName(kEventParamDirectObject),
                      EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&value) == noErr,
                  value.signature == 0x4D49414F && value.id == 1 else { return OSStatus(eventNotHandledErr) }
            NotificationCenter.default.post(name:toggleNote,object:nil)
            return noErr
        },1,&event,nil,&listener)
        guard installed == noErr else { return false }
        let ident = EventHotKeyID(signature:0x4D49414F,id:1)
        return RegisterEventHotKey(UInt32(kVK_ANSI_M),UInt32(controlKey | optionKey),ident,target,0,&handle) == noErr
    }
    deinit {
        if let handle { UnregisterEventHotKey(handle) }
        if let listener { RemoveEventHandler(listener) }
    }
}

private func menuCat() -> NSImage {
    let image = NSImage(size:NSSize(width:21,height:18),flipped:true) { _ in
        guard let c = NSGraphicsContext.current?.cgContext else { return false }
        c.setFillColor(NSColor.black.cgColor)
        c.setLineJoin(.round)
        c.move(to:CGPoint(x:2,y:9))
        c.addQuadCurve(to:CGPoint(x:2.2,y:1),control:CGPoint(x:1,y:6))
        c.addQuadCurve(to:CGPoint(x:7.5,y:5),control:CGPoint(x:4,y:1))
        c.addLine(to:CGPoint(x:13,y:5))
        c.addQuadCurve(to:CGPoint(x:18.5,y:1),control:CGPoint(x:16,y:1.5))
        c.addQuadCurve(to:CGPoint(x:19,y:9),control:CGPoint(x:19.8,y:6))
        c.addCurve(to:CGPoint(x:2,y:9),control1:CGPoint(x:22,y:19),control2:CGPoint(x:-1,y:19))
        c.fillPath()
        c.setBlendMode(.clear)
        for x in [5,13] { c.fillEllipse(in:CGRect(x:x,y:8,width:3,height:4)) }
        return true
    }
    image.isTemplate = true
    return image
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let smoke = CommandLine.arguments.contains("--smoke-test")
    private let hotkey = HotKey()
    private var status: NSStatusItem?
    private var window: NSWindow?
    private var state: CatModel!
    private var shutdown: DispatchSourceSignal?
    private var testOK = false
    func applicationDidFinishLaunching(_ notification:Notification) {
        installMenus()
        state = CatModel()
        state.hotkeyWorks = hotkey.register()
        let nc = NotificationCenter.default
        nc.addObserver(self,selector:#selector(pause),name:toggleNote,object:nil)
        nc.addObserver(self,selector:#selector(updateScreens),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        let ws = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.willSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(self,selector:#selector(suspend),name:n,object:nil)
        }
        for n in [NSWorkspace.didWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(self,selector:#selector(resume),name:n,object:nil)
        }
        signal(SIGTERM,SIG_IGN)
        shutdown = DispatchSource.makeSignalSource(signal:SIGTERM,queue:.main)
        shutdown?.setEventHandler { NSApp.terminate(nil) }
        shutdown?.resume()
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status = item
        if let button = item.button {
            button.image = menuCat()
            button.setAccessibilityLabel("喵光标")
            button.target = self
            button.action = #selector(statusClick)
            button.sendAction(on:[.leftMouseUp,.rightMouseUp])
        }
        state.onChange = { [weak self] in self?.syncIcon() }
        makeWindow()
        if smoke { print("system cursor before start",cursorVisible()) }
        if !smoke && CommandLine.arguments.contains("--paused") { state.togglePause() }
        else { state.start() }
        if smoke {
            for i in 1...8 {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.1*Double(i)) { [weak self] in
                    guard let self else { return }
                    print("sample",i,self.cursorVisible(),self.state.overlay.active.rawValue)
                }
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.85) { [weak self] in self?.verify() }
        } else {
            show()
        }
    }
    private func installMenus() {
        let main = NSMenu()
        func menu(_ title:String) -> NSMenu {
            let item = NSMenuItem()
            main.addItem(item)
            let menu = NSMenu(title:title)
            item.submenu = menu
            return menu
        }
        menu("喵光标").addItem(withTitle:"退出喵光标",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        menu("窗口").addItem(withTitle:"关闭设置",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let edit = menu("编辑")
        edit.addItem(withTitle:"剪切",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"复制",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"粘贴",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"全选",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        NSApp.mainMenu = main
    }
    @objc private func visibilityDidChange(_ note:Notification) {
        state.visibilityChanged(window?.occlusionState.contains(.visible) == true)
    }
    private func makeWindow() {
        let host = NSHostingView(rootView: CatSettings(model:state))
        let panel = NSWindow(contentRect:NSRect(origin:.zero,size:host.fittingSize),
                             styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],
                             backing:.buffered,defer:false)
        panel.title = "喵光标"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.appearance = NSAppearance(named:.aqua)
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = NSColor(hex:"F8F7F3")
        panel.contentView = host
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.center()
        window = panel
        NotificationCenter.default.addObserver(self,selector:#selector(visibilityDidChange(_:)),
            name:NSWindow.didChangeOcclusionStateNotification,object:panel)
    }
    private func syncIcon() {
        status?.button?.alphaValue = state.paused ? 0.48 : 1
        status?.button?.toolTip = "喵光标 · " + (state.paused ? "暂停中" : state.cat.name) + "　右键打开快捷菜单"
    }
    @objc private func statusClick() {
        guard let button = status?.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            func entry(_ label: String, _ action: Selector, _ checked: Bool = false) -> NSMenuItem {
                let item = NSMenuItem(title:label,action:action,keyEquivalent:"")
                item.target = self; item.state = checked ? .on : .off
                menu.addItem(item)
                return item
            }
            _ = entry("打开喵光标",#selector(show))
            _ = entry(state.paused ? "继续使用猫咪" : "暂停并恢复原箭头",#selector(pause))
            menu.addItem(.separator())
            for cat in state.cats {
                entry(cat.name,#selector(switchCoat(_:)),cat.id == state.selection).representedObject = cat.id
            }
            menu.addItem(.separator())
            _ = entry("调音量时喵叫",#selector(sound),state.sound)
            _ = entry("退出喵光标",#selector(quit))
            menu.popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.maxY+4),in:button)
        } else { show() }
    }
    @objc private func show() {
        guard let window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
    @objc private func switchCoat(_ sender:NSMenuItem) {
        if let id = sender.representedObject as? String { state.choose(id) }
    }
    @objc private func pause() { state.togglePause() }
    @objc private func sound() { state.setSound(!state.sound) }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func updateScreens() { state.resetScreens() }
    @objc private func suspend() { state.suspend(true) }
    @objc private func resume() { state.suspend(false) }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        show()
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) {
        state?.stop()
        if let status { NSStatusBar.system.removeStatusItem(status) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }
    private func cursorVisible() -> String {
        CursorVisibility.systemVisible.map { $0 ? "visible" : "hidden" } ?? "unknown"
    }
    private func verify() {
        print("cadence",state.overlay.timingReport)
        print("live",state.overlay.health,"reportedVisible",cursorVisible(),"cats",state.cats.count,"audio",state.hasAudio,"hotkey",state.hotkeyWorks)
        let receivedFrames = state.overlay.frames >= 10
        state.overlay.volume(muted:true)
        let responded = state.overlay.active == .volume || NSEvent.pressedMouseButtons != 0
        state.togglePause()
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.12))
        print("paused",state.overlay.health,"reportedVisible",cursorVisible())
        testOK = receivedFrames && state.paused && !state.overlay.hidden && responded && state.hasAudio && state.cats.count >= 3
            && CursorVisibility.systemVisible != false
        state.togglePause()
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.12))
        print("resumed",state.overlay.health,"reportedVisible",cursorVisible())
        if state.replace { testOK = testOK && state.overlay.hidden && CursorVisibility.systemVisible != true }
        state.stop()
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.12))
        print("stopped",state.overlay.health,"reportedVisible",cursorVisible(),"smokePassed",testOK && !state.overlay.hidden)
        if let window, let view = window.contentView {
            view.layoutSubtreeIfNeeded()
            print("settings size",view.frame.size)
            if let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                view.cacheDisplay(in:view.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:".build/Window.png"))
            }
        }
        NSApp.terminate(nil)
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
private let delegate = AppDelegate()
app.delegate = delegate
app.run()
