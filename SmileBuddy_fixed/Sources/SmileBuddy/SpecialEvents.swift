import AppKit

enum SpecialEventKind: String, CaseIterable {
    case smokingIncident = "Smoking Incident"
    case angelResurrection = "Angel Resurrection"
    case discoEvent = "Disco Event"
    case alienAbduction = "Alien Abduction"
    case superTowel = "Super Towel"
    case rageExplosion = "Rage Explosion"
    case secretEvent = "Secret Events"
}

final class SpecialEventsManager {
    private(set) var activeEvent: SpecialEventKind? = nil
    let timeline = AnimationTimeline()
    let particles = ParticleSystem()
    var block = FallingObject()
    var shake = ScreenShake()

    var ufoVisible: Bool = false
    var ufoPos: CGPoint = .zero
    var ufoBeamAlpha: CGFloat = 0
    var discoAlpha: CGFloat = 0
    var flashAlpha: CGFloat = 0
    var characterHiddenByCloud: Bool = false
    private var lastSmokeTime: Double = 0
    private var lastDiscoTime: Double = 0
    private var didBlockImpact: Bool = false

    var isBusy: Bool { activeEvent != nil }

    func cancel(controller: TowelieAnimationController) {
        activeEvent = nil
        timeline.reset()
        block.reset()
        ufoVisible = false
        ufoBeamAlpha = 0
        discoAlpha = 0
        flashAlpha = 0
        characterHiddenByCloud = false
        controller.isLockedBySpecialEvent = false
        controller.pose.showCigarette = false
        controller.pose.armRaiseToMouth = 0
        controller.pose.isAngel = false
        controller.pose.wingVisibility = 0
        controller.pose.haloVisibility = 0
        controller.pose.showCape = false
        controller.pose.showBack = false
        controller.pose.climbProgress = 0
    }

    func trigger(_ kind: SpecialEventKind, controller: TowelieAnimationController, dialogue: DialogueManager, bounds: CGSize, onSound: (String) -> Void) {
        cancel(controller: controller)
        activeEvent = kind
        didBlockImpact = false
        lastSmokeTime = 0
        lastDiscoTime = 0
        controller.isLockedBySpecialEvent = (kind == .angelResurrection || kind == .alienAbduction || kind == .superTowel || kind == .secretEvent)

        switch kind {
        case .smokingIncident:
            timeline.start(duration: 13.5)
            controller.vel = .zero
            controller.pose.emotion = .idle
            dialogue.say("DUDE...", duration: 1.8)
            onSound("event")
        case .angelResurrection:
            timeline.start(duration: 6.5)
            controller.pose.isAngel = true
            controller.pose.wingVisibility = 1
            controller.pose.haloVisibility = 1
            dialogue.say("I HAVE RISEN.", duration: 2.6, force: true)
            onSound("event")
        case .discoEvent:
            timeline.start(duration: 7.0)
            controller.pose.emotion = .happy
            controller.startAction(.dancing, bounds: bounds)
            controller.actionDuration = 7.0
            dialogue.say("Oh, sweet.", duration: 2.2)
            onSound("event")
        case .alienAbduction:
            timeline.start(duration: 8.0)
            ufoVisible = true
            ufoPos = CGPoint(x: controller.pos.x, y: bounds.height + 60)
            controller.pose.emotion = .shocked
            dialogue.say("What happened?", duration: 2.2)
            onSound("event")
        case .superTowel:
            timeline.start(duration: 7.5)
            controller.pose.showCape = true
            controller.pose.emotion = .happy
            flashAlpha = 0.85
            dialogue.say("I HAVE RISEN.", duration: 2.2)
            onSound("event")
        case .rageExplosion:
            timeline.start(duration: 5.5)
            controller.pose.emotion = .angry
            dialogue.say("Seriously?", duration: 2.0)
            onSound("event")
        case .secretEvent:
            timeline.start(duration: 4.5)
            controller.pose.emotion = .confused
            dialogue.say("This is probably fine.", duration: 2.5, force: true)
            particles.spawnDisco(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 42))
            onSound("event")
        }
    }

    func update(dt: Double, controller: TowelieAnimationController, dialogue: DialogueManager, bounds: CGSize, onSound: (String) -> Void) {
        particles.update(dt: dt)
        shake.update(dt: dt)
        if flashAlpha > 0 { flashAlpha = max(0, flashAlpha - CGFloat(dt) * 1.8) }

        guard let event = activeEvent else { return }
        timeline.step(dt: dt)
        let t = timeline.elapsed

        switch event {
        case .smokingIncident:
            if t < 1.2 {
                controller.pose.showCigarette = true
                controller.pose.armRaiseToMouth = Easing.easeOutCubic(t / 1.2)
            } else if t < 3.6 {
                controller.pose.showCigarette = true
                controller.pose.armRaiseToMouth = 1.0
                controller.pose.emotion = .sleepy
                if t - lastSmokeTime > 0.25 {
                    lastSmokeTime = t
                    particles.spawnSmoke(at: CGPoint(x: controller.pos.x + 26, y: controller.pos.y + 62))
                }
            } else if t < 5.4 {
                if !block.isVisible {
                    block.spawn(centerX: controller.pos.x, startY: bounds.height - 60, landingY: controller.pos.y + 44, label: "SMOKING KILLS")
                }
                let hit = block.update(dt: dt)
                if hit && !didBlockImpact {
                    didBlockImpact = true
                    onSound("impact")
                    shake.trigger(intensity: 10, duration: 0.45)
                    particles.spawnDustCloud(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 36))
                    characterHiddenByCloud = true
                    controller.pose.showCigarette = false
                    controller.pose.armRaiseToMouth = 0
                }
            } else if t < 6.4 {
                block.opacity = 1
            } else if t < 9.5 {
                block.opacity = CGFloat(Easing.clamp(9.5 - t))
                characterHiddenByCloud = false
                controller.isLockedBySpecialEvent = true
                if !controller.pose.isAngel {
                    controller.pose.isAngel = true
                    controller.pose.wingVisibility = 1
                    controller.pose.haloVisibility = 1
                    dialogue.say("I HAVE RISEN.", duration: 2.5, force: true)
                }
                let p = timeline.progress(from: 6.4, to: 9.2)
                let rise = sin((1 - p) * .pi * 0.5) * 110
                controller.pos.y = controller.groundY + CGFloat(rise)
                controller.pose.wingFlap = sin(t * 10)
            } else if t < 11.4 {
                controller.pos.y = controller.groundY
                controller.pose.wingFlap = sin(t * 14) * (1 - timeline.progress(from: 9.5, to: 11.4))
                controller.pose.wingVisibility = 1 - timeline.progress(from: 10.2, to: 11.4)
            } else if t < 13.0 {
                if controller.pose.haloVisibility > 0.2 {
                    particles.spawnHaloDissolve(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 116))
                }
                controller.pose.haloVisibility = max(0, 1 - timeline.progress(from: 11.4, to: 12.6))
                controller.pose.wingVisibility = 0
            } else {
                cancel(controller: controller)
                controller.pose.emotion = .idle
                controller.startAction(.idle, bounds: bounds)
            }

        case .angelResurrection:
            let p = timeline.progress(from: 0, to: 3.0)
            controller.pos.y = controller.groundY + CGFloat(sin((1 - p) * .pi * 0.5) * 110)
            controller.pose.wingFlap = sin(t * 11)
            if Int(t * 60) % 9 == 0 { particles.spawnHaloDissolve(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 100)) }
            if t > 3.6 {
                let fade = timeline.progress(from: 3.6, to: 5.5)
                controller.pose.wingVisibility = 1 - fade
                controller.pose.haloVisibility = 1 - fade
                if fade > 0.3 && fade < 0.35 {
                    particles.spawnHaloDissolve(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 116))
                }
            }
            if !timeline.isRunning { cancel(controller: controller) }

        case .discoEvent:
            discoAlpha = CGFloat(0.28 + 0.14 * sin(t * 12))
            if t - lastDiscoTime > 0.2 {
                lastDiscoTime = t
                particles.spawnDisco(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 58))
            }
            if !timeline.isRunning {
                cancel(controller: controller)
                controller.startAction(.idle, bounds: bounds)
            }

        case .alienAbduction:
            let hoverY = min(bounds.height - 90, controller.groundY + 220)
            if t < 1.5 {
                let p = Easing.easeOutCubic(t / 1.5)
                ufoPos = CGPoint(x: controller.pos.x, y: (bounds.height + 60) + (hoverY - (bounds.height + 60)) * CGFloat(p))
            } else if t < 4.0 {
                ufoBeamAlpha = 0.45
                let p = Easing.easeInOut(timeline.progress(from: 1.5, to: 4.0))
                controller.pos.y = controller.groundY + (hoverY - 50 - controller.groundY) * CGFloat(p)
            } else if t < 5.2 {
                characterHiddenByCloud = true
                ufoBeamAlpha = 0.15
            } else if t < 7.0 {
                characterHiddenByCloud = false
                ufoBeamAlpha = 0.35
                let p = Easing.easeOutCubic(timeline.progress(from: 5.2, to: 7.0))
                controller.pos.y = (hoverY - 50) + (controller.groundY - (hoverY - 50)) * CGFloat(p)
            } else {
                ufoBeamAlpha = 0
                ufoPos.y += CGFloat(dt) * 260
            }
            if !timeline.isRunning {
                cancel(controller: controller)
                controller.pos.y = controller.groundY
                controller.pose.emotion = .confused
            }

        case .superTowel:
            controller.pose.capeFlutter += dt
            if Int(t * 60) % 9 == 0 { particles.spawnHaloDissolve(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 40)) }
            let p = timeline.progress(from: 0, to: 1)
            let hoverHeight = sin(p * .pi) * 140
            controller.pos.y = controller.groundY + CGFloat(hoverHeight)
            controller.pos.x += CGFloat(cos(p * .pi * 2) * 140 * dt)
            if !timeline.isRunning {
                cancel(controller: controller)
                controller.pos.y = controller.groundY
                controller.pose.emotion = .idle
            }

        case .rageExplosion:
            controller.pose.shakeX = sin(t * 60) * 4.5
            if t > 1.8 && t < 1.95 {
                flashAlpha = 0.85
                shake.trigger(intensity: 12, duration: 0.4)
                particles.spawnRage(at: CGPoint(x: controller.pos.x, y: controller.pos.y + 42))
                onSound("impact")
            }
            if !timeline.isRunning {
                cancel(controller: controller)
                controller.pose.emotion = .embarrassed
            }

        case .secretEvent:
            let p = timeline.progress(from: 0, to: 1)
            controller.pos.y = controller.groundY + CGFloat(abs(sin(p * .pi * 4)) * 36)
            if !timeline.isRunning {
                cancel(controller: controller)
                controller.pos.y = controller.groundY
            }
        }
    }

    func drawEffects(in ctx: CGContext, boundsSize: CGSize) {
        if discoAlpha > 0.01 {
            let colors: [NSColor] = [
                NSColor(calibratedRed: 1, green: 0.2, blue: 0.6, alpha: discoAlpha * 0.3),
                NSColor(calibratedRed: 0.2, green: 0.85, blue: 1, alpha: discoAlpha * 0.3)
            ]
            ctx.saveGState()
            ctx.setFillColor(colors[Int(timeline.elapsed * 4) % 2].cgColor)
            ctx.fill(CGRect(origin: .zero, size: boundsSize))
            ctx.restoreGState()
        }

        if activeEvent == .discoEvent { Props.disco(ctx, size: boundsSize, t: timeline.elapsed, duration: timeline.duration) }
        if ufoVisible { Props.ufo(ctx, at: ufoPos, beam: ufoBeamAlpha, t: timeline.elapsed) }

        block.draw(in: ctx)
        particles.draw(in: ctx)

        if flashAlpha > 0.01 {
            ctx.saveGState()
            ctx.setFillColor(NSColor.white.withAlphaComponent(flashAlpha).cgColor)
            ctx.fill(CGRect(origin: .zero, size: boundsSize))
            ctx.restoreGState()
        }
    }
}
