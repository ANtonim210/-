import AppKit

// Пиксельные предметы для спецсобытий
enum Props {
    static let ink = rgb(20, 20, 32)

    static func sprite(_ ctx: CGContext, _ w: Int, _ h: Int, center: CGPoint, color: (Int, Int) -> UInt32?) {
        var px = [UInt32](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { if let c = color(x, y) { px[y * w + x] = c } } }
        let data = Data(bytes: &px, count: px.count * 4)
        guard let provider = CGDataProvider(data: data as CFData), let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return }
        ctx.saveGState(); ctx.interpolationQuality = .none
        ctx.draw(img, in: CGRect(x: (center.x - CGFloat(w)).rounded(), y: (center.y - CGFloat(h)).rounded(), width: CGFloat(w * 2), height: CGFloat(h * 2)))
        ctx.restoreGState()
    }

    static func ufo(_ ctx: CGContext, at p: CGPoint, beam: CGFloat, t: Double, ground: CGFloat = 0) {
        if beam > 0.01 {
            // Луч из полосок, бегущих вверх
            let height = max(1, p.y - ground)
            var y = ground, i = 0
            while y < p.y - 8 {
                let half = ((18 + 56 * (p.y - y) / height) / 4).rounded() * 4
                let wave = (i + 1000 - Int(t * 12)) % 4 == 0
                ctx.setFillColor(NSColor(red: 0.55, green: 1, blue: 0.75, alpha: beam * (wave ? 1 : 0.55)).cgColor)
                ctx.fill(CGRect(x: p.x - half, y: y, width: half * 2, height: 6))
                ctx.setFillColor(NSColor(white: 1, alpha: beam).cgColor)
                ctx.fill(CGRect(x: p.x - half, y: y, width: 4, height: 6))
                ctx.fill(CGRect(x: p.x + half - 4, y: y, width: 4, height: 6))
                y += 6; i += 1
            }
        }
        sprite(ctx, 72, 40, center: p) { x, y in
            let dx = Double(x) - 35.5
            func oval(_ cy: Double, _ rx: Double, _ ry: Double) -> Double { let v = (Double(y) - cy) / ry; return dx * dx / (rx * rx) + v * v }
            let body = oval(24, 35, 9)
            if body <= 1 {
                if body > 0.86 { return ink }
                // мигающие огни
                let lx = (x + 2) % 11
                if y >= 23 && y <= 26 && lx < 4 && x > 5 && x < 66 {
                    let on = ((x + 2) / 11 + Int(t * 6)) % 3
                    return on == 0 ? rgb(255, 230, 80) : on == 1 ? rgb(255, 90, 150) : rgb(90, 220, 255)
                }
                if y < 20 { return rgb(215, 225, 240) }
                if y < 28 { return rgb(150, 165, 195) }
                return rgb(92, 102, 135)
            }
            let dome = oval(18, 16, 15)
            if dome <= 1 && y < 19 {
                if dome > 0.8 { return ink }
                if dx < -5 && dx > -10 && y > 6 && y < 14 { return rgb(255, 255, 255) }
                return dx > 6 ? rgb(60, 160, 200) : rgb(120, 220, 245)
            }
            if y >= 32 && y < 36 && abs(dx) < 10 { return y == 35 ? ink : rgb(170, 255, 200) }
            return nil
        }
    }

    static func disco(_ ctx: CGContext, size: CGSize, t: Double, duration: Double) {
        // цветные зайчики по экрану
        let colors: [NSColor] = [.systemPink, .systemTeal, .systemYellow, .systemPurple, .systemGreen]
        for i in 0..<28 {
            let k = Double(i)
            let x = (sin(k * 7.3 + t * 0.7) * 0.48 + 0.5) * Double(size.width)
            let y = (sin(k * 3.1 + t * 0.9) * 0.45 + 0.5) * Double(size.height)
            ctx.setFillColor(colors[i % 5].withAlphaComponent(0.55).cgColor)
            ctx.fill(CGRect(x: x.rounded(), y: y.rounded() + 6, width: 12, height: 24))
            ctx.fill(CGRect(x: x.rounded() - 6, y: y.rounded() + 12, width: 24, height: 12))
        }
        // шар плавно опускается и уезжает обратно
        let k = Easing.easeInOut(min(t, duration - t) / 0.9)
        let c = CGPoint(x: (size.width / 2).rounded(), y: size.height + 80 - CGFloat(k) * 180)
        var y = c.y + 60
        while y < size.height + 8 {
            ctx.setFillColor(NSColor(white: 0.75, alpha: 1).cgColor); ctx.fill(CGRect(x: c.x - 3, y: y, width: 6, height: 6))
            y += 10
        }
        sprite(ctx, 64, 64, center: c) { x, y in
            let u = (Double(x) - 31.5) / 31, v = (Double(y) - 31.5) / 31, r = u * u + v * v
            if r > 1 { return nil }
            if r > 0.9 { return ink }
            let lat = asin(v), lon = asin(max(-1, min(1, u / max(0.05, cos(lat))))) + t * 1.2
            let a = lon * 5.5, b = lat * 6.5
            if a - floor(a) < 0.16 || b - floor(b) < 0.18 { return rgb(70, 76, 105) }
            let n = abs(Int(floor(a)) * 31 + Int(floor(b)) * 17)
            if (n + Int(t * 5)) % 13 == 0 { return n % 2 == 0 ? rgb(255, 255, 255) : rgb(255, 150, 220) }
            let light = max(0, min(1, 0.65 - u * 0.3 - v * 0.35)) + Double(n % 4) * 0.07
            let g = min(255, Int(90 + light * 140))
            return rgb(UInt32(g - 15), UInt32(g), UInt32(min(255, g + 25)))
        }
    }
}
