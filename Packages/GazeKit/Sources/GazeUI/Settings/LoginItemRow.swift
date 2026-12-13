import ServiceManagement

/// What the "Launch at login" row shows, from the system's login-item status (the source of truth).
public enum LoginItemRow: Equatable, Sendable {
    case toggle(on: Bool)
    case needsApproval
    /// Toggle disabled, with this note; `on` is the system state it shows.
    case unavailable(String, on: Bool)

    public init(isDebug: Bool, bundlePath: String, status: SMAppService.Status) {
        let on = status == .enabled
        if isDebug { self = .unavailable("Available in the installed app", on: on) }
        else if !bundlePath.hasPrefix("/Applications/") { self = .unavailable("Move Gaze to Applications to launch at login", on: on) }
        else if status == .requiresApproval { self = .needsApproval }
        else { self = .toggle(on: on) }
    }

    /// What the toggle shows: the system state, never the saved setting.
    public var isOn: Bool {
        switch self {
        case .toggle(let on), .unavailable(_, let on): on
        case .needsApproval: false
        }
    }
}
