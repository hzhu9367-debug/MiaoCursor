import AppKit

private struct Frame {
    enum Cat: Int { case ink, tabby, socks }
    let cat: Cat
    let old: OldCatPose
    let new: CatPose
    let offset: Double
    let cue: String

    static func take(_ cat: Cat, _ count: Int) -> [Frame] {
        var a = OldCatRig(), b = CatRig()
        var frames = [Frame]()
        var distance = 0.0, previous = 0.0
        for i in -54..<count {
            // The middle of the gallop is sampled at 120 Hz for 60 fps
            // half-speed playback. The mouse velocity stays unchanged.
            let extra = cat == .ink ? max(0,min(96,i-204)) : 0
            let t = (Double(i) - Double(extra)*0.5)/60
            let speed: Double, angle: Double, cue: String
            switch cat {
            case .ink:
                speed = (220*smooth(1.70,2.02,t) + 890*smooth(2.55,3.06,t)) * (1-smooth(4.20,4.48,t))
                angle = -0.50 - (Double.pi/2-0.50)*smooth(1.92,2.87,t)
                switch i {
                case ..<102: cue = "正脸与耳尖"
                case ..<204: cue = "转向侧面"
                case ..<300: cue = "奔跑中的尾巴    0.5×"
                default: cue = "停步后的摆动"
                }
            case .tabby:
                speed = 280*smooth(0.22,0.60,t)*(1-smooth(2.12,2.43,t))
                angle = -1.34 + 2.62*smooth(0.75,1.95,t)
                cue = i < 139 ? "转身与回头" : "立尾"
            case .socks:
                speed = 0; angle = 0; cue = "蜷尾入睡"
            }
            let v = CGPoint(x:speed*sin(angle), y:speed*cos(angle))
            let action: CatAction = cat == .socks && i >= 30 ? .sleep : (speed > 1 ? .move : .idle)
            let old = a.sample(action:action,at:t,velocity:v)
            let new = b.sample(action:action,at:t,velocity:v)
            distance -= (t-previous)*v.x*0.30
            previous = t
            if i >= 0 { frames.append(Frame(cat:cat,old:old,new:new,offset:distance,cue:cue)) }
        }
        return frames
    }
}

private struct Pair {
    let previous: OldKitten
    let current: Kitten
    init(_ coat: Coat) { previous = OldKitten(coat); current = Kitten(coat) }

    func draw(_ c: CGContext, _ f: Frame, new: Bool, x: Double, y: Double, scale: Double) {
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.scaleBy(x:scale,y:scale)
        let nap = new ? f.new.sleep : f.old.sleep
        let air = new ? Stride(f.new).airborne : OldStride(f.old).airborne
        let radius = 32 - 5*air
        c.setFillColor(NSColor(hex:"DDD8CB").withAlphaComponent(1-nap).cgColor)
        c.fillEllipse(in:CGRect(x:-radius,y:-2,width:2*radius,height:4))
        c.translateBy(x:-55,y:-96)
        if new { current.draw(c,pose:f.new) }
        else { previous.draw(c,pose:f.old) }
        c.restoreGState()
    }
}

private struct Canvas {
    let c: CGContext
    let background = NSColor(hex:"F9F7F1").cgColor
    let sand = NSColor(hex:"F2EFE5").cgColor
    let rule = NSColor(hex:"E4DFD2").cgColor
    let warm = NSColor(hex:"FFD05A").cgColor
    let ink = NSColor(hex:"27252E"), muted = NSColor(hex:"726E69")

    init(_ w: Int, _ h: Int) {
        c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x:0,y:Double(h)); c.scaleBy(x:1,y:-1)
        c.setLineCap(.round)
    }

    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: CGColor) {
        c.setFillColor(color); c.fill(CGRect(x:x,y:y,width:w,height:h))
    }

    func label(_ s: String, _ x: Double, _ y: Double, _ pt: Double,
               strong: Bool = false, faint: Bool = false, highlight: CGColor? = nil) {
        let attrs: [NSAttributedString.Key:Any] = [
            .font:NSFont.systemFont(ofSize:pt,weight:strong ? .bold : .medium),
            .foregroundColor:faint ? muted : ink]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string:s,attributes:attrs))
        let width = CTLineGetTypographicBounds(line,nil,nil,nil)
        c.saveGState()
        c.translateBy(x:x,y:y); c.scaleBy(x:1,y:-1)
        if let highlight {
            c.setLineWidth(pt*0.39)
            c.setStrokeColor(highlight)
            c.move(to:CGPoint(x:-width/2,y:0)); c.addLine(to:CGPoint(x:width/2,y:0)); c.strokePath()
        }
        c.textMatrix = .identity; c.textPosition = CGPoint(x:-width/2,y:0)
        CTLineDraw(line,c)
        c.restoreGState()
    }

    func contact(_ shots: [(String,Frame)], _ cats: [Pair], to path: String) throws {
        rect(0,0,2200,1000,background)
        rect(54,448,2092,2,rule)
        for row in 0...1 {
            let base = 402 + 440*Double(row)
            let new = row == 1
            label(new ? "新版" : "上一版",120,base-164,43,strong:true,highlight:new ? warm : rule)
            label(new ? "1.4" : "1.3",120,base-108,32,faint:true)
            for (column,shot) in shots.enumerated() {
                let x = 436 + 490*Double(column)
                let (caption,f) = shot
                cats[f.cat.rawValue].draw(c,f,new:new,x:x,y:base,scale:4.20)
                if new { label(caption,x,945,40,strong:true) }
            }
        }
        let bitmap = NSBitmapImageRep(cgImage:c.makeImage()!)
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }

    func floorMarks(_ d: Double, _ left: Double) {
        c.saveGState()
        c.setLineWidth(5); c.setStrokeColor(rule)
        for i in -1...4 {
            let dx = Double(i)*220 + d.truncatingRemainder(dividingBy:220)
            for (offset,y,length) in [(0.0,703.0,41.0), (87,725,19), (122,725,7)] {
                let x = dx+offset
                let alpha = smooth(12,110,x)*(1-smooth(624,709,x))
                if alpha < 0.01 { continue }
                c.setAlpha(alpha)
                c.move(to:CGPoint(x:left+x,y:y)); c.addLine(to:CGPoint(x:left+x+length,y:y)); c.strokePath()
            }
        }
        c.restoreGState()
    }

    func film(_ frames: [Frame], _ cats: [Pair]) throws {
        let pixels = Data(bytesNoCopy:c.data!,count:c.bytesPerRow*c.height,deallocator:.none)
        for f in frames {
            try autoreleasepool {
                rect(0,0,1536,864,background)
                rect(0,658,1536,206,sand)
                rect(767,56,2,602,rule)
                for i in 0...1 {
                    let left = 768*Double(i), x = left+384, scale = 5.95
                    label(i == 0 ? "上一版  1.3" : "新版  1.4",x,95,41,strong:true,highlight:i == 0 ? rule : warm)
                    floorMarks(scale*f.offset,left)
                    cats[f.cat.rawValue].draw(c,f,new:i == 1,x:x,y:670,scale:scale)
                }
                label(f.cue,768,804,39)
                c.flush()
                try FileHandle.standardOutput.write(contentsOf:pixels)
            }
        }
    }
}

@main private enum Compare {
    static func main() throws {
        func cat(_ path: String) throws -> Pair {
            let data = try Data(contentsOf:URL(fileURLWithPath:"Resources/"+path))
            return Pair(try JSONDecoder().decode(Coat.self,from:data))
        }
        let cats = [Pair(.ink),try cat("Cats/02-tangerine.json"),try cat("Example.txt")]
        let black = Frame.take(.ink,390), tabby = Frame.take(.tabby,222), socks = Frame.take(.socks,138)
        func flight(_ f: Frame) -> Double { abs(angleDelta(f.old.gait,0.17)) }
        let run = black[204..<300].min { flight($0) < flight($1) }!
        let shots = [("正脸",black[16]),("转身",tabby[75]),("奔跑",run),("入睡",socks[101])]
        try Canvas(2200,1000).contact(shots,cats,to:CommandLine.arguments[1])
        try Canvas(1536,864).film(black + tabby + socks,cats)
    }
}
