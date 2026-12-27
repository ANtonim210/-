import Foundation

enum Act: Int { case idle, walk, run, bounce, sway, spin, moon, laugh, cry, roll, sleep, cool, peek, dizzy, throwRope, ski, wow }

func rgb(_ r: UInt32, _ g: UInt32, _ b: UInt32) -> UInt32 { r | g << 8 | b << 16 | 255 << 24 }
let ink = rgb(30,18,28), yellow = rgb(255,218,62), shade = rgb(242,176,45), light = rgb(255,240,140)
let white = rgb(255,255,255), red = rgb(150,52,62), pink = rgb(238,112,92), blue = rgb(100,170,245), violet = rgb(105,100,180)

struct Canvas {
    static let n = 64
    var px = [UInt32](repeating: 0, count: n * n)
    mutating func dot(_ x: Double, _ y: Double, _ c: UInt32) {
        let i = Int(x.rounded()), j = Int(y.rounded())
        if i >= 0 && j >= 0 && i < 64 && j < 64 { px[j * 64 + i] = c }
    }
    mutating func oval(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ c: UInt32, angle: Double = 0, low: UInt32? = nil) {
        let r = max(rx, ry) + 1, co = cos(angle), si = sin(angle)
        for y in Int(cy - r)...Int(cy + r) { for x in Int(cx - r)...Int(cx + r) {
            let dx = Double(x) - cx, dy = Double(y) - cy
            let u = (dx * co + dy * si) / rx, v = (-dx * si + dy * co) / ry
            if u * u + v * v <= 1 { dot(Double(x), Double(y), (low != nil && dy / ry > 0.5) ? low! : c) }
        }}
    }
    mutating func line(_ a: (Double, Double), _ b: (Double, Double), _ c: UInt32, _ w: Int = 2) {
        let steps = Int(max(abs(b.0 - a.0), abs(b.1 - a.1))) + 1
        for s in 0...steps {
            let t = Double(s) / Double(steps)
            for i in 0..<w { for j in 0..<w { dot(a.0 + (b.0 - a.0) * t + Double(i) - 0.5, a.1 + (b.1 - a.1) * t + Double(j) - 0.5, c) } }
        }
    }
}

struct Pose {
    var act = Act.idle
    var t = 0.0                       // время внутри действия
    var look = (0.0, 0.0)             // куда смотрит, -1...1
    var angle = 0.0
    var hand: (Double, Double)? = nil // направление к верёвке
    var entry = 1.0                    // плавный вход в новую позу
}

func draw(_ p: Pose) -> Canvas {
    var c = Canvas()
    let t = p.t, a = p.act
    var sx = 1.0, sy = 1.0, ox = 0.0, oy = 0.0, angle = p.angle, step = 0.0
    let breath = sin(t * 3) * 0.025
    sy += breath; sx -= breath
    switch a {
    case .idle:
        // Базовая поза — расслабленно лежит на боку, а не стоит столбиком.
        sx = 1.20; sy = 0.70; oy = 6; angle += 0.16
    case .walk, .moon, .run:
        step = sin(t * (a == .run ? 18 : 10))
        oy = -abs(step) * (a == .run ? 4 : 2)
        sy += abs(step) * 0.06 - 0.03; sx = 2 - sy
        angle += a == .run ? p.look.0 * 0.22 : step * 0.07
    case .bounce:
        let h = abs(sin(t * 6)); oy = -h * 12
        sy = h < 0.25 ? 0.75 + h : 1.08; sx = 2 - sy
    case .sway: ox = sin(t * 4) * 8; angle += sin(t * 4) * 0.35; step = sin(t * 8); oy = -abs(step) * 3
    case .spin: angle += t * 9; oy = -abs(sin(t * 3)) * 6
    case .laugh, .cry: oy = -abs(sin(t * 16)) * 3; angle += sin(t * 8) * 0.14; sy += sin(t * 16) * 0.05
    case .sleep: sx = 1.22 + sin(t * 2) * 0.025; sy = 0.66 - sin(t * 2) * 0.025; oy = 7; angle += 0.12
    case .wow: sy = 1.0 + max(0, 0.3 - t * 0.5); sx = 2 - sy; oy = -max(0, sin(min(t * 7, .pi))) * 8
    case .dizzy: angle += sin(t * 5) * 0.25
    case .throwRope: angle += -0.2 * sin(min(t * 6, .pi)); sy -= 0.1
    case .peek: oy = t < 0.5 ? t * 24 : 12 + sin(t * 3) * 1.5
    default: break
    }
    // Любое новое действие начинается из расслабленной позы и мягко собирается в нужную.
    let entry = min(1, max(0, p.entry))
    if a == .idle {
        // После любого действия персонаж не переключается в лежачую позу мгновенно —
        // постепенно приседает, вытягивается и укладывается на бок.
        sx = 1 + (sx - 1) * entry
        sy = 1 + (sy - 1) * entry
        oy *= entry
        angle *= entry
    } else {
        sx = 1.20 + (sx - 1.20) * entry
        sy = 0.70 + (sy - 0.70) * entry
        oy = 6 + (oy - 6) * entry
        angle = 0.16 + (angle - 0.16) * entry
    }
    let cx = 32 + ox, cy = 36 + oy + (1 - sy) * 17
    let co = cos(angle), si = sin(angle)
    func q(_ x: Double, _ y: Double) -> (Double, Double) {
        (cx + x * sx * co - y * sy * si, cy + x * sx * si + y * sy * co)
    }
    func ball(_ at: (Double, Double), _ r: Double) {
        c.oval(at.0, at.1, r + 1.6, r + 1.6, ink); c.oval(at.0, at.1, r, r, yellow, low: shade)
    }
    // ножки, тело, блик
    if a != .sleep && a != .peek && a != .idle {
        ball(q(-8 + step * 4, 16 - max(0, step) * 4), 3.5)
        ball(q(8 - step * 4, 16 - max(0, -step) * 4), 3.5)
    }
    c.oval(cx, cy, 18 * sx + 2, 17 * sy + 2, ink, angle: angle)
    c.oval(cx, cy, 18 * sx, 17 * sy, yellow, angle: angle, low: shade)
    let g = q(-9, -10); c.oval(g.0, g.1, 3, 2, light)
    // лицо
    let lx = p.look.0 * 3, ly = p.look.1 * 2
    let happy = [.bounce, .sway, .laugh, .cry, .ski, .roll, .spin].contains(a)
    let blink = t.truncatingRemainder(dividingBy: 3.7) > 3.55
    for side in [-1.0, 1.0] {
        let ex = side * 7 + lx, ey = -3 + ly
        if a == .sleep || (blink && !happy && a != .wow && a != .dizzy) {
            c.line(q(ex - 3, ey), q(ex, ey + 1), ink); c.line(q(ex, ey + 1), q(ex + 3, ey), ink)
        } else if happy {
            c.line(q(ex + side * 3, ey - 3), q(ex - side * 2, ey), ink)
            c.line(q(ex - side * 2, ey), q(ex + side * 3, ey + 3), ink)
        } else if a == .dizzy {
            let k = t * 10 * side
            for i in 0..<14 { let r = Double(i) * 0.3, w = k + Double(i) * 0.8
                let d = q(ex + cos(w) * r, ey + sin(w) * r); c.dot(d.0, d.1, ink) }
        } else {
            let e = q(ex, ey)
            if a == .wow { c.oval(e.0, e.1, 4.5, 5, ink); c.oval(e.0, e.1, 3, 3.5, white); c.oval(e.0, e.1, 1.5, 1.5, ink) }
            else { c.oval(e.0, e.1, 1.8, 3.2, ink, angle: angle) }
        }
        let b = q(side * 12 + lx, 3); c.oval(b.0, b.1, 2.5, 1.2, pink)
    }
    let m = q(lx, 6 + ly)
    if happy { let o = 3.5 + abs(sin(t * 14)) * 1.5
        c.oval(m.0, m.1, 6, o + 1, ink, angle: angle); c.oval(m.0, m.1, 4.5, o - 0.3, red, angle: angle)
        let tg = q(lx, 8 + ly); c.oval(tg.0, tg.1, 3, 1.5, pink) }
    else if a == .wow || (a == .sleep && sin(t * 2) > 0) { c.oval(m.0, m.1, 2.5, 3, ink); c.oval(m.0, m.1, 1, 1.5, red) }
    else { c.line(q(lx - 2, 6 + ly), q(lx, 7 + ly), ink, 1); c.line(q(lx, 7 + ly), q(lx + 2, 6 + ly), ink, 1) }
    if a == .cool {
        let drop = max(0, 1 - t * 2) * -18
        for side in [-1.0, 1.0] {
            for row in 0..<6 { c.line(q(side * 3 + lx, Double(row) - 6 + drop), q(side * 13 + lx, Double(row) - 6 + drop), ink) }
            c.line(q(side * 10 + lx, -5 + drop), q(side * 8 + lx, -3 + drop), white, 1)
        }
        c.line(q(-3 + lx, -5 + drop), q(3 + lx, -5 + drop), ink)
    }
    // ручки
    let wave = sin(t * 12)
    for side in [-1.0, 1.0] {
        var h = (side * 18.0, 7.0 + step * side * 3)
        if a == .idle { h = (side * 14, 10 + side * 1.5) }
        if a == .bounce || a == .sway { h = (side * 20, -4 + wave * side * 7) }
        if a == .laugh || a == .cry { h = (side * 11, 11 + wave * 2) }
        if a == .peek { h = (side * 17, -11 + sin(t * 6) * 1.2) }
        if a == .cool {
            let reach = max(0, 1 - abs(t - 0.48) / 0.38)
            h = (side * (16 - reach * 5), 7 - reach * 9)
        }
        if side > 0, let d = p.hand { ball((cx + d.0 * 20, cy + d.1 * 20), 4) }
        else { ball(q(h.0, h.1), 4) }
    }
    // эффекты
    let f = (t * 1.2).truncatingRemainder(dividingBy: 1)
    if a == .cry { for side in [-1.0, 1.0] { for k in 0..<3 {
        let v = (t * 2 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
        c.oval(cx + side * (12 + v * 14), cy - 5 - sin(v * .pi) * 8 + v * 14, 2.6, 3, blue) } } }
    if a == .sleep { for k in 0..<3 {
        let v = (t * 0.5 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
        let x = 42 + v * 14, y = 28 - v * 24, s = 2 + v * 3
        c.line((x, y), (x + s, y), violet); c.line((x + s, y), (x, y + s), violet); c.line((x, y + s), (x + s, y + s), violet) } }
    if a == .bounce || a == .sway || a == .moon { for k in 0..<2 {
        let x = 8 + Double(k) * 46 + sin(t * 4) * 3, y = 20 - f * 12
        c.oval(x, y, 2.5, 2, violet); c.line((x + 2, y), (x + 2, y - 8), violet); c.line((x + 2, y - 8), (x + 5, y - 5), violet) } }
    if a == .wow { c.line((54, 6), (52, 16), shade, 3); c.oval(52, 21, 2, 2, shade) }
    if a == .dizzy { for k in 0..<3 { let w = t * 5 + Double(k) * 2.1
        let x = 32 + cos(w) * 17, y = 12 + sin(w) * 4
        c.line((x - 2, y), (x + 2, y), shade); c.line((x, y - 2), (x, y + 2), shade) } }
    if (a == .run || a == .ski) && abs(p.look.0) > 0.2 { for k in 0..<4 {
        let v = (t * 3 + Double(k) / 4).truncatingRemainder(dividingBy: 1)
        c.oval(32 - p.look.0 * (18 + v * 12), 56 - v * 8 + Double(k), 2 - v, 2 - v, a == .ski ? blue : violet) } }
    return c
}
