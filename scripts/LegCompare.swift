import AppKit

// Each frame has just one pose, shared by both renderers and the contact sheet.
private struct Frame {
    let pose: CatPose
    let orange: Bool
    let slow: Bool
    let distance: Double
    let caption: String

    static func sequence() -> [Frame] {
        var rig = CatRig()
        var frames: [Frame] = []
        var distance = 0.0, previous = 0.0
        for i in -112..<708 {
            // Sample quarter speed at 240 Hz without repeating any frames.
            let slow = 306..<474
            let elapsed = min(slow.count, max(0, i - slow.lowerBound))
            let t = (Double(i) - 0.75 * Double(elapsed)) / 60
            let orange = i >= 540
            let speed: Double, yaw: Double
            if orange {
                speed = (290 * smooth(7.08,7.40,t) + 860 * smooth(7.80,8.19,t)) * (1-smooth(8.98,9.28,t))
                yaw = 0.86 + 0.6 * smooth(7.48,8.00,t)
            } else {
                speed = (150 * smooth(0.44,0.84,t) + 142 * smooth(1.78,2.30,t)
                        + 908 * smooth(3.42,3.94,t)) * (1-smooth(6.04,6.32,t))
                yaw = -0.85 - (Double.pi/2-0.85)*smooth(1.66,2.40,t)
            }
            let v = CGPoint(x: speed*sin(yaw), y: speed*cos(yaw))
            let p = rig.sample(action: speed > 1 ? .move : .idle, at: t, velocity: v)
            distance -= v.x * (t-previous) * 0.3
            previous = t
            guard i >= 0 else { continue }
            let caption: String
            switch i {
            case ..<112: caption = "慢走"
            case ..<206: caption = "迈步"
            case ..<306: caption = "奔跑"
            case ..<474: caption = "慢放"
            case ..<540: caption = "收步"
            default: caption = "橘猫"
            }
            frames.append(Frame(pose:p, orange:orange, slow:slow.contains(i), distance:distance, caption:caption))
        }
        return frames
    }
}

private struct Pair {
    let old: OldKitten
    let new: Kitten

    init(_ coat: Coat) { old = OldKitten(coat); new = Kitten(coat) }
    func draw(_ c: CGContext, pose: CatPose, current: Bool, x: Double, y: Double, scale: Double) {
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.scaleBy(x:scale,y:scale)
        c.setFillColor(NSColor(hex:"DAD5C9").cgColor)
        c.fillEllipse(in:CGRect(x:-30,y:-1.8,width:60,height:3.8))
        c.translateBy(x:-54,y:-96)
        if current { new.draw(c,pose:pose) }
        else { old.draw(c,pose:pose) }
        c.restoreGState()
    }
}

private struct Paper {
    let c: CGContext
    let bg = NSColor(hex:"F9F7F1").cgColor, rule = NSColor(hex:"E0DCD0").cgColor
    let ink = NSColor(hex:"24232D"), yellow = NSColor(hex:"FFD060").cgColor

    init(width: Int, height: Int) {
        c = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x:0,y:Double(height))
        c.scaleBy(x:1,y:-1)
        c.setLineCap(.round)
    }

    func clear() {
        c.setFillColor(bg)
        c.fill(CGRect(x:0,y:0,width:c.width,height:c.height))
    }

    func label(_ text: String, x: Double, y: Double, size: Double, mark: CGColor? = nil) {
        let attrs: [NSAttributedString.Key:Any] = [
            .font:NSFont.systemFont(ofSize:size,weight:mark == nil ? .medium : .bold), .foregroundColor:ink]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attrs))
        let w = CTLineGetTypographicBounds(line,nil,nil,nil)
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.scaleBy(x:1,y:-1)
        if let mark {
            c.setStrokeColor(mark)
            c.setLineWidth(size*0.4)
            c.move(to:CGPoint(x:-w/2,y:0)); c.addLine(to:CGPoint(x:w/2,y:0)); c.strokePath()
        }
        c.textMatrix = .identity
        c.textPosition = CGPoint(x:-w/2,y:0)
        CTLineDraw(line,c)
        c.restoreGState()
    }

    func tag(current: Bool, x: Double, y: Double) {
        label(current ? "新版" : "上一版",x:x,y:y,size:42,mark:current ? yellow : rule)
    }

    func sheet(_ frames: [Frame], cats: Pair, to url: URL) throws {
        // Choose actual frames of each gait rather than staging a different pose.
        func nearest(_ range: Range<Int>, _ turn: Double) -> CatPose {
            func error(_ f: Frame) -> Double { abs(angleDelta(f.pose.gait,turn * 2 * .pi)) }
            return frames[range].min(by:{ error($0) < error($1) })!.pose
        }
        let poses = [("站立",frames[12].pose), ("迈步",nearest(150..<205,0.13)),
                     ("前伸",nearest(306..<390,0.06)), ("屈腿",nearest(306..<390,0.755))]
        clear()
        c.setFillColor(rule)
        c.fill(CGRect(x:60,y:452,width:2080,height:2))
        for row in 0...1 {
            let base = 402 + Double(row)*440
            tag(current:row==1,x:116,y:base-141)
            for (j,entry) in poses.enumerated() {
                let x = 423 + Double(j)*493
                cats.draw(c,pose:entry.1,current:row==1,x:x,y:base,scale:4.22)
                if row == 1 { label(entry.0,x:x,y:941,size:39) }
            }
        }
        let rep = NSBitmapImageRep(cgImage:c.makeImage()!)
        try rep.representation(using:.png,properties:[:])!.write(to:url)
    }

    func side(_ frame: Frame, left: Double, cats: Pair, current: Bool) {
        let scale = 5.95
        let center = left + 384, base = 672.0
        tag(current:current,x:center,y:98)
        c.setStrokeColor(rule)
        c.setLineWidth(5)
        for i in -1...4 {
            let dx = Double(i)*226 + (frame.distance * scale).truncatingRemainder(dividingBy:226)
            for (px,py,len) in [(0.0,34.0,44.0), (89,51,20), (124,51,8)] {
                let x = dx + px
                let alpha = smooth(12,104,x) * (1 - smooth(624,710,x))
                if alpha <= 0 { continue }
                c.setAlpha(alpha)
                c.move(to:CGPoint(x:left+x,y:base+py)); c.addLine(to:CGPoint(x:left+x+len,y:base+py))
                c.strokePath()
            }
        }
        c.setAlpha(1)
        cats.draw(c,pose:frame.pose,current:current,x:center,y:base,scale:scale)
    }

    func movie(_ frames: [Frame], black: Pair, orange: Pair) throws {
        let pixels = Data(bytesNoCopy:c.data!,count:c.bytesPerRow*c.height,deallocator:.none)
        for frame in frames {
            try autoreleasepool {
                clear()
                c.setFillColor(NSColor(hex:"F1EEE5").cgColor)
                c.fill(CGRect(x:0,y:658,width:1536,height:206))
                c.setFillColor(rule)
                c.fill(CGRect(x:767,y:61,width:2,height:597))
                let pair = frame.orange ? orange : black
                side(frame,left:0,cats:pair,current:false)
                side(frame,left:768,cats:pair,current:true)
                label(frame.slow ? "0.25×  慢放" : frame.caption,x:768,y:802,size:38,
                      mark:frame.slow ? yellow : nil)
                c.flush()
                try FileHandle.standardOutput.write(contentsOf:pixels)
            }
        }
    }
}

@main private enum Main {
    static func main() throws {
        let frames = Frame.sequence()
        let black = Pair(.ink)
        let url = URL(fileURLWithPath:"Resources/Cats/02-tangerine.json")
        let orange = Pair(try JSONDecoder().decode(Coat.self,from:Data(contentsOf:url)))
        try Paper(width:2200,height:1000).sheet(frames,cats:black,to:URL(fileURLWithPath:CommandLine.arguments[1]))
        try Paper(width:1536,height:864).movie(frames,black:black,orange:orange)
    }
}
