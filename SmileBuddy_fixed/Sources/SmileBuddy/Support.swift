import AppKit

enum ActiveCharacter: String, CaseIterable { case smileBuddy = "SmileBuddy", towelie = "Towelie" }

enum AppSettings {
    static var soundEnabled = true, dialogueEnabled = true, randomEventsEnabled = true
    static var animationScale: Double = 1.0, animationSpeed: Double = 1.0
}

enum Easing {
    static func clamp(_ x: Double) -> Double { max(0, min(1, x)) }
    static func easeInOut(_ x: Double) -> Double { let t = clamp(x); return t * t * (3 - 2 * t) }
    static func easeOutCubic(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
    static func easeOutBack(_ x: Double) -> Double { let t = clamp(x) - 1; return 1 + 2.7 * t * t * t + 1.7 * t * t }
}

final class AnimationTimeline {
    var elapsed: Double = 0, duration: Double = 0
    var isRunning: Bool { elapsed < duration }
    func start(duration d: Double) { elapsed = 0; duration = d }
    func step(dt: Double) { elapsed += dt }
    func reset() { elapsed = 0; duration = 0 }
    func progress(from a: Double, to b: Double) -> Double { Easing.clamp((elapsed - a) / max(0.001, b - a)) }
}

struct ScreenShake {
    var offset = CGPoint.zero
    private var left = 0.0, total = 1.0, power: CGFloat = 0
    mutating func trigger(intensity: CGFloat, duration: Double) { power = intensity; left = duration; total = duration }
    mutating func update(dt: Double) {
        left = max(0, left - dt)
        let k = power * CGFloat(left / total)
        offset = CGPoint(x: CGFloat.random(in: -1...1) * k, y: CGFloat.random(in: -1...1) * k)
    }
}

final class ParticleSystem {
    private struct P { var pos: CGPoint; var v: CGVector; var life: Double; var px: CGFloat; var color: NSColor; var art: [String] }
    private var items: [P] = []
    private let puff = ["..ooo..", ".o##oo.", "o###ooo", "o##oooo", "ooooooo", ".ooooo.", "..ooo.."]
    private let star = ["...o...", "...o...", "..o#o..", "oo###oo", "..o#o..", "...o...", "...o..."]
    private let flame = ["...o...", "..oo...", "..ooo.o", ".oo#ooo", "oo###oo", "oo###oo", ".oo#oo."]
    private let note = ["...oooo", "...o..o", "...o..o", "...o...", ".ooo...", "o#oo...", ".oo...."]
    private func spawn(_ at: CGPoint, _ n: Int, _ speed: CGFloat, _ colors: [NSColor], _ arts: [[String]], up: CGFloat = 0) {
        for _ in 0..<n {
            items.append(P(pos: at, v: CGVector(dx: .random(in: -speed...speed), dy: .random(in: -speed...speed) + up),
                life: .random(in: 0.6...1.4), px: CGFloat(Int.random(in: 2...3)), color: colors.randomElement()!, art: arts.randomElement()!))
        }
    }
    func spawnSmoke(at p: CGPoint) { spawn(p, 2, 18, [.lightGray, .gray], [puff], up: 40) }
    func spawnDustCloud(at p: CGPoint) { spawn(p, 34, 110, [.lightGray, .gray, .brown], [puff]) }
    func spawnHaloDissolve(at p: CGPoint) { spawn(p, 3, 60, [.systemYellow, .orange], [star]) }
    func spawnDisco(at p: CGPoint) { spawn(p, 4, 130, [.systemPink, .systemTeal, .systemYellow, .systemPurple], [star, note]) }
    func spawnRage(at p: CGPoint) { spawn(p, 34, 220, [.systemRed, .systemOrange], [flame]) }
    func update(dt: Double) {
        for i in items.indices {
            items[i].pos.x += items[i].v.dx * CGFloat(dt); items[i].pos.y += items[i].v.dy * CGFloat(dt)
            items[i].life -= dt
        }
        items.removeAll { $0.life <= 0 }
    }
    func draw(in ctx: CGContext) {
        for p in items {
            let a = CGFloat(min(1, p.life * 1.5))
            for (row, line) in p.art.enumerated() {
                for (col, ch) in line.enumerated() where ch != "." {
                    let c = ch == "#" ? (p.color.blended(withFraction: 0.65, of: .white) ?? p.color) : p.color
                    ctx.setFillColor(c.withAlphaComponent(a).cgColor)
                    ctx.fill(CGRect(x: p.pos.x.rounded() + CGFloat(col) * p.px, y: p.pos.y.rounded() + CGFloat(6 - row) * p.px, width: p.px, height: p.px))
                }
            }
        }
    }
}

struct FallingObject {
    var isVisible = false
    var opacity: CGFloat = 1
    private var x: CGFloat = 0, y: CGFloat = 0, floor: CGFloat = 0, vy: CGFloat = 0, label = ""
    mutating func spawn(centerX: CGFloat, startY: CGFloat, landingY: CGFloat, label l: String) {
        x = centerX; y = startY; floor = landingY - 44; vy = 0; label = l; opacity = 1; isVisible = true
    }
    mutating func update(dt: Double) -> Bool {
        vy -= 1400 * CGFloat(dt); y = max(floor, y + vy * CGFloat(dt))
        return y <= floor
    }
    mutating func reset() { isVisible = false }
    func draw(in ctx: CGContext) {
        guard isVisible, opacity > 0.01 else { return }
        // Пиксельная могила: маленькая картинка без сглаживания, увеличенная в 2 раза
        let w = 72, h = 88
        guard let small = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        small.setShouldAntialias(false); small.setAllowsFontSmoothing(false); small.setShouldSmoothFonts(false)
        func box(_ x: Int, _ y: Int, _ bw: Int, _ bh: Int, _ white: CGFloat) {
            small.setFillColor(NSColor(white: white, alpha: 1).cgColor)
            small.fill(CGRect(x: x, y: y, width: bw, height: bh))
        }
        // Контур и сам камень с круглым (ступенчатым) верхом
        box(8, 9, 56, 66, 0); box(10, 75, 52, 5, 0); box(14, 80, 44, 4, 0); box(20, 84, 32, 3, 0)
        box(9, 9, 54, 65, 0.66); box(11, 74, 50, 5, 0.66); box(15, 79, 42, 4, 0.66); box(21, 83, 30, 3, 0.66)
        box(10, 10, 3, 63, 0.8); box(59, 10, 3, 63, 0.5)
        // Подставка
        box(0, 0, 72, 10, 0); box(1, 1, 70, 8, 0.45); box(1, 7, 70, 2, 0.58)
        // Крест
        box(33, 56, 6, 24, 0.2); box(27, 69, 18, 5, 0.2)
        // Трещинки
        box(15, 66, 1, 5, 0.35); box(16, 62, 1, 4, 0.35); box(54, 17, 1, 4, 0.35); box(53, 13, 1, 4, 0.35)
        NSGraphicsContext.saveGraphicsState()
        let g = NSGraphicsContext(cgContext: small, flipped: false)
        g.shouldAntialias = false
        NSGraphicsContext.current = g
        let font = NSFont(name: "Monaco", size: 9) ?? NSFont.monospacedSystemFont(ofSize: 9, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let lines = ["R.I.P.", ActiveCharacter.towelie.rawValue.uppercased()] + label.split(separator: " ").map { String($0) }
        for (i, line) in lines.prefix(4).enumerated() {
            let tw = (line as NSString).size(withAttributes: attrs).width
            (line as NSString).draw(at: CGPoint(x: ((CGFloat(w) - tw) / 2).rounded(), y: CGFloat(43 - i * 11)), withAttributes: attrs)
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let image = small.makeImage() else { return }
        ctx.saveGState()
        ctx.setAlpha(opacity)
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: (x - CGFloat(w)).rounded(), y: y.rounded(), width: CGFloat(w * 2), height: CGFloat(h * 2)))
        ctx.restoreGState()
    }
}

final class SpeechBubble {
    var text = ""
    var left = 0.0
    func hide() { left = 0 }
    func draw(in ctx: CGContext, anchor: CGPoint, boundsSize: CGSize) {
        guard left > 0, !text.isEmpty else { return }
        // Рисуем маленькую картинку без сглаживания и увеличиваем: получаются крупные пиксели
        let font = NSFont(name: "Monaco", size: 9) ?? NSFont.monospacedSystemFont(ofSize: 9, weight: .regular)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let w = Int((text as NSString).size(withAttributes: attrs).width.rounded(.up)) + 12, h = 23
        guard let small = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        small.setShouldAntialias(false); small.setAllowsFontSmoothing(false); small.setShouldSmoothFonts(false)
        func box(_ x: Int, _ y: Int, _ bw: Int, _ bh: Int, _ white: Bool) {
            small.setFillColor(white ? NSColor.white.cgColor : NSColor.black.cgColor)
            small.fill(CGRect(x: x, y: y, width: bw, height: bh))
        }
        // Рамка со ступенчатыми углами
        box(2, 5, w - 4, 18, false); box(1, 6, w - 2, 16, false); box(0, 7, w, 14, false)
        box(2, 6, w - 4, 16, true); box(1, 7, w - 2, 14, true)
        // Хвостик лесенкой
        let c = w / 2
        for i in 0..<4 {
            box(c - 4 + i, 4 - i, 8 - 2 * i, 1, false)
            if i < 3 { box(c - 3 + i, 4 - i, 6 - 2 * i, 1, true) }
        }
        box(c - 3, 5, 6, 1, true)
        NSGraphicsContext.saveGraphicsState()
        let g = NSGraphicsContext(cgContext: small, flipped: false)
        g.shouldAntialias = false
        NSGraphicsContext.current = g
        (text as NSString).draw(at: CGPoint(x: 6, y: 8), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
        guard let image = small.makeImage() else { return }
        let W = CGFloat(w * 2), H = CGFloat(h * 2)
        let x = max(4, min(boundsSize.width - W - 4, anchor.x - W / 2)).rounded()
        let y = min(anchor.y, boundsSize.height - H - 4).rounded()
        ctx.saveGState()
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: x, y: y, width: W, height: H))
        ctx.restoreGState()
    }
}

final class DialogueManager {
    let bubble = SpeechBubble()
    private var cooldown = 20.0
    // Фразы, меняй на свои
    private let phrases = ["Hi there!", "How are you?", "I am right here.", "Time for a little break?", "Have a nice day!", "You are doing great.", "Drink some water!"]
    func say(_ s: String, duration: Double, force: Bool = false) {
        guard AppSettings.dialogueEnabled || force else { return }
        bubble.text = s; bubble.left = duration
    }
    func sayRandomAny(force: Bool = false) { say(phrases.randomElement()!, duration: 2.5, force: force) }
    func sayRandom(for emotion: TowelieEmotion) { sayRandomAny() }
    func update(dt: Double, emotion: TowelieEmotion, allowRandom: Bool) {
        bubble.left = max(0, bubble.left - dt)
        guard allowRandom else { return }
        cooldown -= dt
        if cooldown <= 0 { cooldown = .random(in: 25...50); sayRandomAny() }
    }
}
