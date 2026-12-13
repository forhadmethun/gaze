import ServiceManagement

/// What the "Launch at login" row shows, from the system's login-item status (the source of truth).
public enum LoginItemRow: Equatable, Sendable {
    case toggle(on: Bool)
    case needsApproval
    /// Toggle disabled, with this note.
    case unavailable(String)

    public init(isDebug: Bool, bundlePath: String, status: SMAppService.Status) {
        if isDebug { self = .unavailable("Available in the installed app") }
        else if !bundlePath.hasPrefix("/Applications/") { self = .unavailable("Move Gaze to Applications to launch at login") }
        else if status == .requiresApproval { self = .needsApproval }
        else { self = .toggle(on: status == .enabled) }
    }
}
