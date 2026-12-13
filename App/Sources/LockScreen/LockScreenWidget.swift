#if LOCKSCREEN_WIDGET
import AppKit
import GazeCore
import GazeUI
import os
import SwiftUI

/// SPIKE (spec §8.3.19): a small glass pill shown on the lock screen during a break, by moving its window into a
/// SkyLight space at absolute level 400. Every private symbol is resolved with `dlsym`; a missing one disables the
/// widget with a log line and nothing else. Compiled only under `LOCKSCREEN_WIDGET`; agents never run it.
@MainActor final class LockScreenWidget {
    private static let log = Logger(category: "lockscreen")

    /// Signatures follow public reverse-engineering notes; the owner verifies them before the first run.
    private struct SkyLight {
        let mainConnection: @convention(c) () -> Int32
        let spaceCreate: @convention(c) (Int32, Int32, Int32) -> UInt64
        let setLevel: @convention(c) (Int32, UInt64, Int32) -> Void
        let showSpaces: @convention(c) (Int32, CFArray) -> Void
        let hideSpaces: @convention(c) (Int32, CFArray) -> Void
        let addWindows: @convention(c) (Int32, UInt64, CFArray, Int32) -> Void
        let spaceDestroy: @convention(c) (Int32, UInt64) -> Void

        init?() {
            guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) else { return nil }
            func sym<T>(_ name: String, _: T.Type) -> T? { dlsym(h, name).map { unsafeBitCast($0, to: T.self) } }
            guard let a = sym("SLSMainConnectionID", (@convention(c) () -> Int32).self),
                  let b = sym("SLSSpaceCreate", (@convention(c) (Int32, Int32, Int32) -> UInt64).self),
                  let c = sym("SLSSpaceSetAbsoluteLevel", (@convention(c) (Int32, UInt64, Int32) -> Void).self),
                  let d = sym("SLSShowSpaces", (@convention(c) (Int32, CFArray) -> Void).self),
                  let e = sym("SLSHideSpaces", (@convention(c) (Int32, CFArray) -> Void).self),
                  let f = sym("SLSSpaceAddWindowsAndRemoveFromSpaces", (@convention(c) (Int32, UInt64, CFArray, Int32) -> Void).self),
                  let g = sym("SLSSpaceDestroy", (@convention(c) (Int32, UInt64) -> Void).self)
            else { return nil }
            (mainConnection, spaceCreate, setLevel, showSpaces, hideSpaces, addWindows, spaceDestroy) = (a, b, c, d, e, f, g)
        }
    }

    @Observable fileprivate final class PillModel { var text = "" }

    private let pill = PillModel()
    private var panel: NSPanel?
    private var space: (id: UInt64, connection: Int32)?
    private var sky: SkyLight?
    private var unavailable = false

    /// Shows or updates the pill; `nil` text tears everything down.
    func update(text: String?, placement: LockScreenWidgetPlacement) {
        guard let text else { return hide() }
        guard !unavailable else { return }
        if pill.text != text { pill.text = text }
        if panel == nil { create(placement) }
    }

    func hide() {
        guard let panel else { return }
        if let sky, let space, space.id != 0 { // hide before destroy; the window itself is closed last
            let list = [NSNumber(value: space.id)] as CFArray
            sky.hideSpaces(space.connection, list)
            sky.spaceDestroy(space.connection, space.id)
        }
        space = nil
        panel.orderOut(nil)
        self.panel = nil
    }

    private func create(_ placement: LockScreenWidgetPlacement) {
        guard let screen = NSScreen.main else { return }
        guard let sky = sky ?? SkyLight() else {
            Self.log.error("SkyLight symbols missing: lock-screen widget disabled")
            unavailable = true
            return
        }
        self.sky = sky
        let view = FirstMouseHostingView(rootView: PillView(model: pill))
        let p = makeOverlayPanel(content: view)
        p.canBecomeVisibleWithoutLogin = true
        p.sharingType = .none
        let f = screen.frame, size = NSSize(width: 220, height: 44)
        // Calibrate on the owner's Mac: the lock-screen clock sits near the top, the avatar and name near the middle.
        let y = placement == .underClock ? f.maxY - f.height * 0.30 : f.midY + f.height * 0.10
        p.setFrame(NSRect(x: f.midX - size.width / 2, y: y, width: size.width, height: size.height), display: true)
        p.orderFrontRegardless()
        let cid = sky.mainConnection()
        let id = sky.spaceCreate(cid, 1, 0)
        guard id != 0 else {
            Self.log.error("SLSSpaceCreate returned 0: lock-screen widget disabled")
            p.orderOut(nil)
            unavailable = true
            return
        }
        sky.setLevel(cid, id, 400)
        sky.showSpaces(cid, [NSNumber(value: id)] as CFArray)
        sky.addWindows(cid, id, [NSNumber(value: p.windowNumber)] as CFArray, 7)
        space = (id, cid)
        panel = p
        Self.log.info("lock-screen widget shown in space \(id)")
    }

    private struct PillView: View {
        var model: PillModel
        var body: some View {
            Text(model.text).font(.system(size: 14, weight: .medium, design: .rounded).monospacedDigit())
                .frame(width: 220, height: 44).glassSurface(radius: 22)
        }
    }
}
#endif
