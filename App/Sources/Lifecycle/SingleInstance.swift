import Foundation
import os

enum SingleInstance {
    enum Outcome { case acquired, alreadyRunning, failed }

    /// Takes `<support>/gaze.lock` (spec §10). Call before anything reads or writes state.
    /// The descriptor is never closed: the lock lives exactly as long as the process. O_CLOEXEC keeps it out of child processes.
    static func acquire() -> Outcome {
        let log = Logger(category: "lifecycle")
        let path = Paths.support.appending(path: "gaze.lock").path
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard fd >= 0 else {
            let e = errno
            log.error("lock open failed: errno \(e, privacy: .public) \(String(cString: strerror(e)), privacy: .public)")
            return .failed
        }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let e = errno
            if e == EWOULDBLOCK { log.info("another instance holds the lock; exiting"); return .alreadyRunning }
            log.error("flock failed: errno \(e, privacy: .public) \(String(cString: strerror(e)), privacy: .public)")
            return .failed
        }
        return .acquired
    }
}
