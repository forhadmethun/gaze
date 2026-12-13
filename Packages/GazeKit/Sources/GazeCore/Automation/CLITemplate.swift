import Foundation

/// Fills the CLI template's `__SCHEME__` and `__SUPPORT__`. The support path sits inside double quotes in the script,
/// so `\ " $ \`` are escaped.
public func renderCLI(template: String, scheme: String, supportPath: String) -> String {
    var path = ""
    for c in supportPath {
        if "\\\"$`".contains(c) { path.append("\\") }
        path.append(c)
    }
    return template.replacingOccurrences(of: "__SCHEME__", with: scheme).replacingOccurrences(of: "__SUPPORT__", with: path)
}
