import AppKit

// Both sides consume identical paths and actions. Time is compressed only
// during the idle wait before sleep. No screen capture or mouse input.
private struct Gesture {
    let action: CatAction
    let position: CGPoint

    init(at t: Double) {
        switch t {
        case 0.34..<2.62: action = .move
        case 3.04..<3.26, 4.20..<4.30: action = .left
        case 3.62..<3.84: action = .right
        case 4.30..<5.60: action = .drag
        case 5.98..<6.74: action = .scroll
        case 7.62...: action = .sleep
        default: action = .idle
        }
        let walk = smooth(0.34,1.18,t)
        let run = smooth(1.18,1.84,t)
        let stop = smooth(1.84,2.54,t)
        let out = smooth(4.30,4.86,t)
        let back = smooth(4.86,5.6,t)
        let x = -130*walk + 260*run - 130*stop + 122*(out-back)
        let y = -20*walk + 59*run - 39*stop + 26*(out-back)
        position = CGPoint(x:x,y:y)
    }
}

private struct Previous {
    private var action = CatAction.idle
    private var started = 0.0
    private var painted = -1.0
    private var eyes = CGPoint.zero
    private let kitten = OldKitten(.ink)

    mutating func render(_ c: CGContext, gesture: Gesture, at t: Double, delta: CGPoint) {
        let changed = action != gesture.action
        if changed { action = gesture.action; started = t }
        let interval = action == .sleep ? 0.12 : (action == .idle ? 0.077 : 0.03)
        if changed || t-painted > interval {
            painted = t
            eyes = action == .move ? CGPoint(x:max(-1,min(1,delta.x/6)),y:max(-1,min(1,delta.y/6))) : .zero
        }
        kitten.draw(c,action:action,time:painted-started,gaze:eyes)
    }
}

private struct Comparison {
    let width = 1280
    let height = 720
    private let ground = NSColor(hex:"F6F5F1").cgColor
    private let divider = NSColor(hex:"E2E0D9").cgColor
    private let accent = NSColor(hex:"F5B82E").cgColor
    private let ink = NSColor(hex:"272630")
    private let muted = NSColor(hex:"78767B")
    private let kitten = Kitten(.ink)
    private var previous = Previous()
    private var rig = CatRig()
    private let steps = [("变速转身",0.0),("左右点击",3.04),("按住拖动",4.20),("滚动松开",5.98),("趴下入睡",7.62)]
    private let end = 9.4

    func label(_ c: CGContext,_ s: String,_ x: Double,_ y: Double,_ size: Double,
               _ weight: NSFont.Weight, _ color: NSColor) {
        let attrs: [NSAttributedString.Key:Any] = [
            .font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string:s,attributes:attrs))
        c.saveGState()
        c.textMatrix = .identity
        c.translateBy(x:x,y:y)
        c.scaleBy(x:1,y:-1)
        c.textPosition = CGPoint(x:-CTLineGetTypographicBounds(line,nil,nil,nil)*0.5,y:0)
        CTLineDraw(line,c)
        c.restoreGState()
    }
    func stroke(_ c: CGContext,_ x: Double,_ y: Double,_ length: Double,_ color: CGColor,_ weight: Double) {
        guard length > 0 else { return }
        c.setStrokeColor(color); c.setLineWidth(weight)
        c.move(to:CGPoint(x:x,y:y)); c.addLine(to:CGPoint(x:x+length,y:y)); c.strokePath()
    }
    func layout(_ c: CGContext, _ t: Double) {
        c.setFillColor(ground)
        c.fill(CGRect(x:0,y:0,width:width,height:height))
        c.setFillColor(divider)
        c.fill(CGRect(x:639,y:62,width:2,height:490))
        c.setLineCap(.round)
        stroke(c,261,107,118,divider,12)
        stroke(c,920,107,80,NSColor(hex:"FFD56E").cgColor,12)
        label(c,"上一版",320,107,39,.semibold,ink)
        label(c,"新版",960,107,39,.semibold,ink)
        for (i,step) in steps.enumerated() {
            let next = i+1 < steps.count ? steps[i+1].1 : end
            let start = 70+Double(i)*232
            let active = t >= step.1 && t < next
            let progress = unit((t-step.1)/(next-step.1))
            stroke(c,start,603,212,divider,6)
            stroke(c,start,603,212*progress,accent,6)
            label(c,step.0,start+106,663,30,active ? .bold : .medium,active ? ink : muted)
        }
    }

    mutating func render(_ c: CGContext, _ t: Double) {
        layout(c,t)
        let g = Gesture(at:t)
        let last = Gesture(at:t-1.0/60)
        let d = CGPoint(x:g.position.x-last.position.x,y:g.position.y-last.position.y)
        let velocity = CGPoint(x:d.x*60,y:d.y*60)
        let pose = rig.sample(action:g.action,at:t,velocity:velocity,scroll:g.action == .scroll ? -0.15 : 0)
        for index in 0...1 {
            c.saveGState()
            c.translateBy(x:Double(320+640*index)+g.position.x,y:338+g.position.y)
            c.setFillColor(NSColor(hex:"DEDCD4").withAlphaComponent(0.67).cgColor)
            c.fillEllipse(in:CGRect(x:-127,y:100,width:254,height:25))
            let scale = 3.35
            c.scaleBy(x:scale,y:scale)
            c.translateBy(x:-54,y:-56)
            if index == 0 { previous.render(c,gesture:g,at:t,delta:d) }
            else { kitten.draw(c,pose:pose) }
            c.restoreGState()
        }
    }

    mutating func run() throws {
        let stride = width * 4
        let rgb = CGColorSpace(name:CGColorSpace.sRGB)!
        let c = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:stride,
                          space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x:0,y:CGFloat(height)); c.scaleBy(x:1,y:-1)
        let pixels = Data(bytesNoCopy:c.data!,count:stride*height,deallocator:.none)
        for frame in 0..<Int(end*60) {
            try autoreleasepool {
                render(c,Double(frame)/60.0)
                c.flush()
                try FileHandle.standardOutput.write(contentsOf:pixels)
            }
        }
    }
}

@main
private enum Main {
    static func main() throws {
        var movie = Comparison()
        try movie.run()
    }
}
