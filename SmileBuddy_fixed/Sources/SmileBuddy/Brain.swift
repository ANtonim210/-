import AppKit

enum Wish { case goCorner, sit, sleep, look, approach, wave, dance, run, walk, hide, sulk }

// Характер: ленивый соня. Желания зависят от бодрости, скуки и внимания.
final class Brain {
    private let store = UserDefaults.standard
    var energy = 0.6, boredom = 0.2, lonely = 0.2, pause = 4.0
    private var annoy = 0.0, pet = 0.0, saveIn = 10.0, waiting = false, napping = false
    private var plan: [Wish] = []

    init() {
        if store.object(forKey: "energy") != nil {
            energy = store.double(forKey: "energy"); boredom = store.double(forKey: "boredom"); lonely = store.double(forKey: "lonely")
        }
    }
    private var night: Bool { let h = Calendar.current.component(.hour, from: Date()); return h >= 22 || h < 8 }
    private func clamp(_ x: Double) -> Double { max(0, min(1, x)) }

    // Вызывается каждый кадр, может вернуть реплику
    func update(dt: Double, asleep: Bool, hovering: Bool, dragging: Bool) -> String? {
        energy = clamp(energy + (asleep ? dt / 120 : -dt / 420))
        boredom = clamp(boredom + (asleep ? 0 : dt / 300))
        lonely = clamp(lonely + dt / 360)
        saveIn -= dt
        if saveIn <= 0 { saveIn = 10; store.set(energy, forKey: "energy"); store.set(boredom, forKey: "boredom"); store.set(lonely, forKey: "lonely") }
        annoy = max(0, annoy + (dragging ? dt / 5 : -dt / 40))
        if annoy > 1 { annoy = 0.2; plan = [.hide, .goCorner, .sulk]; return "Stop dragging me around!" }
        pet = hovering ? pet + dt : 0
        if pet > 1.5 { pet = -20; lonely = 0; boredom = clamp(boredom - 0.3); waiting = false; return "Mmm... that is nice." }
        return nil
    }

    // Вызывается, только когда он свободен
    func next(dt: Double) -> (Wish, String?)? {
        pause -= dt
        if pause > 0 { return nil }
        pause = .random(in: 3...7)
        if !plan.isEmpty { let w = plan.removeFirst(); return (w, w == .sleep ? "Zzz..." : nil) }
        if napping {
            if energy < 0.9 { pause = 0.2; return (.sleep, nil) }
            napping = false; return (.look, "Huh? Is it morning?")
        }
        if waiting { waiting = false; plan = [.sulk, .sleep]; napping = true; return (.goCorner, "Fine. I will just nap.") }
        if energy < (night ? 0.75 : 0.4) { plan = [.sit, .sleep]; napping = true; return (.goCorner, "*yawn* So sleepy...") }
        if lonely > 0.8 { lonely = 0.4; waiting = true; plan = [.wave]; return (.approach, "Hey... I miss you.") }
        if boredom > 0.75 { boredom = 0.1; energy = clamp(energy - 0.2); plan = [[Wish.dance, .run].randomElement()!, .sit]; return (.look, "Ugh, so bored.") }
        return ([Wish.sit, .sit, .sit, .look, .walk].randomElement()!, nil)
    }
}

extension App {
    func doWish(_ w: Wish, mouse: CGPoint, size: CGSize) {
        let corner = size.width - 130
        if activeCharacter == .towelie {
            towelie.setEmotion(w == .sulk ? .sad : .idle)
            func go(_ a: TowelieAction, x: CGFloat? = nil) {
                towelie.startAction(a, bounds: size, destination: x.map { CGPoint(x: $0, y: towelie.groundY) })
            }
            switch w {
            case .goCorner: go(.walking, x: corner)
            case .approach: go(.walking, x: mouse.x)
            case .walk: go(.walking)
            case .sit, .sulk: go(.sitting)
            case .sleep: go(.sleeping); towelie.actionDuration = 25
            case .look: go(.lookingAround)
            case .wave: go(.waving)
            case .dance: go(.dancing)
            case .run: go(.running)
            case .hide: go(.hiding)
            }
        } else {
            let low = towelie.groundY + 80
            afterWalk = nil
            switch w {
            case .goCorner: begin(.walk, destination: CGPoint(x: corner, y: low))
            case .approach: begin(.walk, destination: CGPoint(x: max(100, min(size.width - 100, mouse.x)), y: max(low, min(size.height - 100, mouse.y))))
            case .walk: start(.walk)
            case .sit, .sulk, .look: start(.idle); brain.pause = 8
            case .sleep: start(.sleep); left = 25
            case .wave: start(.sway)
            case .dance: start(.bounce)
            case .run: start(.run)
            case .hide: start(.peek)
            }
        }
    }
}
