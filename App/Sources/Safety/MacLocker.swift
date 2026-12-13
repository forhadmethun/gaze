import Foundation
import os

/// Locks the Mac. The private `SACLockScreenImmediate` is resolved at runtime (never linked); if it is
/// missing or fails, or the flag is off, the display is put to sleep, which locks with "require password".
enum MacLocker {
    private static let log = Logger(category: "lock")

    @MainActor static func lock() {
        #if LOCK_MAC
        typealias LockFn = @convention(c) () -> Int32
        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        if let h = dlopen(path, RTLD_LAZY), let sym = dlsym(h, "SACLockScreenImmediate"),
           unsafeBitCast(sym, to: LockFn.self)() == 0 {
            log.info("lock: SACLockScreenImmediate")
            return
        }
        #endif
        log.info("lock: pmset displaysleepnow")
        let p = Process()
        p.executableURL = URL(filePath: "/usr/bin/pmset")
        p.arguments = ["displaysleepnow"]
        try? p.run()
    }
}
