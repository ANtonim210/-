import Foundation
import CoreGraphics

final class TowelieAnimationController {
    var pose = ToweliePose()

    // Единая физическая система координат (pos = положение ПОДОШВ по Y и центра по X)
    var pos = CGPoint(x: 400, y: 120)
    var vel = CGVector.zero
    var accel = CGVector.zero
    var target = CGPoint(x: 400, y: 120)
    var groundY: CGFloat = 120
    let gravity: CGFloat = -980
    var facing: Double = 1.0          // 1 = вправо, -1 = влево
    var animationPhase: Double = 0    // 0...1 циклический walk/run cycle
    var walkBlend: Double = 0         // 0 = стоит, 1 = полный шаг (плавное ускорение и торможение)

    var actionTime: Double = 0
    var actionDuration: Double = 0
    var isActionActive: Bool = false
    var isLockedBySpecialEvent: Bool = false

    private var idleDecisionCooldown: Double = 4.5
    private var lastFootstepHalf: Int = 0

    func setEmotion(_ emotion: TowelieEmotion) {
        // Смена эмоции НИКОГДА не меняет координаты
        pose.emotion = emotion
    }

    func startAction(_ action: TowelieAction, bounds: CGSize, destination: CGPoint? = nil) {
        // Передаём текущую позицию, скорость и фазу ног — никаких телепортаций!
        pose.action = action
        actionTime = 0
        isActionActive = (action != .idle)

        let margin: CGFloat = 110
        let safeMinX = min(margin, bounds.width * 0.25)
        let safeMaxX = max(safeMinX + 40, bounds.width - margin)

        switch action {
        case .idle:
            actionDuration = 0
            isActionActive = false
        case .walking:
            let destX = destination?.x ?? CGFloat.random(in: safeMinX...safeMaxX)
            target = CGPoint(x: max(safeMinX, min(safeMaxX, destX)), y: groundY)
            facing = (target.x >= pos.x) ? 1.0 : -1.0
            let dist = abs(target.x - pos.x)
            actionDuration = max(1.6, Double(dist / 78.0) + 0.8)
        case .running:
            let destX = destination?.x ?? CGFloat.random(in: safeMinX...safeMaxX)
            target = CGPoint(x: max(safeMinX, min(safeMaxX, destX)), y: groundY)
            facing = (target.x >= pos.x) ? 1.0 : -1.0
            let dist = abs(target.x - pos.x)
            actionDuration = max(1.2, Double(dist / 195.0) + 0.6)
        case .jumping:
            actionDuration = 1.35
        case .dancing:
            actionDuration = 4.2
        case .falling:
            // Начинаем падение из текущей высоты (или лёгкий подпрыг-спотыкание), без телепортации
            if pos.y <= groundY + 4 {
                vel.dy = 260
            }
            actionDuration = 1.8
        case .hiding:
            actionDuration = 3.8
        case .waving:
            actionDuration = 2.6
        case .sleeping:
            pose.emotion = .sleepy
            actionDuration = 9.0
        case .lookingAround:
            actionDuration = 3.2
        case .sitting:
            actionDuration = 5.0
        }
    }

    func applyPhysicsStep(dt: CGFloat, bounds: CGSize) {
        vel.dx += accel.dx * dt
        vel.dy += accel.dy * dt
        pos.x += vel.dx * dt
        pos.y += vel.dy * dt

        // Коллизия с полом GroundY (ноги никогда не уходят под поверхность)
        if !isLockedBySpecialEvent {
            if pos.y < groundY {
                pos.y = groundY
                if vel.dy < -60 {
                    vel.dy = 0
                } else {
                    vel.dy = 0
                }
            }
        }

        let xMargin: CGFloat = 68
        if pos.x < xMargin {
            pos.x = xMargin
            vel.dx = max(0, vel.dx)
        } else if pos.x > max(xMargin, bounds.width - xMargin) {
            pos.x = max(xMargin, bounds.width - xMargin)
            vel.dx = min(0, vel.dx)
        }
    }

    /// 5-фазный цикл ходьбы/бега (Contact -> Down -> Passing -> Up -> Contact)
    private func applyWalkCycle(phase: Double, blend: Double, isRunning: Bool) {
        let ang = phase * 2.0 * .pi
        let strideAmp = (isRunning ? 7.5 : 5.2) * blend
        let liftAmp = (isRunning ? 5.2 : 3.4) * blend
        let armAmp = (isRunning ? 6.5 : 4.2) * blend

        // Противофазные ноги (правая и левая)
        let lSin = sin(ang)
        let rSin = sin(ang + .pi)
        let lLift = max(0, cos(ang)) * liftAmp
        let rLift = max(0, cos(ang + .pi)) * liftAmp

        pose.leftFootX = -2.5 + lSin * strideAmp * facing
        pose.rightFootX = 2.5 + rSin * strideAmp * facing
        pose.leftFootY = lLift
        pose.rightFootY = rLift
        pose.leftKneeBend = max(0, cos(ang)) * blend
        pose.rightKneeBend = max(0, cos(ang + .pi)) * blend

        // Противоположное движение рук относительно ног + запаздывание (overlapping action)
        let armLag = ang - 0.35
        pose.leftArmY = -sin(armLag) * armAmp
        pose.rightArmY = sin(armLag) * armAmp
        pose.leftArmX = sin(armLag) * (isRunning ? 2.5 : 1.2) * facing * blend
        pose.rightArmX = -sin(armLag) * (isRunning ? 2.5 : 1.2) * facing * blend

        // Тело: двойное вертикальное покачивание (Down/Up на каждом шаге) и перенос веса
        let bob = -abs(sin(ang)) * (isRunning ? 2.4 : 1.3) * blend
        pose.bodyBob += bob
        pose.bodySwayX = sin(ang) * (isRunning ? 1.8 : 1.2) * blend
        pose.squashX = 1.0 + abs(cos(ang)) * (isRunning ? 0.04 : 0.02) * blend
        pose.squashY = 1.0 - abs(cos(ang)) * (isRunning ? 0.04 : 0.02) * blend
    }

    func update(dt: Double, mouse: CGPoint, bounds: CGSize, allowRandom: Bool, isDragging: Bool, onSound: (String) -> Void) {
        let scaledDt = dt * AppSettings.animationSpeed
        let fdt = CGFloat(scaledDt)
        pose.t += scaledDt
        actionTime += scaledDt
        pose.facing = facing

        // Плавный взгляд на курсор
        let dx = mouse.x - pos.x
        let dy = mouse.y - (pos.y + 42)
        let dist = max(1, hypot(dx, dy))
        if pose.action != .lookingAround && pose.action != .sleeping {
            let targetLookX = Double(max(-1, min(1, dx / max(dist, 120))))
            let targetLookY = Double(max(-1, min(1, -dy / max(dist, 120))))
            pose.lookX += (targetLookX - pose.lookX) * min(1, scaledDt * 8)
            pose.lookY += (targetLookY - pose.lookY) * min(1, scaledDt * 8)
        }

        // Базовое расслабленное состояние конечностей и корпуса
        pose.bodyBob = 0
        pose.bodySwayX = 0
        pose.shakeX = 0
        pose.squashX = 1.0
        pose.squashY = 1.0
        pose.sitAmount = 0
        pose.hideAmount = 0
        pose.leftFootX = -4
        pose.rightFootX = 4
        pose.leftFootY = 0
        pose.rightFootY = 0
        pose.leftKneeBend = 0
        pose.rightKneeBend = 0
        pose.leftArmX = 0
        pose.leftArmY = 0
        pose.rightArmX = 0
        pose.rightArmY = 0

        if pose.emotion == .angry {
            pose.shakeX = sin(pose.t * 48) * 1.6
        }

        if isDragging {
            vel = .zero
            accel = .zero
            pose.squashX = 0.93
            pose.squashY = 1.07
            pose.leftFootY = 2
            pose.rightFootY = 1
            return
        }

        if isLockedBySpecialEvent {
            return
        }

        accel = .zero

        switch pose.action {
        case .idle:
            // Плавное торможение скорости при входе в Idle
            vel.dx *= max(0, 1 - fdt * 7)
            if abs(vel.dx) < 2 { vel.dx = 0 }
            walkBlend = max(0, walkBlend - scaledDt * 4.5)
            pose.bodyBob = sin(pose.t * 2.4) * 0.8

            if walkBlend > 0.02 {
                animationPhase = (animationPhase + scaledDt * 1.4).truncatingRemainder(dividingBy: 1.0)
                applyWalkCycle(phase: animationPhase, blend: walkBlend, isRunning: false)
            }

            if allowRandom {
                idleDecisionCooldown -= dt
                if idleDecisionCooldown <= 0 {
                    idleDecisionCooldown = Double.random(in: 5.5...11.0)
                    let actions: [TowelieAction] = [.walking, .walking, .walking, .running, .jumping, .dancing, .waving, .lookingAround, .sitting, .sleeping]
                    startAction(actions.randomElement()!, bounds: bounds)
                }
            }

        case .walking, .running:
            let isRun = (pose.action == .running)
            let maxSpeed: CGFloat = isRun ? 195 : 82
            let distX = target.x - pos.x
            facing = (distX >= 0) ? 1.0 : -1.0
            pose.facing = facing

            // Плавный разгон (start) и замедление перед целью (end)
            let brakeDist: CGFloat = isRun ? 65 : 38
            let speedFactor = min(1.0, abs(distX) / brakeDist)
            let desiredVx = CGFloat(facing) * maxSpeed * speedFactor
            vel.dx += (desiredVx - vel.dx) * min(1, fdt * (isRun ? 9.0 : 7.0))

            let speedRatio = Double(min(1, abs(vel.dx) / maxSpeed))
            walkBlend += (speedRatio - walkBlend) * min(1, scaledDt * 8.0)

            let cycleFreq = (isRun ? 2.8 : 1.75) * max(0.35, speedRatio)
            animationPhase = (animationPhase + scaledDt * cycleFreq).truncatingRemainder(dividingBy: 1.0)

            // Тихий звук шага в фазе Contact
            let half = animationPhase < 0.5 ? 0 : 1
            if half != lastFootstepHalf && walkBlend > 0.35 {
                lastFootstepHalf = half
                onSound("step")
            }

            applyWalkCycle(phase: animationPhase, blend: walkBlend, isRunning: isRun)

            if abs(distX) <= 6 && abs(vel.dx) < 18 {
                startAction(.idle, bounds: bounds)
            }

        case .jumping:
            let p = min(1, actionTime / max(0.01, actionDuration))
            if p < 0.18 {
                // Anticipation: присед перед отталкиванием
                let e = Easing.easeInOut(p / 0.18)
                pose.squashX = 1.0 + 0.16 * e
                pose.squashY = 1.0 - 0.16 * e
                pose.bodyBob = -3.0 * e
                pose.leftArmY = 3 * e
                pose.rightArmY = 3 * e
                vel.dy = 0
            } else if p < 0.22 {
                if pos.y <= groundY + 1 {
                    vel.dy = 430
                    onSound("jump")
                }
                accel.dy = gravity
                pose.squashX = 0.88
                pose.squashY = 1.14
            } else if pos.y > groundY + 1 || vel.dy > 0 {
                // В воздухе
                accel.dy = gravity
                let stretch = Double(min(0.14, abs(vel.dy) / 2600))
                pose.squashX = 1.0 - stretch
                pose.squashY = 1.0 + stretch
                pose.leftArmY = -4
                pose.rightArmY = -4
            } else {
                // Follow-through: приземление и восстановление
                if p < 0.82 { onSound("land") }
                let land = min(1, (p - 0.72) / 0.28)
                let bounce = sin(land * .pi * 2) * (1 - land)
                pose.squashX = 1.0 + 0.14 * max(0, -bounce)
                pose.squashY = 1.0 - 0.14 * max(0, -bounce)
            }
            vel.dx *= max(0, 1 - fdt * 3)
            if p >= 1.0 && pos.y <= groundY + 1 {
                pos.y = groundY
                vel.dy = 0
                startAction(.idle, bounds: bounds)
            }

        case .falling:
            accel.dy = gravity
            vel.dx *= max(0, 1 - fdt * 2.5)
            if pos.y <= groundY + 1 && vel.dy <= 0 {
                let rec = min(1, actionTime / max(0.01, actionDuration))
                if rec > 0.45 && rec < 0.55 { onSound("land") }
                let bounce = sin(rec * 10) * (1 - rec)
                pose.squashX = 1.0 + 0.18 * abs(bounce)
                pose.squashY = 1.0 - 0.18 * abs(bounce)
            }
            if actionTime >= actionDuration {
                pos.y = groundY
                vel.dy = 0
                startAction(.idle, bounds: bounds)
            }

        case .dancing:
            vel.dx *= max(0, 1 - fdt * 8)
            let p = min(1, actionTime / max(0.01, actionDuration))
            let env = p < 0.12 ? p / 0.12 : (p > 0.88 ? (1 - p) / 0.12 : 1)
            let beat = pose.t * 6.8
            pose.bodySwayX = sin(beat) * 3.0 * env
            pose.bodyBob = abs(sin(beat)) * 3.5 * env
            pose.leftFootY = max(0, sin(beat)) * 2.5 * env
            pose.rightFootY = max(0, -sin(beat)) * 2.5 * env
            pose.leftArmY = -sin(beat + 0.5) * 6.0 * env
            pose.rightArmY = sin(beat + 0.5) * 6.0 * env
            pose.squashX = 1.0 + sin(beat * 2) * 0.06 * env
            pose.squashY = 1.0 - sin(beat * 2) * 0.06 * env
            if actionTime >= actionDuration { startAction(.idle, bounds: bounds) }

        case .waving:
            vel.dx *= max(0, 1 - fdt * 8)
            let w = sin(pose.t * 11)
            pose.leftArmY = -7 - w * 4
            pose.leftArmX = -1
            pose.bodySwayX = w * 0.9
            if actionTime >= actionDuration { startAction(.idle, bounds: bounds) }

        case .sleeping:
            vel.dx *= max(0, 1 - fdt * 8)
            pose.bodyBob = sin(pose.t * 1.8) * 1.1
            pose.squashX = 1.04
            pose.squashY = 0.96
            if actionTime >= actionDuration { startAction(.idle, bounds: bounds) }

        case .lookingAround:
            vel.dx *= max(0, 1 - fdt * 8)
            let p = min(1, actionTime / max(0.01, actionDuration))
            pose.lookX = sin(p * .pi * 2) * 1.0
            pose.lookY = sin(p * .pi * 4) * 0.25
            pose.bodySwayX = sin(p * .pi * 2) * 1.5
            if actionTime >= actionDuration { startAction(.idle, bounds: bounds) }

        case .sitting:
            vel.dx *= max(0, 1 - fdt * 8)
            let p = min(1, actionTime / max(0.01, actionDuration))
            if p < 0.15 { pose.sitAmount = p / 0.15 }
            else if p > 0.85 { pose.sitAmount = (1 - p) / 0.15 }
            else { pose.sitAmount = 1.0 }
            pose.leftFootX = -5
            pose.rightFootX = 5
            if actionTime >= actionDuration { startAction(.idle, bounds: bounds) }

        case .hiding:
            vel.dx *= max(0, 1 - fdt * 8)
            let p = min(1, actionTime / max(0.01, actionDuration))
            if p < 0.25 {
                let e = Easing.easeInOut(p / 0.25)
                pose.hideAmount = e
                pose.bodyBob = -14.0 * e
            } else if p < 0.75 {
                pose.hideAmount = 1.0
                pose.bodyBob = -14.0 + sin(pose.t * 2.5) * 1.5
            } else {
                let e = Easing.easeInOut((p - 0.75) / 0.25)
                pose.hideAmount = 1.0 - e
                pose.bodyBob = -14.0 * (1.0 - e)
            }
            if actionTime >= actionDuration { startAction(.idle, bounds: bounds) }
        }

        // Единый шаг физики и коллизии с GroundY
        applyPhysicsStep(dt: fdt, bounds: bounds)
    }
}
