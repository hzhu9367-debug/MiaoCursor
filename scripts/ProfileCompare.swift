import AppKit

/// Keep the camera on the same point of the skull. Only the turn,
/// gaze and ear flicks change. Both drawings use the same pose object.
private struct Turn {
    let cat: Int
    let pose: CatPose
    let degrees: Double
    static let duration = 144

    init(cat index: Int, frame i: Int) {
        cat = index
        let v = Double(i)
        switch index {
        case 0: degrees = -12 - 33*smooth(0,37,v) - 45*smooth(37,91,v)
        case 1: degrees = 90 - 63*smooth(20,82,v) + 43*smooth(83,130,v)
        default: degrees = 8 - 98*smooth(3,99,v)
        }
        var p = CatPose()
        p.time = v/60 + Double(index)*Double(Self.duration)/60
        p.face = degrees * .pi/180
        p.body = 0
        p.look.x = sin(p.face)
        pose = p
    }
}

private struct Portrait {
    let old: FormerKitten, new: Kitten
    init(_ coat: Coat) { old = FormerKitten(coat); new = Kitten(coat) }

    func draw(_ c: CGContext, _ p: CatPose, at x: Double, _ y: Double, size: Double, current: Bool) {
        let stride = Stride(p)
        let outline = current ? CatHead(p,stride,run:0,sway:0).silhouette
                              : FormerHead(p,stride,run:0,sway:0).silhouette
        let lookX = sin(p.face)
        // For this standing pose there is no lean, stride or bounce.
        // Match the translation and scale in Kitten.draw. Only the actual
        // head is visible, so the shoulder cannot hide the chin line.
        let sx = 1-0.085*lookX*lookX
        let cx = 54 + 1.9*lookX, cy = 54.5 + 0.75*sin(p.time*3.04)
        c.saveGState()
        c.translateBy(x:x,y:y+size*4.5)
        c.scaleBy(x:size*sx,y:size)
        c.setLineJoin(.round)
        c.setStrokeColor(NSColor.white.cgColor); c.setLineWidth(4.8)
        c.addPath(outline); c.strokePath()
        c.addPath(outline); c.clip()
        c.scaleBy(x:1/sx,y:1)
        c.translateBy(x:-cx,y:-cy)
        if current { new.draw(c,pose:p) }
        else { old.draw(c,pose:p) }
        c.restoreGState()
    }
}

private struct Canvas {
    let c: CGContext
    let previous = CommandLine.arguments[2], currentVersion = CommandLine.arguments[3]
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

    func contact(_ cats: [Portrait], to path: String) throws {
        rect(0,0,2180,1100,background)
        rect(55,495,2070,2,rule)
        let turns = [Turn(cat:0,frame:37),Turn(cat:0,frame:116),
                     Turn(cat:1,frame:136),Turn(cat:2,frame:125)]
        for row in 0...1 {
            let y = 250 + 490*Double(row), current = row == 1
            label(current ? "新版" : "上一版",120,y-3,42,strong:true,highlight:current ? warm : rule)
            label(current ? currentVersion : previous,120,y+51,32,faint:true)
            for (column,turn) in turns.enumerated() {
                let x = 449 + 485*Double(column), portrait = cats[turn.cat]
                portrait.draw(c,turn.pose,at:x,y,size:8.9,current:current)
                if current {
                    label(portrait.new.coat.name + "  " + String(Int(abs(turn.degrees))) + "°",x,1045,40,strong:true)
                }
            }
        }
        let png = NSBitmapImageRep(cgImage:c.makeImage()!)
        try png.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
    }

    func film(_ cats: [Portrait]) throws {
        let pixels = Data(bytesNoCopy:c.data!,count:c.bytesPerRow*c.height,deallocator:.none)
        for (index,portrait) in cats.enumerated() {
            for i in 0..<Turn.duration {
                try autoreleasepool {
                    let f = Turn(cat:index,frame:i)
                    rect(0,0,1536,864,background)
                    rect(767,54,2,666,rule)
                    for side in 0...1 {
                        let current = side==1, x = 384.0 + 768.0*Double(side)
                        label(current ? "新版  " + currentVersion : "上一版  " + previous,x,87,41,strong:true,
                              highlight:current ? warm : rule)
                        portrait.draw(c,f.pose,at:x,441,size:12.0,current:current)
                    }
                    label(portrait.new.coat.name,768,819,40,strong:true)
                    c.flush()
                    try FileHandle.standardOutput.write(contentsOf:pixels)
                }
            }
        }
    }
}

@main private enum Compare {
    static func main() throws {
        func read(_ name: String) throws -> Portrait {
            let data = try Data(contentsOf:URL(fileURLWithPath:"Resources/"+name))
            return Portrait(try JSONDecoder().decode(Coat.self,from:data))
        }
        let cats = [Portrait(.ink),try read("Cats/02-tangerine.json"),try read("Example.txt")]
        try Canvas(2180,1100).contact(cats,to:CommandLine.arguments[1])
        try Canvas(1536,864).film(cats)
    }
}
