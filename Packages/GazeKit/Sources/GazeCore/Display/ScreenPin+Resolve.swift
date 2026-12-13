import CoreGraphics

/// A connected screen as the pin logic sees it (the App maps `NSScreen` to this).
public struct ScreenRef: Equatable, Sendable {
    public let id: String
    public let frame: CGRect
    public init(id: String, frame: CGRect) { self.id = id; self.frame = frame }
}

extension ScreenPin {
    /// The pinned screen if it is connected, else the screen under the pointer, else the first one.
    public func resolve(_ screens: [ScreenRef], mouse: CGPoint) -> ScreenRef? {
        if case .pinned(let id, _) = self, let s = screens.first(where: { $0.id == id }) { return s }
        return screens.first { $0.frame.contains(mouse) } ?? screens.first
    }
}
