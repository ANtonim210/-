import Foundation

enum TowelieEmotion: String, CaseIterable {
    case idle = "Idle"
    case happy = "Happy"
    case sad = "Sad"
    case angry = "Angry"
    case sleepy = "Sleepy"
    case confused = "Confused"
    case surprised = "Surprised"
    case laughing = "Laughing"
    case embarrassed = "Embarrassed"
    case shocked = "Shocked"
}

enum TowelieAction: String, CaseIterable {
    case idle = "Idle"
    case walking = "Walking"
    case running = "Running"
    case jumping = "Jumping"
    case dancing = "Dancing"
    case falling = "Falling"
    case hiding = "Hiding"
    case waving = "Waving"
    case sleeping = "Sleeping"
    case lookingAround = "Looking Around"
    case sitting = "Sitting"
}

struct ToweliePose {
    var emotion: TowelieEmotion = .idle
    var action: TowelieAction = .idle
    var t: Double = 0

    // Взгляд и направление
    var lookX: Double = 0          // -1...1
    var lookY: Double = 0          // -1...1
    var facing: Double = 1.0       // 1.0 = вправо, -1.0 = влево

    // Корпус (единая физика управляет Y; bodyBob — только анимационный подпрыг при шаге/дыхании)
    var bodyBob: Double = 0        // + вверх, - вниз (в логических пикселях)
    var bodySwayX: Double = 0      // перенос веса вправо/влево
    var squashX: Double = 1.0
    var squashY: Double = 1.0
    var shakeX: Double = 0
    var sitAmount: Double = 0      // 0...1
    var hideAmount: Double = 0     // 0...1

    // Независимые конечности (walk cycle 5 фаз: Contact -> Down -> Passing -> Up -> Contact)
    // Смещения стоп относительно оси X и пола (footY >= 0, где 0 = контакт с поверхностью GroundY)
    var leftFootX: Double = -4
    var leftFootY: Double = 0
    var leftKneeBend: Double = 0   // 0...1
    var rightFootX: Double = 4
    var rightFootY: Double = 0
    var rightKneeBend: Double = 0  // 0...1

    // Противоположное движение рук относительно ног + overlapping action
    var leftArmX: Double = 0
    var leftArmY: Double = 0
    var rightArmX: Double = 0
    var rightArmY: Double = 0

    // Аксессуары и спецэффекты
    var showCigarette: Bool = false
    var armRaiseToMouth: Double = 0   // 0...1
    var isAngel: Bool = false
    var wingFlap: Double = 0          // -1...1
    var wingVisibility: Double = 0    // 0...1
    var haloVisibility: Double = 0    // 0...1
    var showCape: Bool = false
    var capeFlutter: Double = 0
    var showBack: Bool = false
    var climbProgress: Double = 0
}

struct PixelCanvas {
    let w: Int
    let h: Int
    var px: [UInt32]

    init(w: Int = 64, h: Int = 64) {
        self.w = w
        self.h = h
        self.px = [UInt32](repeating: 0, count: w * h)
    }

    mutating func dot(_ x: Int, _ y: Int, _ c: UInt32) {
        if x >= 0 && y >= 0 && x < w && y < h {
            px[y * w + x] = c
        }
    }

    mutating func rect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32) {
        guard rw > 0 && rh > 0 else { return }
        for yy in y..<(y + rh) {
            for xx in x..<(x + rw) {
                dot(xx, yy, c)
            }
        }
    }

    mutating func hline(_ x1: Int, _ x2: Int, _ y: Int, _ c: UInt32) {
        let a = min(x1, x2), b = max(x1, x2)
        for x in a...b { dot(x, y, c) }
    }
}

enum ToweliePalette {
    static let outline   = rgb(22, 26, 38)
    static let towelMain = rgb(138, 184, 232)   // фирменный небесно-голубой
    static let towelHi   = rgb(176, 212, 246)   // светлый блик ткани
    static let towelSh   = rgb(98, 144, 198)    // аккуратная тень
    static let stripe    = rgb(244, 247, 252)   // белые полосы полотенца
    static let stripeSh  = rgb(206, 218, 234)
    static let eyeWhite  = rgb(252, 252, 252)
    static let eyeTint   = rgb(244, 186, 186)   // лёгкий оттенок глаз в idle/sleepy
    static let pupil     = rgb(18, 18, 24)
    static let limbMain  = rgb(242, 246, 252)   // белые маленькие руки/ноги с контуром
    static let mouthDark = rgb(44, 34, 48)
    static let blush     = rgb(242, 134, 152)
    static let cigPaper  = rgb(250, 248, 242)
    static let cigFilter = rgb(214, 156, 82)
    static let cigTip    = rgb(246, 88, 36)
    static let haloGold  = rgb(255, 218, 56)
    static let haloLight = rgb(255, 246, 168)
    static let wingWhite = rgb(250, 252, 255)
    static let wingShade = rgb(212, 226, 244)
    static let capeRed   = rgb(210, 44, 52)
    static let capeDark  = rgb(148, 24, 32)
}

enum TowelieArt {
    /// Фиксированная линия пола в буфере 64x64 (y=0 сверху, y=63 снизу).
    /// Подошвы стоп при footY = 0 всегда стоят на groundLineY = 59.
    static let groundLineY: Int = 59

    static func draw(_ p: ToweliePose) -> PixelCanvas {
        var c = PixelCanvas(w: 64, h: 64)
        let bx = 32 + Int((p.bodySwayX + p.shakeX).rounded())
        let bodyW = max(18, Int((22.0 * p.squashX).rounded()))
        let bodyH = max(22, Int((34.0 * p.squashY).rounded()))
        let left = bx - bodyW / 2
        let right = left + bodyW - 1

        // Нижний край тела (оставляет 5 пикселей под ноги, опускается при sitAmount)
        let bodyBottom = (groundLineY - 5) - Int(p.bodyBob.rounded()) + Int((p.sitAmount * 4.0).rounded())
        let top = bodyBottom - bodyH + 1

        // Плащ (Super Towel) позади тела
        if p.showCape {
            let flutter = Int((sin(p.capeFlutter * 9) * 3).rounded())
            for row in 0..<(bodyH - 2) {
                let spread = row / 4 + flutter * row / max(1, bodyH)
                c.hline(left - 2 - spread, right + 2 + spread, top + 6 + row, ToweliePalette.capeRed)
                if row % 6 == 0 {
                    c.hline(left - 1 - spread, right + 1 + spread, top + 6 + row, ToweliePalette.capeDark)
                }
            }
        }

        // Ангельские крылья (позади тела)
        if p.isAngel && p.wingVisibility > 0.05 {
            let flapY = Int((p.wingFlap * 4).rounded())
            let span = max(4, Int((14.0 * p.wingVisibility).rounded()))
            c.rect(left - span, top + 9 + flapY, span, 7, ToweliePalette.outline)
            c.rect(left - span + 1, top + 10 + flapY, max(1, span - 1), 5, ToweliePalette.wingWhite)
            c.rect(left - span + 2, top + 15 + flapY, max(1, span - 3), 4, ToweliePalette.outline)
            c.rect(left - span + 3, top + 15 + flapY, max(1, span - 4), 3, ToweliePalette.wingShade)

            c.rect(right + 1, top + 9 + flapY, span, 7, ToweliePalette.outline)
            c.rect(right + 1, top + 10 + flapY, max(1, span - 1), 5, ToweliePalette.wingWhite)
            c.rect(right + 2, top + 15 + flapY, max(1, span - 3), 4, ToweliePalette.outline)
            c.rect(right + 2, top + 15 + flapY, max(1, span - 4), 3, ToweliePalette.wingShade)
        }

        // Ноги с коленями и контактом стоп на groundLineY (прячутся только при hiding)
        if p.hideAmount < 0.72 {
            let lFootX = bx + Int(p.leftFootX.rounded())
            let lFootBottom = groundLineY - Int(max(0, p.leftFootY).rounded())
            let rFootX = bx + Int(p.rightFootX.rounded())
            let rFootBottom = groundLineY - Int(max(0, p.rightFootY).rounded())

            // Голени / сгиб колена
            let lLegTop = bodyBottom
            let lKneeX = lFootX + Int((p.leftKneeBend * 2.0 * p.facing).rounded())
            if lFootBottom > lLegTop {
                c.rect(lKneeX - 1, lLegTop, 3, max(1, lFootBottom - lLegTop - 2), ToweliePalette.outline)
                c.dot(lKneeX, lLegTop + 1, ToweliePalette.limbMain)
            }
            let rLegTop = bodyBottom
            let rKneeX = rFootX + Int((p.rightKneeBend * 2.0 * p.facing).rounded())
            if rFootBottom > rLegTop {
                c.rect(rKneeX - 1, rLegTop, 3, max(1, rFootBottom - rLegTop - 2), ToweliePalette.outline)
                c.dot(rKneeX, rLegTop + 1, ToweliePalette.limbMain)
            }

            // Стопы (направлены по facing)
            let toeDir = p.facing >= 0 ? 1 : -1
            // Левая стопа
            let lDrawX = lFootX - 2 + (toeDir > 0 ? 0 : -1)
            c.rect(lDrawX, lFootBottom - 3, 6, 4, ToweliePalette.outline)
            c.rect(lDrawX + 1, lFootBottom - 2, 4, 2, ToweliePalette.limbMain)
            // Правая стопа
            let rDrawX = rFootX - 2 + (toeDir > 0 ? 0 : -1)
            c.rect(rDrawX, rFootBottom - 3, 6, 4, ToweliePalette.outline)
            c.rect(rDrawX + 1, rFootBottom - 2, 4, 2, ToweliePalette.limbMain)
        }

        // Прямоугольный силуэт полотенца с чётким 16-bit контуром
        c.rect(left - 1, top - 1, bodyW + 2, bodyH + 2, ToweliePalette.outline)
        c.rect(left, top, bodyW, bodyH, ToweliePalette.towelMain)

        // Внутренняя тень и блик ткани
        c.rect(left, top, 3, bodyH, ToweliePalette.towelHi)
        c.rect(right - 2, top, 3, bodyH, ToweliePalette.towelSh)
        c.rect(left, bodyBottom - 2, bodyW, 3, ToweliePalette.towelSh)

        // Фирменные двойные белые полосы сверху и снизу
        c.rect(left, top + 3, bodyW, 2, ToweliePalette.stripe)
        c.rect(left, top + 6, bodyW, 1, ToweliePalette.stripeSh)
        c.rect(left, bodyBottom - 5, bodyW, 2, ToweliePalette.stripe)
        c.rect(left, bodyBottom - 7, bodyW, 1, ToweliePalette.stripeSh)

        // Характерная пиксельная бахрома сверху и снизу
        for xx in stride(from: left + 1, to: right, by: 3) {
            c.dot(xx, top - 2, ToweliePalette.towelMain)
            c.dot(xx, bodyBottom + 1, ToweliePalette.towelSh)
        }

        // Глаза / спина Towelie: при виде со спины рисуем спинку полотенца, иначе глаза с постоянным белым бликом
        let eyeY = top + max(9, bodyH / 3)
        let leftEyeX = bx - 6
        let rightEyeX = bx
        let eyeW = 6
        let eyeH = (p.emotion == .surprised || p.emotion == .shocked) ? 8 : 7

        if p.showBack {
            // Текстура спины полотенца: вертикальные складки и шов
            c.rect(bx - 6, top + 8, 12, max(8, bodyH - 15), ToweliePalette.towelSh)
            c.hline(left + 2, right - 2, top + bodyH / 2, ToweliePalette.towelHi)
        } else {
            let lookOffX = Int((p.lookX * 1.6).rounded())
            let lookOffY = Int((p.lookY * 1.0).rounded())
            let isSleepyTint = (p.emotion == .sleepy || p.emotion == .idle || p.emotion == .confused)
            let eyeBg = isSleepyTint ? ToweliePalette.eyeTint : ToweliePalette.eyeWhite

            for ex in [leftEyeX, rightEyeX] {
                c.rect(ex, eyeY, eyeW, eyeH, ToweliePalette.outline)
                c.rect(ex + 1, eyeY + 1, eyeW - 2, eyeH - 2, eyeBg)

                if p.emotion == .sleepy || p.action == .sleeping {
                    c.rect(ex + 1, eyeY + 1, eyeW - 2, 3, ToweliePalette.towelSh)
                    c.hline(ex + 1, ex + eyeW - 2, eyeY + 4, ToweliePalette.outline)
                } else if p.emotion == .idle || p.emotion == .sad || p.emotion == .confused {
                    c.rect(ex + 1, eyeY + 1, eyeW - 2, 2, ToweliePalette.towelSh)
                    c.hline(ex + 1, ex + eyeW - 2, eyeY + 2, ToweliePalette.outline)
                } else if p.emotion == .angry {
                    c.rect(ex + 1, eyeY + 1, eyeW - 2, 2, ToweliePalette.towelSh)
                    let slant = (ex == leftEyeX) ? 1 : 0
                    c.hline(ex + 1, ex + eyeW - 2, eyeY + 2 + slant, ToweliePalette.outline)
                }

                if p.action != .sleeping {
                    let px = max(ex + 1, min(ex + eyeW - 3, ex + 2 + lookOffX))
                    let py = max(eyeY + 2, min(eyeY + eyeH - 3, eyeY + 3 + lookOffY))
                    c.rect(px, py, 2, 2, ToweliePalette.pupil)
                    // Постоянный белый блик глаза (никогда не пропадает)
                    c.dot(px, py, ToweliePalette.eyeWhite)
                }
            }
        }

        if p.emotion == .embarrassed || p.emotion == .happy {
            c.rect(leftEyeX - 2, eyeY + eyeH, 3, 2, ToweliePalette.blush)
            c.rect(rightEyeX + eyeW - 1, eyeY + eyeH, 3, 2, ToweliePalette.blush)
        }

        // Рот (скрыт при виде со спины)
        let my = eyeY + eyeH + 3
        if !p.showBack {
            switch p.emotion {
            case .happy, .laughing:
                c.hline(bx - 3, bx + 2, my, ToweliePalette.mouthDark)
                c.dot(bx - 4, my - 1, ToweliePalette.mouthDark)
                c.dot(bx + 3, my - 1, ToweliePalette.mouthDark)
                if p.emotion == .laughing {
                    c.rect(bx - 2, my + 1, 4, 2, ToweliePalette.mouthDark)
                }
            case .sad:
                c.hline(bx - 2, bx + 1, my, ToweliePalette.mouthDark)
                c.dot(bx - 3, my + 1, ToweliePalette.mouthDark)
                c.dot(bx + 2, my + 1, ToweliePalette.mouthDark)
            case .angry:
                c.hline(bx - 3, bx + 2, my + 1, ToweliePalette.mouthDark)
                c.rect(bx - 2, my, 4, 1, ToweliePalette.mouthDark)
            case .surprised, .shocked:
                c.rect(bx - 2, my - 1, 4, 4, ToweliePalette.mouthDark)
            case .confused:
                c.hline(bx - 3, bx, my, ToweliePalette.mouthDark)
                c.hline(bx + 1, bx + 3, my - 1, ToweliePalette.mouthDark)
            default:
                c.hline(bx - 3, bx + 2, my, ToweliePalette.mouthDark)
            }
        }

        // Маленькие ручки с независимым махом (противоположно ногам)
        let armYBase = top + bodyH / 2
        let sadDrop = (p.emotion == .sad) ? 4 : 0

        let lArmX = left - 5 + Int(p.leftArmX.rounded())
        let lArmY = armYBase + Int(p.leftArmY.rounded()) + sadDrop
        c.rect(lArmX, lArmY, 5, 5, ToweliePalette.outline)
        c.rect(lArmX + 1, lArmY + 1, 3, 3, ToweliePalette.limbMain)

        var rArmX = right + 1 + Int(p.rightArmX.rounded())
        var rArmY = armYBase + Int(p.rightArmY.rounded()) + sadDrop
        if p.armRaiseToMouth > 0.05 {
            rArmX = right + 1 - Int((p.armRaiseToMouth * 10.0).rounded())
            rArmY = armYBase - Int((p.armRaiseToMouth * Double(armYBase - my)).rounded())
        }
        c.rect(rArmX, rArmY, 5, 5, ToweliePalette.outline)
        c.rect(rArmX + 1, rArmY + 1, 3, 3, ToweliePalette.limbMain)

        // Сигарета (Smoking Incident)
        if p.showCigarette {
            let cx = rArmX + 4
            let cy = rArmY + 2
            c.rect(cx, cy, 2, 2, ToweliePalette.cigFilter)
            c.rect(cx + 2, cy, 5, 2, ToweliePalette.cigPaper)
            c.rect(cx + 7, cy, 2, 2, ToweliePalette.cigTip)
        }

        // Золотой нимб (ангельская форма)
        if p.isAngel && p.haloVisibility > 0.05 {
            let hy = top - 7 + Int((sin(p.t * 4) * 1.2).rounded())
            c.rect(bx - 8, hy, 16, 4, ToweliePalette.outline)
            c.rect(bx - 7, hy + 1, 14, 2, ToweliePalette.haloGold)
            c.hline(bx - 5, bx + 4, hy + 1, ToweliePalette.haloLight)
        }

        return c
    }
}
