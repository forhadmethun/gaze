#if DEBUG
import AppKit
import GazeCore

/// ⌥-click menu, Debug builds only. States are forced through commands; warning and countdown come from Short timers.
@MainActor enum DebugMenu {
    static func make(engine: Engine) -> NSMenu {
        let menu = NSMenu()
        let force = NSMenu()
        let commands: [(String, [Command])] = [
            ("Working (fresh interval)", [.stop, .start]),
            ("Break now", [.startBreakNow]),
            ("Demo break 10 s", [.customBreak(10, .demo)]),
            ("Stopped", [.stop]),
            ("Safe mode", [.enterSafeMode]),
        ]
        for (title, cs) in commands { force.addItem(ClosureMenuItem(title) { cs.forEach { engine.send($0) } }) }
        force.addItem(ClosureMenuItem("Paused", submenu: StatusItemController.pauseMenu(engine)))
        menu.addItem(ClosureMenuItem("Force state", submenu: force))
        let short = ClosureMenuItem("Short timers (work 30 s, break 10 s, toast 10 s)") { engine.shortTimers.toggle() }
        short.state = engine.shortTimers ? .on : .off
        menu.addItem(short)
        menu.addItem(StatusItemController.presentingItem(engine))
        menu.addItem(ClosureMenuItem("Hang main thread 10 s") { URLCommandHandler.hang(seconds: 10) })
        menu.addItem(ClosureMenuItem("Print scheduler state") {
            let dump = String(describing: engine.scheduler)
            print(dump)
            NSLog("%@", dump)
        })
        return menu
    }
}
#endif
