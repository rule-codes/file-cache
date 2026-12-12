import File_System
import Lock

extension File.Cache {
    final class Ledger: Sendable {
        let count = Lock(Count())
    }
}

extension File.Cache.Ledger {
    func kept(_ bytes: Int, within limit: Int) -> Bool {
        count.withLock { count in
            if count.trimming {
                count.pending += bytes
                return false
            }
            if let known = count.held, known + bytes <= limit {
                count.held = known + bytes
                return false
            }
            count.trimming = true
            count.pending = 0
            return true
        }
    }

    var held: Int {
        count.withLock { $0.held ?? 0 }
    }

    func trimmed(_ left: Int) {
        count.withLock { count in
            count.held = left + count.pending
            count.trimming = false
            count.pending = 0
        }
    }
}
