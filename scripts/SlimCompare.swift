import AppKit

// Drive the two renderers from one rig. The turn passes through profile,
// rear three-quarter and directly away, without resetting the tail.
private struct Frame {
    let socks: Bool
    let pose: CatPose
    let offset: Double
    let cue: String

    static func take(socks: Bool) -> [Frame] {
        var rig = CatRig()
        var distance = 0.0, frames = [Frame]()
        for i in -54..<(socks ? 360 : 210) {
            let t = Double(i)/60
            let speed: Double, yaw: Double, cue: String
            if socks {
                speed = 278*smooth(0.16,0.58,t) + 854*smooth(2.22,2.97,t) - 854*smooth(3.83,4.67,t)
                let a = smooth(0.52,1.96,t)
                let b = smooth(2.13,2.92,t)
                yaw = -1.35 - 1.15*a - (Double.pi-2.5)*b - 1.83*smooth(3.88,5.50,t)
                switch i {
                case ..<88: cue = "白袜转身"
                case ..<164: cue = "侧后方"
                case ..<242: cue = "背向奔跑"
                default: cue = "转回侧面"
                }
            } else {
                speed = 270*smooth(1.10,1.68,t)
                yaw = -0.39 - (Double.pi/2-0.39)*smooth(1.32,2.42,t)
                cue = i < 76 ? "正脸" : (i < 148 ? "回头" : "侧脸")
            }
            let v = CGPoint(x:speed*sin(yaw), y:speed*cos(yaw))
            let p = rig.sample(action:speed > 1 ? .move : .idle,at:t,velocity:v)
            distance -= v.x*0.30/60
            if i >= 0 { frames.append(Frame(socks:socks,pose:p,offset:distance,cue:cue)) }
        }
        return frames
    }
}

private struct Pair {
    let previous: PreviousKitten
    let current: Kitten
    init(_ coat: Coat) { previous = PreviousKitten(coat); current = Kitten(coat) }

    func draw(_ c: CGContext, _ f: Frame, new: Bool, x: Double, y: Double, scale: Double) {
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.scaleBy(x:scale,y:scale)
        let radius = 22 + 10*abs(sin(f.pose.body)) - 5*Stride(f.pose).airborne
        c.setFillColor(NSColor(hex:"DDD8CB").cgColor)
        c.fillEllipse(in:CGRect(x:-radius,y:-2,width:2*radius,height:4))
        c.translateBy(x:-55,y:-96)
        if new { current.draw(c,pose:f.pose) }
        else { previous.draw(c,pose:f.pose) }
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
            label(new ? "1.4.1" : "1.4",120,base-108,32,faint:true)
            for (column,shot) in shots.enumerated() {
                let x = 436 + 490*Double(column)
                let (caption,f) = shot
                cats[f.socks ? 1 : 0].draw(c,f,new:new,x:x,y:base,scale:4.20)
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
                    label(i == 0 ? "上一版  1.4" : "新版  1.4.1",x,95,41,strong:true,highlight:i == 0 ? rule : warm)
                    floorMarks(scale*f.offset,left)
                    cats[f.socks ? 1 : 0].draw(c,f,new:i == 1,x:x,y:670,scale:scale)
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
        let data = try Data(contentsOf:URL(fileURLWithPath:"Resources/Example.txt"))
        let cats = [Pair(.ink),Pair(try JSONDecoder().decode(Coat.self,from:data))]
        let black = Frame.take(socks:false), socks = Frame.take(socks:true)
        let shots = [("正脸",black[12]),("侧脸",black[164]),
                     ("白袜转身",socks[132]),("背向奔跑",socks[211])]
        try Canvas(2200,1000).contact(shots,cats,to:CommandLine.arguments[1])
        try Canvas(1536,864).film(black + socks,cats)
    }
}
