import Addition
import File_System
import Lock

extension File.Cache {
    final class Ledger: Sendable {
        // SAFETY: guards the cache's byte count; the cache is kept from synchronous code as well as from tasks.
        let count = Lock(Count())
    }
}

extension File.Cache.Ledger {
    func kept(_ bytes: Int, within limit: Int) -> Bool {
        count.withLock { count in
            if count.trimming {
                count.pending = Addition.saturating(count.pending, bytes)
                return false
            }
            if let known = count.held {
                let (held, isTooLarge) = Addition.reporting(known, bytes)
                if !isTooLarge, held <= limit {
                    count.held = held
                    return false
                }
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
            count.held = Addition.saturating(left, count.pending)
            count.trimming = false
            count.pending = 0
        }
    }
}
