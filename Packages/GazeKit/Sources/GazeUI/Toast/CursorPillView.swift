import CoreGraphics
import GazeCore
import Observation
import SwiftUI

@Observable @MainActor public final class CursorPillModel {
    public var kind: BreakKind = .short
    /// nil while holding off ("Finishing up…").
    public var count: Int?
    public init() {}
}

/// The pill next to the pointer in the last seconds (spec §9.4).
public struct CursorPillView: View {
    var model: CursorPillModel

    public init(model: CursorPillModel) { self.model = model }

    /// Pointer offset to the bottom-right.
    public static let offset: CGFloat = 24

    /// Panel origin in AppKit coordinates (y up): 24 pt right of and below the pointer, kept inside `screen`.
    public static func origin(mouse: CGPoint, size: CGSize, screen: CGRect) -> CGPoint {
        let x = min(max(mouse.x + offset, screen.minX), screen.maxX - size.width)
        let y = min(max(mouse.y - offset - size.height, screen.minY), screen.maxY - size.height)
        return CGPoint(x: x, y: y)
    }

    public var body: some View {
        Group {
            if let n = model.count {
                HStack(spacing: 4) {
                    Text("\(ToastView.kindName(model.kind)) break in")
                    Text("\(n)").contentTransition(.numericText(countsDown: true)).animation(Tokens.spring, value: n)
                }
            } else {
                Text("Finishing up…")
            }
        }
        .font(Tokens.number(size: 13, weight: .medium))
        .padding(.horizontal, Tokens.space[2]).padding(.vertical, Tokens.space[1])
        .glassSurface(radius: Tokens.controlRadius)
        .fixedSize()
    }
}
