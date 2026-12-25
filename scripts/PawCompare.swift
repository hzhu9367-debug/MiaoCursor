import AppKit

/// A brief move before the cut picks the natural resting side. The
/// clip itself begins after the cat has come to rest. Every output
/// frame advances the actual spring model by 1/120 s for half speed.
private struct Take {
    static let down = 36, up = 102, count = 156
    static let still = down + 24  // 200 ms after the press

    let caption: String
    let previous: OldKitten
    let current: Kitten
    let poses: [CatPose]

    init(_ coat: Coat, _ action: CatAction, _ title: String) {
        caption = coat.name + "  ·  " + title
        previous = OldKitten(coat)
        current = Kitten(coat)
        var rig = CatRig(), frames = [CatPose]()
        let sign: Double = action == .right ? 1 : -1
        for i in -126..<Self.count {
            let warmup = i < -106
            let pressing = (Self.down..<Self.up).contains(i)
            let input: CatAction = warmup ? .move : (pressing ? action : .idle)
            let velocity = warmup ? CGPoint(x:200*sign,y:80) : .zero
            let p = rig.sample(action:input,at:Double(i)/120,velocity:velocity)
            if i >= 0 { frames.append(p) }
        }
        precondition(frames[0].body*sign > 1 && frames[Self.still].body*sign > 0.7)
        precondition(frames[Self.still].left > 0.99 || action == .right)
        precondition(frames[Self.still].right > 0.99 || action == .left)
        precondition(max(frames.last!.left,frames.last!.right) < 0.001)
        poses = frames
    }

    func draw(_ c: CGContext, frame: Int, updated: Bool, at x: Double, _ base: Double, scale: Double) {
        let p = poses[frame]
        c.saveGState()
        c.translateBy(x:x,y:base)
        c.scaleBy(x:scale,y:scale)
        c.translateBy(x:-54,y:-96)
        if updated { current.draw(c,pose:p) }
        else { previous.draw(c,pose:p) }
        c.restoreGState()
    }
}

private struct Canvas {
    let c: CGContext
    let background = NSColor(hex:"F9F7F1").cgColor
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

    func contact(_ clips: [Take], to path: String) throws {
        rect(0,0,2260,1350,background)
        rect(56,598,2148,2,rule)
        for row in 0...1 {
            let base = 550 + 600*Double(row)
            let new = row == 1
            label(new ? "新版" : "上一版",124,base-221,45,strong:true,highlight:new ? warm : rule)
            label(new ? "1.4.4" : "1.4.3",124,base-157,35,faint:true)
            for (column,clip) in clips.enumerated() {
                let x = 560 + 665*Double(column) + [44.0,-58.0,28.0][column]
                clip.draw(c,frame:Take.still,updated:new,at:x,base,scale:6.05)
                if new { label(clip.caption,560+665*Double(column),1278,44,strong:true) }
            }
        }
        let rep = NSBitmapImageRep(cgImage:c.makeImage()!)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }

    func film(_ clips: [Take]) throws {
        let pixels = Data(bytesNoCopy:c.data!,count:c.bytesPerRow*c.height,deallocator:.none)
        for clip in clips {
            for i in clip.poses.indices {
                try autoreleasepool {
                    rect(0,0,1536,864,background)
                    rect(767,48,2,674,rule)
                    for side in 0...1 {
                        let new = side == 1, x = 384 + 768*Double(side)
                        label(new ? "新版  1.4.4" : "上一版  1.4.3",x,84,42,strong:true,highlight:new ? warm : rule)
                        clip.draw(c,frame:i,updated:new,at:x+(clip.poses[0].body<0 ? 26 : -26),707,scale:6.70)
                    }
                    label(clip.caption,768,806,42,strong:true)
                    label("0.5×",1426,806,34,faint:true)
                    c.flush()
                    try FileHandle.standardOutput.write(contentsOf:pixels)
                }
            }
        }
    }
}

@main private enum Compare {
    static func main() throws {
        func load(_ path: String) throws -> Coat {
            let data = try Data(contentsOf:URL(fileURLWithPath:"Resources/"+path))
            return try JSONDecoder().decode(Coat.self,from:data)
        }
        let clips = [Take(.ink,.left,"左爪"),
                     Take(try load("Cats/02-tangerine.json"),.right,"右爪"),
                     Take(try load("Example.txt"),.middle,"双爪")]
        try Canvas(2260,1350).contact(clips,to:CommandLine.arguments[1])
        try Canvas(1536,864).film(clips)
    }
}
