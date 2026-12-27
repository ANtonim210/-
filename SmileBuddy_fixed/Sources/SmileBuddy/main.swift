import AppKit

final class SoundFX {
    static func play(_ name: String) {
        guard AppSettings.soundEnabled else { return }
        switch name {
        case "step": break
        case "jump": NSSound(named: NSSound.Name("Pop"))?.play()
        case "land": NSSound(named: NSSound.Name("Tink"))?.play()
        case "impact": NSSound(named: NSSound.Name("Basso"))?.play()
        case "event": NSSound(named: NSSound.Name("Glass"))?.play()
        default: break
        }
    }
}

final class MascotView: NSView {
    weak var buddy: App?
    private var tracking: NSTrackingArea?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let buddy, buddy.containsInteractivePoint(point) else { return nil }
        return self
    }

    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if buddy?.containsInteractivePoint(point) == true { buddy?.cursorTouched() }
    }
    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if buddy?.containsInteractivePoint(point) == true { buddy?.cursorHovered(at: point) }
        else { buddy?.cursorLeft() }
    }
    override func mouseExited(with event: NSEvent) { buddy?.cursorLeft() }
    override func mouseDown(with event: NSEvent) { buddy?.grabMascot(at: convert(event.locationInWindow, from: nil)) }
    override func mouseDragged(with event: NSEvent) { buddy?.dragMascot(to: convert(event.locationInWindow, from: nil)) }
    override func mouseUp(with event: NSEvent) { buddy?.releaseMascot() }

    override func draw(_ dirtyRect: NSRect) {
        guard let buddy, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        if buddy.activeCharacter == .towelie {
            buddy.specialEvents.drawEffects(in: ctx, boundsSize: bounds.size)
            let bubbleAnchor = CGPoint(x: buddy.towelie.pos.x, y: buddy.towelie.pos.y + 56 * buddy.towelieScale)
            buddy.dialogue.bubble.draw(in: ctx, anchor: bubbleAnchor, boundsSize: bounds.size)
        }
    }
}

final class App: NSObject, NSApplicationDelegate {
    var window: NSWindow!, status: NSStatusItem!
    let body = CALayer(), rope = CAShapeLayer()
    weak var mascotView: MascotView?

    var activeCharacter: ActiveCharacter = .towelie
    var switchAnim: Double = 1.0

    // --- SmileBuddy state (100% preserved) ---
    var pos = CGPoint(x: 300, y: 200), vel = CGVector.zero, target = CGPoint.zero
    var pose = Pose(), left = 2.0, lastMouse = NSPoint.zero, still = 0.0
    var afterWalk: Act? = nil
    var transitionFrom: [UInt32]? = nil
    var transitionElapsed = 0.24
    var pointerInside = false
    var dragging = false
    var dragOffset = CGPoint.zero
    var dragTarget = CGPoint.zero
    let S: CGFloat = 2.4
    private let safeInset: CGFloat = 86
    private let bottomWindowPadding: CGFloat = 96
    private var peekStartY: CGFloat = 0

    // --- Towelie V2 state ---
    let towelie = TowelieAnimationController()
    let dialogue = DialogueManager()
    let specialEvents = SpecialEventsManager()
    let brain = Brain()
    var towelieScale: CGFloat { CGFloat(2.4 * AppSettings.animationScale) }
    private var randomEventCooldown: Double = 36

    var currentCenter: CGPoint {
        if activeCharacter == .smileBuddy { return pos }
        return CGPoint(x: towelie.pos.x, y: towelie.pos.y + 28 * towelieScale)
    }

    var mascotHitRect: CGRect {
        let c = currentCenter
        let half = (activeCharacter == .smileBuddy ? 38 * S : 36 * towelieScale)
        return CGRect(x: c.x - half, y: c.y - half, width: half * 2, height: half * 2)
    }

    func containsInteractivePoint(_ point: NSPoint) -> Bool {
        if mascotHitRect.contains(point) { return true }
        if activeCharacter == .smileBuddy, let h = pose.hand {
            let handPt = CGPoint(x: pos.x + CGFloat(h.0) * 20 * S, y: pos.y - CGFloat(h.1) * 20 * S)
            if hypot(point.x - handPt.x, point.y - handPt.y) <= 28 { return true }
        }
        return false
    }

    private func syncClickThrough() {
        guard let window else { return }
        let m = NSEvent.mouseLocation
        let local = CGPoint(x: m.x - window.frame.minX, y: m.y - window.frame.minY)
        let overBuddy = dragging || containsInteractivePoint(local)
        let shouldIgnore = !overBuddy
        if window.ignoresMouseEvents != shouldIgnore {
            window.ignoresMouseEvents = shouldIgnore
        }
    }

    private func computeWindowFrameAndGround() -> (frame: NSRect, groundY: CGFloat) {
        let screen = NSScreen.main ?? NSScreen.screens.first!
        let visible = screen.visibleFrame
        // Расширяем окно снизу для полного запаса отрисовки ног, падений и эффектов
        let extraBottom = min(bottomWindowPadding, max(0, visible.minY - screen.frame.minY))
        let winFrame = NSRect(
            x: visible.minX,
            y: visible.minY - extraBottom,
            width: visible.width,
            height: visible.height + extraBottom
        )
        // GroundY внутри координат окна = точно верхняя граница видимой рабочей области (над Dock!)
        let groundY = (visible.minY - winFrame.minY) + 4.0
        return (winFrame, groundY)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let layout = computeWindowFrameAndGround()
        window = NSWindow(contentRect: layout.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.acceptsMouseMovedEvents = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let view = MascotView(frame: NSRect(origin: .zero, size: layout.frame.size))
        view.wantsLayer = true
        view.buddy = self
        mascotView = view
        window.contentView = view

        rope.strokeColor = NSColor(red: 0.72, green: 0.48, blue: 0.22, alpha: 1).cgColor
        rope.fillColor = nil
        rope.lineWidth = 4
        rope.lineCap = .round
        body.bounds = CGRect(x: 0, y: 0, width: 64 * S, height: 64 * S)
        body.anchorPoint = CGPoint(x: 0.5, y: 28.0 / 64)
        body.magnificationFilter = .nearest
        body.masksToBounds = false
        view.layer!.masksToBounds = false
        view.layer!.addSublayer(rope)
        view.layer!.addSublayer(body)

        pos = CGPoint(x: layout.frame.width * 0.55, y: layout.groundY + 120)
        towelie.groundY = layout.groundY
        towelie.pos = CGPoint(x: layout.frame.width * 0.55, y: layout.groundY)
        applyCharacterAnchor()
        clampPosition()
        window.orderFrontRegardless()

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        rebuildMenu()
        RunLoop.main.add(Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }, forMode: .common)
    }

    private func applyCharacterAnchor() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if activeCharacter == .smileBuddy {
            body.anchorPoint = CGPoint(x: 0.5, y: 28.0 / 64.0)
        } else {
            // В TowelieArt подошвы стоят на y=59 (из 64 сверху вниз => 4.0 / 64.0 от нижнего края слоя)
            body.anchorPoint = CGPoint(x: 0.5, y: 4.0 / 64.0)
        }
        CATransaction.commit()
    }

    private func rebuildMenu() {
        status.button?.title = (activeCharacter == .towelie) ? "🧻" : "😆"
        let menu = NSMenu()

        let charItem = NSMenuItem(title: "Characters", action: nil, keyEquivalent: "")
        let charMenu = NSMenu()
        for ch in ActiveCharacter.allCases {
            let i = NSMenuItem(title: ch.rawValue, action: #selector(selectCharacter(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = ch.rawValue
            i.state = (ch == activeCharacter) ? .on : .off
            charMenu.addItem(i)
        }
        charItem.submenu = charMenu
        menu.addItem(charItem)
        menu.addItem(.separator())

        if activeCharacter == .smileBuddy {
            let items: [(String, Act)] = [
                ("Лыжи на верёвке", .throwRope), ("Прыжки", .bounce), ("Качание", .sway), ("Волчок", .spin),
                ("Лунная походка", .moon), ("Смех", .laugh), ("Смех до слёз", .cry), ("Кувырок", .roll), ("Бег", .run),
                ("Очки", .cool), ("Прятки", .peek), ("Спать", .sleep)
            ]
            for (name, act) in items {
                let i = NSMenuItem(title: name, action: #selector(pickSmileBuddyAct(_:)), keyEquivalent: "")
                i.target = self
                i.tag = act.rawValue
                menu.addItem(i)
            }
        } else {
            let emoItem = NSMenuItem(title: "Emotions", action: nil, keyEquivalent: "")
            let emoMenu = NSMenu()
            for em in TowelieEmotion.allCases {
                let i = NSMenuItem(title: em.rawValue, action: #selector(pickTowelieEmotion(_:)), keyEquivalent: "")
                i.target = self
                i.representedObject = em.rawValue
                emoMenu.addItem(i)
            }
            emoItem.submenu = emoMenu
            menu.addItem(emoItem)

            let actItem = NSMenuItem(title: "Actions", action: nil, keyEquivalent: "")
            let actMenu = NSMenu()
            for act in TowelieAction.allCases {
                let i = NSMenuItem(title: act.rawValue, action: #selector(pickTowelieAction(_:)), keyEquivalent: "")
                i.target = self
                i.representedObject = act.rawValue
                actMenu.addItem(i)
            }
            actItem.submenu = actMenu
            menu.addItem(actItem)

            let evItem = NSMenuItem(title: "Special Events", action: nil, keyEquivalent: "")
            let evMenu = NSMenu()
            for ev in SpecialEventKind.allCases {
                let i = NSMenuItem(title: ev.rawValue, action: #selector(pickSpecialEvent(_:)), keyEquivalent: "")
                i.target = self
                i.representedObject = ev.rawValue
                evMenu.addItem(i)
            }
            evItem.submenu = evMenu
            menu.addItem(evItem)

            let dlgItem = NSMenuItem(title: "Dialogue", action: nil, keyEquivalent: "")
            let dlgMenu = NSMenu()
            let randPhrase = NSMenuItem(title: "Random Phrase", action: #selector(sayRandomPhrase), keyEquivalent: "")
            randPhrase.target = self
            dlgMenu.addItem(randPhrase)
            let toggleDlg = NSMenuItem(title: "Dialogue On/Off", action: #selector(toggleDialogue), keyEquivalent: "")
            toggleDlg.target = self
            toggleDlg.state = AppSettings.dialogueEnabled ? .on : .off
            dlgMenu.addItem(toggleDlg)
            dlgItem.submenu = dlgMenu
            menu.addItem(dlgItem)
        }

        let setItem = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        let setMenu = NSMenu()
        let toggleRand = NSMenuItem(title: "Random Events On/Off", action: #selector(toggleRandomEvents), keyEquivalent: "")
        toggleRand.target = self; toggleRand.state = AppSettings.randomEventsEnabled ? .on : .off
        setMenu.addItem(toggleRand)

        let toggleSound = NSMenuItem(title: "Sound On/Off", action: #selector(toggleSound), keyEquivalent: "")
        toggleSound.target = self; toggleSound.state = AppSettings.soundEnabled ? .on : .off
        setMenu.addItem(toggleSound)

        let sizeMenuItem = NSMenuItem(title: "Animation Size", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for (title, val) in [("Small (0.8×)", 0.8), ("Normal (1.0×)", 1.0), ("Large (1.25×)", 1.25)] {
            let i = NSMenuItem(title: title, action: #selector(setAnimSize(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = val
            i.state = abs(AppSettings.animationScale - val) < 0.01 ? .on : .off
            sizeMenu.addItem(i)
        }
        sizeMenuItem.submenu = sizeMenu
        setMenu.addItem(sizeMenuItem)

        let speedMenuItem = NSMenuItem(title: "Animation Speed", action: nil, keyEquivalent: "")
        let speedMenu = NSMenu()
        for (title, val) in [("Slow (0.7×)", 0.7), ("Normal (1.0×)", 1.0), ("Fast (1.4×)", 1.4)] {
            let i = NSMenuItem(title: title, action: #selector(setAnimSpeed(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = val
            i.state = abs(AppSettings.animationSpeed - val) < 0.01 ? .on : .off
            speedMenu.addItem(i)
        }
        speedMenuItem.submenu = speedMenu
        setMenu.addItem(speedMenuItem)

        setItem.submenu = setMenu
        menu.addItem(.separator())
        menu.addItem(setItem)

        let hide = NSMenuItem(title: "Спрятать / показать", action: #selector(toggleVisibility), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        menu.addItem(NSMenuItem(title: "Выйти", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        status.menu = menu
    }

    @objc func selectCharacter(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let ch = ActiveCharacter(rawValue: raw) else { return }
        specialEvents.cancel(controller: towelie)
        dialogue.bubble.hide()
        activeCharacter = ch
        switchAnim = 0
        applyCharacterAnchor()
        rebuildMenu()
    }

    @objc func pickSmileBuddyAct(_ i: NSMenuItem) { start(Act(rawValue: i.tag)!) }

    @objc func pickTowelieEmotion(_ i: NSMenuItem) {
        guard let raw = i.representedObject as? String, let em = TowelieEmotion(rawValue: raw) else { return }
        towelie.setEmotion(em)
        dialogue.sayRandom(for: em)
    }

    @objc func pickTowelieAction(_ i: NSMenuItem) {
        guard let raw = i.representedObject as? String, let act = TowelieAction(rawValue: raw) else { return }
        specialEvents.cancel(controller: towelie)
        towelie.startAction(act, bounds: window.frame.size)
    }

    @objc func pickSpecialEvent(_ i: NSMenuItem) {
        guard let raw = i.representedObject as? String, let ev = SpecialEventKind(rawValue: raw) else { return }
        specialEvents.trigger(ev, controller: towelie, dialogue: dialogue, bounds: window.frame.size) { SoundFX.play($0) }
    }

    @objc func sayRandomPhrase() { dialogue.sayRandomAny(force: true) }
    @objc func toggleDialogue() { AppSettings.dialogueEnabled.toggle(); if !AppSettings.dialogueEnabled { dialogue.bubble.hide() }; rebuildMenu() }
    @objc func toggleRandomEvents() { AppSettings.randomEventsEnabled.toggle(); rebuildMenu() }
    @objc func toggleSound() { AppSettings.soundEnabled.toggle(); rebuildMenu() }
    @objc func setAnimSize(_ i: NSMenuItem) { if let v = i.representedObject as? Double { AppSettings.animationScale = v; rebuildMenu() } }
    @objc func setAnimSpeed(_ i: NSMenuItem) { if let v = i.representedObject as? Double { AppSettings.animationSpeed = v; rebuildMenu() } }
    @objc func toggleVisibility() { window.isVisible ? window.orderOut(nil) : window.orderFrontRegardless() }

    // --- SmileBuddy methods (100% preserved) ---
    func start(_ a: Act) {
        if a != .peek { afterWalk = nil }
        if a == .peek {
            let size = window.frame.size
            let edgeX = min(max(pos.x, safeInset + 8), size.width - safeInset - 8)
            let edgeY = towelie.groundY + safeInset
            afterWalk = .peek
            begin(.walk, destination: CGPoint(x: edgeX, y: edgeY))
            return
        }
        begin(a)
    }

    func begin(_ a: Act, destination: CGPoint? = nil) {
        transitionFrom = draw(pose).px
        transitionElapsed = 0
        pose = Pose(); pose.act = a; pose.entry = 0
        let size = window.frame.size
        let inset = safeInset + 8
        target = destination ?? CGPoint(x: .random(in: inset...max(inset, size.width - inset)), y: .random(in: max(towelie.groundY + 50, inset)...max(inset, size.height - inset)))
        switch a {
        case .walk, .run, .moon:
            let d = hypot(target.x - pos.x, target.y - pos.y)
            let v: CGFloat = a == .run ? 260 : 82
            left = max(0.7, Double(d / v) + 0.35)
        case .throwRope: left = 0.85
        case .ski: left = 12; vel = .zero
        case .sleep: left = 20
        case .peek: left = 3.2; peekStartY = pos.y
        case .roll: left = 2.2; vel = CGVector(dx: pos.x > size.width / 2 ? -210 : 210, dy: 0)
        case .wow: left = 1.1
        case .idle: left = .random(in: 8...14)
        default: left = .random(in: 6...9)
        }
    }

    func cursorTouched() {
        guard !pointerInside else { return }
        pointerInside = true
        if activeCharacter == .smileBuddy {
            if !dragging && (pose.act == .idle || pose.act == .walk) { start(.wow) }
        } else {
            if !dragging && towelie.pose.action == .sleeping { towelie.setEmotion(.surprised) }
        }
    }

    func cursorHovered(at point: CGPoint) {
        if !pointerInside { cursorTouched() }
        if activeCharacter == .smileBuddy && pose.act == .wow {
            pose.look = (Double((point.x - pos.x) / 100), Double((pos.y - point.y) / 100))
        }
    }

    func cursorLeft() { pointerInside = false }

    func grabMascot(at point: CGPoint) {
        dragging = true
        let anchor = (activeCharacter == .smileBuddy) ? pos : towelie.pos
        dragOffset = CGPoint(x: anchor.x - point.x, y: anchor.y - point.y)
        dragTarget = anchor
        if activeCharacter == .smileBuddy {
            pose.look = (0, -0.5)
            begin(.wow)
            left = 30
        } else {
            specialEvents.cancel(controller: towelie)
            towelie.setEmotion(.surprised)
        }
    }

    func dragMascot(to point: CGPoint) {
        guard dragging else { return }
        dragTarget = CGPoint(x: point.x + dragOffset.x, y: point.y + dragOffset.y)
    }

    func releaseMascot() {
        guard dragging else { return }
        dragging = false
        if activeCharacter == .smileBuddy {
            begin(.laugh)
            left = 1.8
        } else {
            towelie.setEmotion(.happy)
            // Если отпустили в воздухе — плавно падает на GroundY, никаких телепортаций
            if towelie.pos.y > towelie.groundY + 6 {
                towelie.startAction(.falling, bounds: window.frame.size)
            }
            dialogue.say("Oh, sweet.", duration: 2.0)
        }
    }

    func clampPosition() {
        let size = window.frame.size
        let xInset = min(safeInset, max(24, size.width / 2 - 1))
        let yInset = min(safeInset, max(24, size.height / 2 - 1))
        pos.x = min(max(xInset, pos.x), max(xInset, size.width - xInset))
        pos.y = min(max(towelie.groundY + 28, pos.y), max(yInset, size.height - yInset))
    }

    func tick() {
        syncClickThrough()
        let dt: CGFloat = 1.0 / 60
        switchAnim = min(1, switchAnim + Double(dt) / 0.25)

        let screen = window.frame, m = NSEvent.mouseLocation
        let mouse = CGPoint(x: m.x - screen.minX, y: m.y - screen.minY)
        let speed = hypot(m.x - lastMouse.x, m.y - lastMouse.y); lastMouse = m
        let asleep = activeCharacter == .smileBuddy ? pose.act == .sleep : towelie.pose.action == .sleeping
        if let line = brain.update(dt: Double(dt), asleep: asleep, hovering: !dragging && containsInteractivePoint(mouse), dragging: dragging) { dialogue.say(line, duration: 2.5) }

        if activeCharacter == .smileBuddy {
            tickSmileBuddy(dt: dt, mouse: mouse, speed: speed, size: screen.size)
        } else {
            tickTowelie(dt: dt, mouse: mouse, size: screen.size)
        }
    }

    private func tickSmileBuddy(dt: CGFloat, mouse: CGPoint, speed: CGFloat, size: CGSize) {
        still = speed < 1 ? still + Double(dt) : 0
        pose.t += Double(dt); pose.entry = min(1, pose.entry + Double(dt) / 0.42)
        transitionElapsed += Double(dt)
        if transitionElapsed >= 0.24 { transitionFrom = nil }
        left -= Double(dt)
        let dx = mouse.x - pos.x, dy = mouse.y - pos.y, dist = max(1, hypot(dx, dy))
        pose.look = (Double(dx / max(dist, 120)), Double(-dy / max(dist, 120)))
        pose.hand = nil

        if pose.act == .peek {
            let raw = min(1, max(0, pose.t / 0.9))
            let eased = raw * raw * (3 - 2 * raw)
            let minPeekY = towelie.groundY + 12
            pos.y = peekStartY + (minPeekY - peekStartY) * eased
        }

        if dragging {
            let follow: CGFloat = min(1, dt * 13)
            pos.x += (dragTarget.x - pos.x) * follow
            pos.y += (dragTarget.y - pos.y) * follow
            pose.look = (Double(dx / max(dist, 1)), Double(-dy / max(dist, 1)))
        } else {
            switch pose.act {
            case .walk, .run, .moon:
                let tx = target.x - pos.x, ty = target.y - pos.y, d = hypot(tx, ty)
                let v: CGFloat = pose.act == .run ? 260 : 82
                if d < 7 { left = 0 } else { pos.x += tx / d * v * dt; pos.y += ty / d * v * dt }
                let dir = Double(tx / max(d, 1))
                pose.look = (pose.act == .moon ? -dir : dir, 0)
            case .roll:
                pos.x += vel.dx * dt; pose.angle += Double(vel.dx * dt) / 34
            case .throwRope:
                pose.hand = (Double(dx / dist), Double(-dy / dist))
            case .ski:
                let pull = max(0, dist - 150) * 14
                vel.dx += (dx / dist * pull) * dt; vel.dy += (dy / dist * pull - 260) * dt
                vel.dx *= 0.97; vel.dy *= 0.97
                pos.x += vel.dx * dt; pos.y += vel.dy * dt
                pose.angle = Double(max(-0.8, min(0.8, vel.dx / 900)))
                pose.look = (Double(max(-1, min(1, vel.dx / 300))), 0)
                pose.hand = (Double(dx / dist), Double(-dy / dist))
            case .idle:
                if still > 40 { start(.sleep) } else if speed > 250 && dist < 300 { start(.wow) }
            case .sleep:
                if speed > 600 && dist < 120 { start(.wow) }
            default: break
            }
        }

        let xInset = min(safeInset, max(24, size.width / 2 - 1))
        pos.x = min(max(xInset, pos.x), max(xInset, size.width - xInset))
        if pose.act != .peek && !(pose.act == .walk && pos.y < towelie.groundY + 28) {
            let yInset = min(safeInset, max(24, size.height / 2 - 1))
            pos.y = min(max(towelie.groundY + 28, pos.y), max(yInset, size.height - yInset))
        }
        if left <= 0 && !dragging {
            switch pose.act {
            case .throwRope: start(.ski)
            case .ski: start(hypot(vel.dx, vel.dy) > 150 ? .roll : .laugh)
            case .roll, .spin: start(.dizzy)
            case .walk, .run, .moon:
                if let next = afterWalk { afterWalk = nil; begin(next) }
                else { start(.idle) }
            case .peek:
                let returnY = max(towelie.groundY + 60, min(size.height - safeInset, towelie.groundY + 140))
                begin(.walk, destination: CGPoint(x: pos.x, y: returnY))
            case .idle:
                start(.idle)
            default: start(.idle)
            }
        }
        if !dragging && pose.act == .idle, let (wish, _) = brain.next(dt: Double(dt)) { doWish(wish, mouse: mouse, size: size) }
        renderSmileBuddy(mouse)
    }

    private func tickTowelie(dt: CGFloat, mouse: CGPoint, size: CGSize) {
        let dtd = Double(dt)
        if dragging {
            let follow: CGFloat = min(1, dt * 14)
            towelie.pos.x += (dragTarget.x - towelie.pos.x) * follow
            towelie.pos.y += (max(towelie.groundY, dragTarget.y) - towelie.pos.y) * follow
        }

        specialEvents.update(dt: dtd, controller: towelie, dialogue: dialogue, bounds: size) { SoundFX.play($0) }
        towelie.update(dt: dtd, mouse: mouse, bounds: size, allowRandom: false, isDragging: dragging) { SoundFX.play($0) }
        if !dragging && !specialEvents.isBusy && towelie.pose.action == .idle, let (wish, line) = brain.next(dt: dtd) {
            doWish(wish, mouse: mouse, size: size)
            if let line { dialogue.say(line, duration: 2.5) }
        }
        dialogue.update(dt: dtd, emotion: towelie.pose.emotion, allowRandom: !dragging && !specialEvents.isBusy)

        if AppSettings.randomEventsEnabled && !specialEvents.isBusy && !dragging && towelie.pose.action != .sleeping {
            randomEventCooldown -= dtd
            if randomEventCooldown <= 0 {
                randomEventCooldown = Double.random(in: 55...110)
                let pool: [SpecialEventKind] = [.discoEvent, .smokingIncident, .superTowel, .rageExplosion, .secretEvent]
                specialEvents.trigger(pool.randomElement()!, controller: towelie, dialogue: dialogue, bounds: size) { SoundFX.play($0) }
            }
        }

        renderTowelie()
    }

    func blended(_ old: [UInt32], _ new: [UInt32], amount: Double) -> [UInt32] {
        let k = UInt32(max(0, min(255, Int(amount * 255))))
        let inv = 255 - k
        return zip(old, new).map { a, b in
            let r = (((a & 0xFF) * inv + (b & 0xFF) * k) / 255) & 0xFF
            let g = ((((a >> 8) & 0xFF) * inv + ((b >> 8) & 0xFF) * k) / 255) & 0xFF
            let bl = ((((a >> 16) & 0xFF) * inv + ((b >> 16) & 0xFF) * k) / 255) & 0xFF
            let al = ((((a >> 24) & 0xFF) * inv + ((b >> 24) & 0xFF) * k) / 255) & 0xFF
            return r | (g << 8) | (bl << 16) | (al << 24)
        }
    }

    private func makeCGImage(px: inout [UInt32]) -> CGImage {
        let data = Data(bytes: &px, count: px.count * 4)
        return CGImage(
            width: 64, height: 64, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 256,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }

    func renderSmileBuddy(_ mouse: CGPoint) {
        var px = draw(pose).px
        if let old = transitionFrom {
            px = blended(old, px, amount: min(1, transitionElapsed / 0.24))
        }
        let image = makeCGImage(px: &px)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        body.isHidden = false
        body.bounds = CGRect(x: 0, y: 0, width: 64 * S * CGFloat(AppSettings.animationScale), height: 64 * S * CGFloat(AppSettings.animationScale))
        body.contents = image
        body.position = pos
        let path = CGMutablePath()
        if let h = pose.hand {
            let from = CGPoint(x: pos.x + CGFloat(h.0) * 20 * S, y: pos.y - CGFloat(h.1) * 20 * S)
            let k = pose.act == .throwRope ? CGFloat(min(1, pose.t / 0.5)) : 1
            let end = CGPoint(x: from.x + (mouse.x - from.x) * k, y: from.y + (mouse.y - from.y) * k)
            let sag = max(0, 150 - hypot(end.x - from.x, end.y - from.y)) * 0.6
            path.move(to: from)
            path.addQuadCurve(to: end, control: CGPoint(x: (from.x + end.x) / 2, y: (from.y + end.y) / 2 - sag))
        }
        rope.path = path
        CATransaction.commit()
        mascotView?.needsDisplay = true
    }

    func renderTowelie() {
        var px = TowelieArt.draw(towelie.pose).px
        let image = makeCGImage(px: &px)
        let shakeOffset = specialEvents.shake.offset
        let pop = CGFloat(Easing.easeOutBack(switchAnim))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        rope.path = nil
        body.isHidden = specialEvents.characterHiddenByCloud
        let sz = 64 * towelieScale * max(0.2, pop)
        body.bounds = CGRect(x: 0, y: 0, width: sz, height: sz)
        body.contents = image
        body.position = CGPoint(x: towelie.pos.x + shakeOffset.x, y: towelie.pos.y + shakeOffset.y)
        CATransaction.commit()
        mascotView?.needsDisplay = true
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
