import Darwin
import Foundation
import IOKit.pwr_mgt

/// Keep-display-awake power assertions (spec §7 video playback).
public enum PowerAssertions {
    public struct Holder: Equatable, Sendable {
        let pid: pid_t
        let processName: String
    }

    static let displayTypes: Set<String> = ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"]

    /// Holders of display-sleep assertions, sorted by pid so the label is stable across ticks.
    /// The undocumented on-behalf-of pid wins when present (spec §7 step 1).
    public static func displayHolders(_ byProcess: [pid_t: [[String: Any]]]) -> [Holder] {
        byProcess.sorted { $0.key < $1.key }.flatMap { pid, assertions in
            assertions.compactMap { a -> Holder? in
                guard let type = a["AssertType"] as? String, displayTypes.contains(type) else { return nil }
                let owner = (a["AssertionOnBehalfOfPID"] as? NSNumber)?.int32Value ?? (a["AssertionOnBehalfOfPID"] as? Int).map(pid_t.init) ?? pid
                return Holder(pid: owner, processName: a["Process Name"] as? String ?? "")
            }
        }.sorted { $0.pid < $1.pid }
    }

    /// The first non-ignored holder's app. `ignore` matches the process name or the resolved bundle id.
    public static func videoApp(holders: [Holder], ignore: [String], ownPID: pid_t, frontmostPID: pid_t?, frontmostOnly: Bool,
                                resolve: (Holder) -> (app: String, bundleID: String?, ownerPID: pid_t)) -> String? {
        for holder in holders where holder.pid != ownPID && !ignore.contains(holder.processName) {
            let r = resolve(holder)
            if r.ownerPID == ownPID || r.bundleID.map(ignore.contains) == true { continue }
            if frontmostOnly && r.ownerPID != frontmostPID { continue }
            return r.app
        }
        return nil
    }

    @MainActor private static var cached: (at: TimeInterval, value: [pid_t: [[String: Any]]])?

    /// One IOKit read shared by every signal in a tick (video and sharing both poll it).
    @MainActor static func snapshot() -> [pid_t: [[String: Any]]] {
        let now = ProcessInfo.processInfo.systemUptime
        if let c = cached, now - c.at < 1 { return c.value }
        let value = copyByProcess()
        cached = (now, value)
        return value
    }

    /// Live `IOPMCopyAssertionsByProcess`; empty on failure.
    static func copyByProcess() -> [pid_t: [[String: Any]]] {
        var ref: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&ref) == kIOReturnSuccess, let dict = ref?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [:] }
        return Dictionary(dict.map { ($0.key.int32Value, $0.value) }, uniquingKeysWith: +)
    }
}
