//
//  GamepadManager.swift
//  MoonArc for macOS
//
//  Forwards GameController framework gamepads to moonlight-common-c
//  (LiSendMultiControllerEvent) while a live stream is active.
//

import Foundation
import GameController

final class GamepadManager {
    private weak var engine: StreamEngine?
    private let swapAB: Bool
    private var observers: [NSObjectProtocol] = []
    private var slots: [ObjectIdentifier: Int] = [:]
    private var controllers: [ObjectIdentifier: GCController] = [:]
    private let lock = NSLock()

    init(engine: StreamEngine, swapAB: Bool) {
        self.engine = engine
        self.swapAB = swapAB
        for controller in GCController.controllers() { attach(controller) }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            if let controller = note.object as? GCController { self?.attach(controller) }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
            if let controller = note.object as? GCController { self?.detach(controller) }
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        lock.lock()
        let engine = self.engine
        let mask: UInt16 = 0
        let ids = Array(controllers.keys)
        lock.unlock()
        for id in ids {
            if let slot = slotFor(id) {
                engine?.sendController(index: slot, mask: mask, buttons: 0, lt: 0, rt: 0, lx: 0, ly: 0, rx: 0, ry: 0)
            }
        }
    }

    private func slotFor(_ id: ObjectIdentifier) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return slots[id]
    }

    private func attach(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }
        let id = ObjectIdentifier(controller)
        lock.lock()
        if slots[id] == nil {
            let used = Set(slots.values)
            var slot = 0
            while used.contains(slot) && slot < 16 { slot += 1 }
            slots[id] = slot
        }
        controllers[id] = controller
        let slot = slots[id] ?? 0
        let mask = activeMaskLocked()
        lock.unlock()

        pad.valueChangedHandler = { [weak self] pad, _ in
            self?.send(pad: pad, slot: slot)
        }
        send(pad: pad, slot: slot, maskOverride: mask)
    }

    private func detach(_ controller: GCController) {
        let id = ObjectIdentifier(controller)
        lock.lock()
        let slot = slots.removeValue(forKey: id) ?? 0
        controllers.removeValue(forKey: id)
        let mask = activeMaskLocked()
        lock.unlock()
        controller.extendedGamepad?.valueChangedHandler = nil
        engine?.sendController(index: slot, mask: mask, buttons: 0, lt: 0, rt: 0, lx: 0, ly: 0, rx: 0, ry: 0)
    }

    private func activeMaskLocked() -> UInt16 {
        var mask: UInt16 = 0
        for slot in slots.values where slot < 16 {
            mask |= UInt16(1 << slot)
        }
        return mask
    }

    private func activeMask() -> UInt16 {
        lock.lock()
        defer { lock.unlock() }
        return activeMaskLocked()
    }

    private func send(pad: GCExtendedGamepad, slot: Int, maskOverride: UInt16? = nil) {
        var flags: Int32 = 0
        let aDown = pad.buttonA.isPressed
        let bDown = pad.buttonB.isPressed
        let xDown = pad.buttonX.isPressed
        let yDown = pad.buttonY.isPressed
        if swapAB {
            if bDown { flags |= 0x1000 } // A_FLAG
            if aDown { flags |= 0x2000 } // B_FLAG
            if yDown { flags |= 0x4000 } // X_FLAG
            if xDown { flags |= 0x8000 } // Y_FLAG
        } else {
            if aDown { flags |= 0x1000 }
            if bDown { flags |= 0x2000 }
            if xDown { flags |= 0x4000 }
            if yDown { flags |= 0x8000 }
        }
        if pad.dpad.up.isPressed { flags |= 0x0001 }
        if pad.dpad.down.isPressed { flags |= 0x0002 }
        if pad.dpad.left.isPressed { flags |= 0x0004 }
        if pad.dpad.right.isPressed { flags |= 0x0008 }
        if pad.leftShoulder.isPressed { flags |= 0x0100 }
        if pad.rightShoulder.isPressed { flags |= 0x0200 }
        if pad.leftThumbstickButton?.isPressed == true { flags |= 0x0040 }
        if pad.rightThumbstickButton?.isPressed == true { flags |= 0x0080 }
        if pad.buttonMenu.isPressed { flags |= 0x0010 } // PLAY_FLAG (Start)
        if pad.buttonOptions?.isPressed == true { flags |= 0x0020 } // BACK_FLAG (Select)
        if #available(macOS 11.0, *) {
            if pad.buttonHome?.isPressed == true { flags |= 0x0400 }
        }

        func stick(_ value: Float) -> Int16 {
            let scaled = Int(max(-32767, min(32767, value * 32767)))
            return Int16(scaled)
        }
        let lt = UInt8(max(0, min(255, Int(pad.leftTrigger.value * 255))))
        let rt = UInt8(max(0, min(255, Int(pad.rightTrigger.value * 255))))
        let lx = stick(pad.leftThumbstick.xAxis.value)
        let ly = stick(pad.leftThumbstick.yAxis.value)
        let rx = stick(pad.rightThumbstick.xAxis.value)
        let ry = stick(pad.rightThumbstick.yAxis.value)

        engine?.sendController(index: slot, mask: maskOverride ?? activeMask(), buttons: flags, lt: lt, rt: rt, lx: lx, ly: ly, rx: rx, ry: ry)
    }
}
