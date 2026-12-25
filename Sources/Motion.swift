import Foundation

enum CatAction: String, CaseIterable {
    case idle, move, left, right, middle, drag, load, scroll, volume, shake, dizzy, sleep
}

/// Feed all samples, including button edges and wheel events, on the same monotonic clock.
final class CatMotion {
    private var lastPosition: CGPoint?
    private var lastActivity = -Double.infinity
    private var movingUntil = -Double.infinity
    private var feedback: (action: CatAction, until: Double)?
    private var held = 0
    private var pressOrigin = CGPoint(x: 0, y: 0)
    private var dragging = false
    private var shake = ShakeDetector()

    func reset() {
        lastPosition = nil
        lastActivity = -.infinity
        movingUntil = -.infinity
        feedback = nil
        held = 0
        dragging = false
        shake = ShakeDetector()
    }

    func volumeChanged(at time: Double) {
        lastActivity = time
        feedback = (.volume, time + 0.85)
        shake = ShakeDetector()
    }

    func update(at time: Double, position: CGPoint, buttons: Int, scrolling: Bool) -> CatAction {
        let mask = buttons & 7
        if lastPosition == nil {
            lastPosition = position
            lastActivity = time
        }
        let previous = lastPosition ?? position
        let distance = hypot(position.x - previous.x, position.y - previous.y)
        // A point or less of touchpad drift should not wake a resting cat.
        // Compare with the last accepted sample so slow deliberate moves accumulate.
        let moved = distance > 1.25
        let jumped = distance > 300
        if moved {
            lastPosition = position
            lastActivity = time
            movingUntil = jumped ? time : time + 0.115
        }

        if mask != held {
            lastActivity = time
            dragging = false
            held = mask
            pressOrigin = position
            if mask != 0 {
                // Keep even a one-frame tap visible for a full paw stroke.
                feedback = (paw(for: mask), time + 0.22)
            }
        }
        if jumped {
            pressOrigin = position
            if feedback?.action == .shake || feedback?.action == .dizzy { feedback = nil }
        }
        if mask != 0 || scrolling || jumped {
            shake = ShakeDetector()
        }
        if mask != 0 {
            lastActivity = time
            if mask == 1 && hypot(position.x - pressOrigin.x, position.y - pressOrigin.y) >= 5 {
                dragging = true
                feedback = nil
            }
            return dragging ? .drag : paw(for: mask)
        }

        if scrolling {
            lastActivity = time
            feedback = (.scroll, time + 0.32)
        } else if moved && !jumped {
            if let reaction = shake.observe(from: previous, to: position, at: time) {
                feedback = (reaction, time + (reaction == .dizzy ? 1.15 : 0.52))
            }
        }
        if let current = feedback, current.until > time { return current.action }
        if time < movingUntil { return .move }
        return time - lastActivity >= 7 ? .sleep : .idle
    }

    private func paw(for mask: Int) -> CatAction {
        if mask & 4 != 0 || mask == 3 { return .middle }
        return mask == 2 ? .right : .left
    }
}

/// Sample headings by distance so a shake can run at different frame rates and angles.
private struct ShakeDetector {
    private var anchor: CGPoint?
    private var heading = CGPoint(x: 0, y: 0)
    private var headingTime = -Double.infinity
    private var lastTurn = -Double.infinity
    private var turns = 0

    mutating func observe(from previous: CGPoint, to point: CGPoint, at time: Double) -> CatAction? {
        if anchor == nil { anchor = previous }
        guard let start = anchor else { return nil }
        let dx = point.x - start.x, dy = point.y - start.y
        let length = hypot(dx, dy)
        guard length >= 16 else { return nil }
        anchor = point
        let next = CGPoint(x: dx / length, y: dy / length)
        let reversed = heading.x * next.x + heading.y * next.y < -0.76
        let quick = time - headingTime <= 0.16
        heading = next
        headingTime = time
        if !quick || time - lastTurn > 0.26 { turns = 0 }
        guard quick && reversed else { return nil }
        lastTurn = time
        turns += 1
        if turns >= 4 { return .dizzy }
        return turns >= 2 ? .shake : nil
    }
}
