import SwiftUI

private let charcoal = Color(nsColor:NSColor(hex:"24232B"))
private let subtle = Color(nsColor:NSColor(hex:"6C6871"))
private let honey = Color(nsColor:NSColor(hex:"F6BC40"))
private let paper = Color(nsColor:NSColor(hex:"F8F7F3"))

struct CatPicture: View {
    let coat: Coat
    let action: CatAction
    var time: Double = 0.085
    var body: some View {
        Canvas { context, size in
            context.withCGContext { g in
                g.saveGState()
                let s = min(size.width,size.height)/112
                g.translateBy(x:(size.width-s*112)/2,y:(size.height-s*112)/2)
                g.scaleBy(x:s,y:s)
                Kitten(coat).draw(g,action:action,time:time)
                g.restoreGState()
            }
        }.allowsHitTesting(false)
    }
}

private struct PreviewPicture: NSViewRepresentable {
    let cat: Coat
    let action: CatAction
    let source: Overlay
    let demoStart: Double?
    let visible: Bool
    let paused: Bool

    func makeNSView(context: Context) -> PreviewCanvas {
        let view = PreviewCanvas(frame: .zero)
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: PreviewCanvas, context: Context) {
        view.configure(self)
    }

    static func dismantleNSView(_ view: PreviewCanvas, coordinator: ()) {
        view.stop()
    }
}

/// The same rig remains alive across action changes, including the return from
/// a demo. The display link repaints this small layer without redrawing SwiftUI.
private final class PreviewCanvas: NSView {
    private lazy var driver = FrameDriver(view: self) { [weak self] in self?.advance() }
    private var rig = CatRig()
    private var brush = Kitten(.ink)
    private var pose: CatPose?
    private var input: PreviewPicture?
    private var lastTime = 0.0
    private var settleUntil = 0.0
    private var lastWheel = 0.0
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    func configure(_ next: PreviewPicture) {
        if input?.action != next.action || input?.demoStart != next.demoStart {
            settleUntil = ProcessInfo.processInfo.systemUptime + 0.65
        }
        if input == nil || !next.visible { lastWheel = next.source.scrollTravel }
        input = next
        brush = Kitten(next.cat)
        syncClock()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncClock()
    }

    func stop() {
        driver.stop()
        lastTime = 0
    }

    private func syncClock() {
        guard let input, window != nil, input.visible else { stop(); return }
        driver.start()
        advance(force: true)
    }

    private func advance(force: Bool = false) {
        guard let input else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = lastTime == 0 ? 0 : min(0.05, max(0, now - lastTime))
        let settling = now < settleUntil
        let fast = settling || (input.action != .idle && input.action != .sleep)
        // Uncap the actual pointer. The enlarged preview only needs 60 fps.
        if !force, dt < 1.0 / 72 { return }
        driver.setActive(fast, sleeping: !fast)
        lastTime = now
        var action = input.action
        if let start = input.demoStart {
            let elapsed = max(0,now - start)
            switch action {
            case .left, .right, .middle:
                if elapsed.truncatingRemainder(dividingBy: 0.9) >= 0.22 { action = .idle }
            case .volume, .shake, .dizzy, .drag:
                if elapsed.truncatingRemainder(dividingBy: 1.3) >= 0.9 { action = .idle }
            default: break
            }
        }
        var velocity = input.source.latestVelocity
        var wheel = input.source.scrollTravel-lastWheel
        lastWheel = input.source.scrollTravel
        if let start = input.demoStart {
            velocity = .zero
            if action == .move {
                let u = max(0,now-start)
                let yaw = -1.44 + 2.95*smooth(1.50,2.15,u)
                let speed = (215 + 1000*smooth(0.35,0.78,u))*(1-smooth(3.08,3.27,u))
                velocity = CGPoint(x:sin(yaw)*speed,y:cos(yaw)*speed)
                if u >= 3.27 { action = .idle }
            } else if action == .drag {
                let u = max(0,now-start)
                let yaw = -1.4 + 2.8*smooth(0.6,1.24,u)
                let speed = (190 + 650*smooth(0.56,1.41,u))*(1-smooth(1.77,2.22,u))
                velocity = CGPoint(x:sin(yaw)*speed,y:cos(yaw)*speed)
            }
            wheel = action == .scroll ? dt*9 : 0
        }
        pose = rig.sample(action:action,at:now,velocity:velocity,scroll:wheel)
        needsDisplay = true
        if input.paused && input.demoStart == nil && !settling { stop() }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(bounds)
        let s = min(bounds.width, bounds.height) / 112
        c.saveGState()
        c.translateBy(x:(bounds.width-s*112)/2,y:(bounds.height-s*112)/2)
        c.scaleBy(x:s,y:s)
        let current = pose ?? CatPose()
        let air = Stride(current).airborne
        let radius = 44 - 9*air
        c.setFillColor(NSColor(hex:"24232B").withAlphaComponent(0.09-0.04*air).cgColor)
        c.fillEllipse(in:CGRect(x:59-radius,y:89.4,width:radius*2,height:9))
        brush.draw(c,pose:current)
        c.restoreGState()
    }
}

private struct Playground: View {
    @ObservedObject var model: CatModel
    @ObservedObject var live: LivePreview
    var body: some View {
        let a = model.demo ?? live.action
        ZStack {
            RoundedRectangle(cornerRadius:20).fill(Color(nsColor:NSColor(hex:model.cat.background)))
            Canvas { ctx,size in
                for i in 0..<13 {
                    for j in 0..<11 {
                        let rect = CGRect(x:11+18*i,y:12+18*j,width:2,height:2)
                        ctx.fill(Path(ellipseIn:rect),with:.color(.white.opacity(0.39)))
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius:20))
            PreviewPicture(cat:model.cat,action:a,source:model.overlay,
                           demoStart:model.demo == nil ? nil : model.demoStarted,
                           visible:model.previewVisible,paused:model.paused)
                .frame(width:151,height:151).offset(y:-8).allowsHitTesting(false)
                .shadow(color:.black.opacity(0.07),radius:2,y:2)
            VStack {
                Spacer()
                HStack(spacing:7) {
                    Text(model.cat.name).fontWeight(.bold)
                    Circle().fill(charcoal.opacity(0.5)).frame(width:3,height:3)
                    Text(a.label)
                }.font(.system(size:12)).foregroundStyle(charcoal)
                 .padding(.horizontal,12).padding(.vertical,5).background(.white.opacity(0.78),in:Capsule())
            }.padding(.bottom,12)
        }.frame(width:216,height:202)
    }
}

private struct CatButton: View {
    let cat: Coat
    let chosen: Bool
    let select: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action:select) {
            VStack(spacing:0) {
                CatPicture(coat:cat,action:hover ? .right : .idle).frame(width:61,height:60)
                Text(cat.name).font(.system(size:12,weight:.medium)).lineLimit(1)
            }.frame(width:86,height:92)
             .background(chosen ? Color(nsColor:NSColor(hex:cat.background)).opacity(0.32) : .white,
                        in:RoundedRectangle(cornerRadius:14))
             .overlay(RoundedRectangle(cornerRadius:14).stroke(chosen ? charcoal : charcoal.opacity(hover ? 0.32 : 0.07),lineWidth:chosen ? 1.8 : 1))
             .overlay(alignment:.topTrailing) {
                if chosen {
                    Image(systemName:"checkmark.circle.fill").font(.system(size:14)).padding(5)
                }
             }.padding(2).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }.help(cat.breed)
    }
}

private struct ActionButton: View {
    let cat: Coat
    let action: CatAction
    let selected: Bool
    let preview: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action:preview) {
            VStack(spacing:0) {
                CatPicture(coat:cat,action:action).frame(width:51,height:50)
                Text(action.label).font(.system(size:11.5,weight:.medium))
            }
            .frame(maxWidth:.infinity).frame(height:74)
            .background(selected ? honey.opacity(0.45) : (hover ? .white : .clear),
                        in:RoundedRectangle(cornerRadius:12))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}

struct CatSettings: View {
    @ObservedObject var model: CatModel
    @State private var adding = false
    private let grid = Array(repeating:GridItem(.flexible(),spacing:6),count:6)
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:10) {
                Image(systemName:"pawprint.fill").font(.system(size:20))
                    .rotationEffect(.degrees(-15)).frame(width:36,height:36).background(honey,in:Circle())
                Text("喵光标").font(.system(size:23,weight:.bold))
                Spacer()
                if model.hotkeyWorks {
                    Text("⌃ ⌥ M").foregroundColor(subtle).font(.system(size:13,weight:.medium))
                }
                Button(action:model.togglePause) {
                    Label(model.paused ? "启用光标" : "暂停",systemImage:model.paused ? "play.fill" : "pause.fill")
                        .font(.system(size:13,weight:.semibold))
                        .foregroundColor(.white).padding(.horizontal,16).padding(.vertical,9)
                        .background(charcoal,in:Capsule())
                }.buttonStyle(.plain).help("立即在猫咪和原来的系统指针之间切换")
            }
            HStack(alignment:.top,spacing:24) {
                Playground(model:model,live:model.live)
                VStack(alignment:.leading,spacing:9) {
                    HStack {
                        Text("选择猫咪").font(.system(size:14,weight:.semibold))
                        Spacer()
                        Button { adding = true } label: {
                            Label("新猫咪",systemImage:"plus.circle.fill").font(.system(size:12,weight:.medium))
                                .padding(.vertical,3)
                        }.buttonStyle(.plain).help("添加一只新猫咪")
                    }
                    ScrollViewReader { reader in
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack(spacing:10) {
                                ForEach(model.cats) { cat in
                                    CatButton(cat:cat,chosen:cat.id == model.selection) { model.choose(cat.id) }
                                        .id(cat.id)
                                }
                            }
                        }.frame(height:97)
                         .onAppear { reader.scrollTo(model.selection,anchor:.center) }
                         .onChange(of:model.selection) { id in
                             withAnimation { reader.scrollTo(id, anchor:.center) }
                         }
                    }
                    Spacer(minLength:0)
                    HStack {
                        Text("光标大小").font(.system(size:14,weight:.semibold))
                        Spacer()
                        Text("\(Int(model.size)) pt").font(.system(size:12,design:.rounded)).foregroundColor(subtle)
                    }
                    Slider(value:Binding(get:{model.size},set:model.setSize),in:36...96)
                        .tint(charcoal).accessibilityLabel("光标大小")
                }.frame(maxWidth:.infinity).frame(height:202)
            }
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Text("试试动作").font(.system(size:14,weight:.semibold))
                    Spacer()
                    Text(model.fallback ? "系统暂时保留了原箭头" :
                         model.paused ? "已暂停，仍可预览动作" :
                         model.replace ? "用金色尖角对准点击位置" : "保留原箭头，猫咪跟在旁边")
                        .font(.system(size:12)).foregroundColor(subtle)
                }
                LazyVGrid(columns:grid,spacing:5) {
                    ForEach(CatAction.allCases,id:\.rawValue) { a in
                        ActionButton(cat:model.cat,action:a,selected:model.demo == a) {
                            model.preview(a)
                        }
                    }
                }
            }
            Divider()
            HStack(spacing:22) {
                Toggle("隐藏原箭头",isOn:Binding(get:{model.replace},set:model.setReplace))
                Toggle("调音量时喵叫",isOn:Binding(get:{model.sound},set:model.setSound))
                    .disabled(!model.hasAudio)
                Spacer()
                Menu {
                    Button("打开花色文件夹…",action:model.revealCoats)
                    Button("重新读取花色",action:model.reload)
                    Divider()
                    Button("查看作品与音效来源") {
                        if let url = Bundle.main.url(forResource:"Credits",withExtension:"txt") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Divider()
                    Button("退出喵光标") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName:"ellipsis.circle").font(.system(size:18))
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("更多与退出")
            }.font(.system(size:13)).toggleStyle(.switch).controlSize(.small).tint(charcoal)
        }
        .frame(width:536)
        .padding(.horizontal,26).padding(.top,8).padding(.bottom,22)
        .foregroundColor(charcoal).background(paper)
        .sheet(isPresented:$adding) {
            NewKitten(model:model,base:model.cat)
        }
        .environment(\.colorScheme,.light)
    }
}
