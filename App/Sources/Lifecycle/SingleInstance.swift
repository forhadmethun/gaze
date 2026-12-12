import Foundation

enum SingleInstance {
    /// Takes `<support>/gaze.lock` (spec §10). Call before anything reads or writes state.
    /// The descriptor is never closed: the lock lives exactly as long as the process.
    static func acquire() -> Bool {
        let fd = open(Paths.support.appending(path: "gaze.lock").path, O_CREAT | O_RDWR, 0o644)
        return fd >= 0 && flock(fd, LOCK_EX | LOCK_NB) == 0
    }
}
