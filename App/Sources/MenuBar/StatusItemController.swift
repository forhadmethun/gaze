import AppKit
import GazeCore

/// The menu-bar item: countdown title, left-click Quick Look, right-click menu, ⌥-click Debug menu (Debug builds).
@MainActor final class StatusItemController: NSObject {
    private let engine: Engine
    private let openSettings: () -> Void
    private var item: NSStatusItem?
    private lazy var popover = QuickLookPopover(engine: engine, openSettings: openSettings)
    private var lastTitle: String??
    private var lastStyle: MenuBarStyle?
    private var lastProgress = -1.0
    private var lastSafe = false

    private static let font: NSFont = {
        let rounded = NSFont.systemFont(ofSize: 12).fontDescriptor.withDesign(.rounded) ?? NSFont.systemFont(ofSize: 12).fontDescriptor
        let digits = rounded.addingAttributes([.featureSettings: [[
            NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
            NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
        ]]])
        return NSFont(descriptor: digits, size: 12) ?? .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    }()
    private static let eye = symbol("eye", "Gaze")
    /// Safe mode: breaks are off after a crash, so even the icon-only style must show it.
    private static let warning = symbol("exclamationmark.triangle", "Gaze, safe mode")

    private static func symbol(_ name: String, _ label: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: label)
        image?.isTemplate = true
        return image
    }

    init(engine: Engine, openSettings: @escaping () -> Void) {
        self.engine = engine
        self.openSettings = openSettings
    }

    func refresh() {
        let settings = engine.settings
        guard !settings.hideMenuBarIcon else {
            if let item { NSStatusBar.system.removeStatusItem(item); self.item = nil; lastTitle = nil; lastStyle = nil; lastSafe = false }
            return
        }
        let button = ensureItem()
        let s = engine.scheduler
        let style = settings.menuBarStyle
        // shortcut: "since last break" uses active work, which a skipped break also resets; track credited breaks if that matters.
        let title = MenuBarFormatter.title(state: s.state, secondsUntilDue: s.secondsUntilDue, secondsSinceBreak: s.activeWorkSeconds,
                                           nextKind: s.nextBreakKind, mode: settings.menuBarMode, style: style)
        let safe = s.state == .safeMode
        if style == .progressRing && !safe {
            let p = MenuBarFormatter.progress(secondsUntilDue: s.secondsUntilDue, interval: engine.workInterval)
            if lastStyle != style || lastSafe || abs(p - lastProgress) >= 0.01 { button.image = Self.ring(p); lastProgress = p }
        } else if lastStyle != style || lastTitle != .some(title) || lastSafe != safe {
            // .text has no icon, unless there is no text either: the item must never be empty.
            button.image = style == .text && title != nil ? nil : safe ? Self.warning : Self.eye
        }
        // A style change alone (icon+text to text) changes the leading space, so rebuild then too.
        if lastStyle != style || lastTitle != .some(title) || lastSafe != safe {
            button.attributedTitle = NSAttributedString(string: title.map { button.image == nil ? $0 : " " + $0 } ?? "",
                                                        attributes: [.font: Self.font])
            button.setAccessibilityLabel(title.map { "Gaze, \($0)" } ?? "Gaze")
            lastTitle = .some(title)
        }
        lastStyle = style
        lastSafe = safe
        popover.refresh()
    }

    private func ensureItem() -> NSStatusBarButton {
        if let button = item?.button { return button }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageLeading
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        self.item = item
        return item.button!
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        #if DEBUG
        if event?.modifierFlags.contains(.option) == true { return pop(DebugMenu.make(engine: engine), from: sender) }
        #endif
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            pop(contextMenu(), from: sender)
        } else {
            popover.toggle(relativeTo: sender)
        }
    }

    private func pop(_ menu: NSMenu, from button: NSStatusBarButton) {
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        let snooze = NSMenu()
        for s in engine.settings.snoozeOptions { snooze.addItem(ClosureMenuItem("\(Int(s / 60)) min") { [engine] in engine.send(.snooze(s)) }) }
        menu.addItem(ClosureMenuItem("Snooze", submenu: snooze))
        // Outside a break this skips the next one; nil action greys the item out (Hardcore, paused, stopped...).
        let left = engine.scheduler.state.phase == "onBreak" ? nil : engine.scheduler.skipsAheadRemaining
        menu.addItem(ClosureMenuItem(left.map { "Skip (\($0) left today)" } ?? "Skip", action: engine.scheduler.skipAvailable ? { [engine] in engine.send(.skip) } : nil))
        menu.addItem(ClosureMenuItem("Pause", submenu: Self.pauseMenu(engine)))
        menu.addItem(Self.presentingItem(engine))
        return menu
    }

    /// Checkmarked while on; the scheduler sees it on the next tick.
    static func presentingItem(_ engine: Engine) -> NSMenuItem {
        let item = ClosureMenuItem("I'm presenting") { engine.presenting.isOn.toggle() }
        item.state = engine.presenting.isOn ? .on : .off
        return item
    }

    static func pauseMenu(_ engine: Engine) -> NSMenu {
        let menu = NSMenu()
        let choices: [(String, PauseDuration)] = [("15 minutes", .minutes(15)), ("1 hour", .minutes(60)),
                                                  ("Until tomorrow", .untilTomorrow), ("Indefinitely", .indefinitely)]
        for (title, d) in choices { menu.addItem(ClosureMenuItem(title) { engine.send(.pause(d)) }) }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Resume") { engine.send(.resume) })
        return menu
    }

    /// 14 pt template ring, filled clockwise from 12 o'clock to `progress`.
    private static func ring(_ progress: Double) -> NSImage {
        let image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            let r = rect.insetBy(dx: 1.5, dy: 1.5)
            let track = NSBezierPath(ovalIn: r)
            track.lineWidth = 2
            NSColor.black.withAlphaComponent(0.3).setStroke()
            track.stroke()
            let arc = NSBezierPath()
            arc.appendArc(withCenter: NSPoint(x: r.midX, y: r.midY), radius: r.width / 2,
                          startAngle: 90, endAngle: 90 - 360 * progress, clockwise: true)
            arc.lineWidth = 2
            NSColor.black.setStroke()
            arc.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Gaze, \(Int(progress * 100)) percent"
        return image
    }
}

/// An `NSMenuItem` that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private var handler: (() -> Void)?

    convenience init(_ title: String, submenu: NSMenu) {
        self.init(title, action: nil)
        self.submenu = submenu
    }

    init(_ title: String, action handler: (() -> Void)?) {
        self.handler = handler
        super.init(title: title, action: handler == nil ? nil : #selector(fire), keyEquivalent: "")
        target = self
    }

    convenience init(_ title: String, _ handler: @escaping () -> Void) { self.init(title, action: handler) }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func fire() { handler?() }
}
