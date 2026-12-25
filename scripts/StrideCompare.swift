import AppKit

// Playback time changes, not mouse speed. During slow motion the same simulation
// is sampled at 240 Hz. No repeated frames, screen recording or image tweening.
private struct Run {
    let time: Double
    let velocity: CGPoint
    let action: CatAction
    let caption: String
    let slow: Bool

    init(frame: Int) {
        let slowFrames = min(168, max(0, frame - 327))
        let t = (Double(frame) - 0.75 * Double(slowFrames)) / 60
        time = t
        slow = (327..<495).contains(frame)
        let trot = 320 * smooth(0.22, 0.55, t)
        let sprint = 880 * smooth(1.38, 1.94, t)
        let left = (trot + sprint) * (1 - smooth(3.08, 3.25, t))
        let right = 1200 * smooth(4.10, 4.72, t) * (1 - smooth(6.45, 6.78, t))
        velocity = CGPoint(x: right - left, y: 0)
        action = abs(velocity.x) > 1 ? .move : .idle
        switch frame {
        case ..<83: caption = "起步小跑"
        case ..<185: caption = "加速冲刺"
        case ..<246: caption = "急停回稳"
        case ..<327: caption = "转身起跑"
        case ..<495: caption = "蹬地、腾空、落地"
        default: caption = "减速收步"
        }
    }
}

private struct StrideFilm {
    let width = 1536, height = 864
    let floorY = 646.0, scale = 5.7
    let sky = NSColor(hex: "F9F7F1").cgColor
    let floor = NSColor(hex: "F1EEE5").cgColor
    let rule = NSColor(hex: "E1DDD2").cgColor
    let shadow = NSColor(hex: "D7D2C5").cgColor
    let ink = NSColor(hex: "24232D")
    let accent = NSColor(hex: "FFD060").cgColor
    let oldCat = OldKitten(.ink), newCat = Kitten(.ink)
    var oldRig = OldCatRig(), newRig = CatRig()
    var offset = 0.0, previousTime = 0.0

    func label(_ c: CGContext, _ text: String, _ x: Double, _ y: Double,
               _ size: Double, _ weight: NSFont.Weight) {
        let attrs: [NSAttributedString.Key:Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: ink]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        c.saveGState()
        c.textMatrix = .identity
        c.translateBy(x: x, y: y)
        c.scaleBy(x: 1, y: -1)
        c.textPosition = CGPoint(x: -CTLineGetTypographicBounds(line, nil, nil, nil) / 2, y: 0)
        CTLineDraw(line, c)
        c.restoreGState()
    }

    func layout(_ c: CGContext, _ run: Run) {
        c.setFillColor(sky)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.setFillColor(floor)
        c.fill(CGRect(x: 0, y: floorY - 14, width: Double(width), height: Double(height)-floorY+14))
        c.setFillColor(rule)
        c.fill(CGRect(x: 767, y: 68, width: 2, height: floorY - 82))
        let badge = CGRect(x: run.slow ? 550 : 632, y: 752, width: run.slow ? 122 : 84, height: 54)
        c.setFillColor(run.slow ? accent : rule)
        c.addPath(CGPath(roundedRect: badge, cornerWidth: 27, cornerHeight: 27, transform: nil))
        c.fillPath()
        label(c, run.slow ? "0.25×" : "1×", badge.midX, 790, 30, .bold)
        label(c, run.caption, run.slow ? 844 : 813, 792, 38, .semibold)
    }

    func stage(_ c: CGContext, new: Bool) {
        let center = 384.0
        let mark = new ? 162.0 : 190.0
        c.setLineCap(.round)
        c.setStrokeColor(new ? accent : rule)
        c.setLineWidth(16)
        c.move(to: CGPoint(x: center - mark/2, y: 112))
        c.addLine(to: CGPoint(x: center + mark/2, y: 112))
        c.strokePath()
        label(c, new ? "新版  1.2" : "上一版  1.1", center, 112, 42, .bold)

        // The camera follows the body. Low-contrast marks on the ground
        // show travel direction and speed, identically on both sides.
        c.setLineWidth(5)
        c.setStrokeColor(rule)
        for n in -2...4 {
            let x = Double(n)*226 + offset.truncatingRemainder(dividingBy: 226)
            for (dx, dy, length) in [(0.0, 30.0, 44.0), (89, 48, 18), (118, 48, 6)] {
                let start = x + dx
                let alpha = smooth(12, 104, start) * (1 - smooth(624, 710, start))
                guard alpha > 0 else { continue }
                c.setAlpha(alpha)
                c.move(to: CGPoint(x: start, y: floorY + dy))
                c.addLine(to: CGPoint(x: start + length, y: floorY + dy))
                c.strokePath()
            }
        }
        c.setAlpha(1)
        c.setFillColor(shadow)
        c.fillEllipse(in: CGRect(x: center - 176, y: floorY - 11, width: 352, height: 24))
        c.translateBy(x: center, y: floorY)
        c.scaleBy(x: scale, y: scale)
        c.translateBy(x: -54, y: -96)
    }

    mutating func render(_ c: CGContext, frame: Int) {
        let run = Run(frame: frame)
        let old = oldRig.sample(action: run.action, at: run.time, velocity: run.velocity)
        let new = newRig.sample(action: run.action, at: run.time, velocity: run.velocity)
        // 1,200 pt/s at full stride ≈ 120 drawing units per cycle at 3 Hz.
        // Apply one camera speed to both versions, even as their strides differ.
        offset -= run.velocity.x * (run.time - previousTime) * (120 * 3 * scale / 1200)
        previousTime = run.time
        layout(c, run)
        for side in 0...1 {
            c.saveGState()
            c.translateBy(x: Double(side * width / 2), y: 0)
            stage(c, new: side == 1)
            if side == 0 { oldCat.draw(c, pose: old) }
            else { newCat.draw(c, pose: new) }
            c.restoreGState()
        }
    }

    mutating func renderMovie() throws {
        let bytes = width * 4
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                          bytesPerRow: bytes, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: Double(height))
        c.scaleBy(x: 1, y: -1)
        let pixels = Data(bytesNoCopy: c.data!, count: bytes * height, deallocator: .none)
        // Let both rigs settle in idle before the take. This also keeps the
        // regular blink sequence out of the quarter-speed close-up.
        for frame in -120..<0 {
            let t = Double(frame) / 60
            _ = oldRig.sample(action: .idle, at: t, velocity: .zero)
            _ = newRig.sample(action: .idle, at: t, velocity: .zero)
        }
        for frame in 0..<600 {
            try autoreleasepool {
                render(c, frame: frame)
                c.flush()
                try FileHandle.standardOutput.write(contentsOf: pixels)
            }
        }
    }
}

@main
private enum Main {
    static func main() throws {
        var movie = StrideFilm()
        try movie.renderMovie()
    }
}
