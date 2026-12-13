import CoreGraphics

public enum WindowGeometry {
    /// CG window bounds (top-left origin, primary screen) against an `NSScreen` frame (bottom-left origin).
    /// Fullscreen apps on notched displays sit below the notch, so the notch strip need not be covered.
    public static func coversScreen(windowCG: CGRect, screenFrame: CGRect, safeAreaTop: CGFloat, primaryScreenHeight: CGFloat,
                                    tolerance: CGFloat = 4) -> Bool {
        let w = CGRect(x: windowCG.minX, y: primaryScreenHeight - windowCG.maxY, width: windowCG.width, height: windowCG.height)
        return w.minX <= screenFrame.minX + tolerance && w.maxX >= screenFrame.maxX - tolerance
            && w.minY <= screenFrame.minY + tolerance && w.maxY >= screenFrame.maxY - safeAreaTop - tolerance
    }
}
