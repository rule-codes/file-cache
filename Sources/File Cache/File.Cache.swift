public import Byte
public import Environment
import FIPS_180_4_Digest
public import File_System
import RFC_1950
public import Thread_Pool

#if !os(Windows)
    import ISO_9945_Kernel_Time
#endif

extension File {
    /// Bytes kept in a directory under keys, one file an entry, to be read back by a later run instead of being
    /// made again. It is a cache: an entry may be missing, cut short, damaged or replaced at any time, and each of
    /// those is a miss, never an error.
    public struct Cache: Sendable {
        /// Where the entries are kept; made when the first is kept.
        public let directory: File.Directory

        /// How much the entries' files may hold together before the least recently used are removed, or nil to
        /// remove none.
        public let limit: Limit?

        /// What this value and its copies know of the bytes the entries hold.
        let ledger: Ledger

        public init(_ directory: File.Directory, limit: Limit? = nil) {
            self.directory = directory
            self.limit = limit
            self.ledger = Ledger()
        }
    }
}

extension File.Cache {
    /// The bytes kept under a key, or nil when there are none, or the entry is cut short, damaged or of another
    /// key.
    public func bytes(for key: Key) -> [Byte]? {
        guard let file = file(for: key) else { return nil }
        let payload: [Byte]?
        do throws(File.System.Read.Full.Error) {
            payload = Self.payload(try file.read.bytes(), key: key)
        } catch {
            return nil
        }
        if payload != nil { Self.used(file) }
        return payload
    }

    /// Keeps bytes under a key, replacing what was there: written whole under a temporary name, then renamed into
    /// place, without waiting for the disk.
    public func keep(_ bytes: [Byte], for key: Key) throws(Error) {
        guard let file = file(for: key) else { return }
        do throws(File.System.Create.Directory.Error) {
            try directory.create.recursive()
        } catch {
            throw .directory(error)
        }
        let entry = Self.entry(bytes, key: key)
        do throws(File.System.Write.Atomic.Error) {
            try file.write.atomic(entry.span, options: .init(durability: .none))
        } catch {
            throw .write(error)
        }
        if let limit = bound(), ledger.kept(entry.count, within: limit) { ledger.trimmed(trimmed(to: limit)) }
    }

    /// The entry's file: its key in hex, then `.entry`.
    func file(for key: Key) -> File? {
        do throws(File.Path.Component.Error) {
            return directory[try File.Path.Component(key.hex + ".entry")]
        } catch {
            return nil
        }
    }
}

extension File.Cache {
    /// The entries' format, which every entry states after the magic: raised whenever the layout of an entry
    /// changes, so entries of an earlier format are simply missed.
    static let format: UInt64 = 1

    /// The start of every entry.
    static let magic: [Byte] = Array("FILECACH".utf8).map(Byte.init(bitPattern:))

    /// The bytes before the payload of an entry under a key: the magic, the format, the key's digest, the
    /// payload's length and its Adler-32; 64 for a SHA-256 key.
    static func header(_ key: Key) -> Int {
        8 + 8 + key.digest.bytes.count + 8 + 8
    }

    static func number(_ value: UInt64, into bytes: inout [Byte]) {
        (0..<8).forEach { index in
            bytes.append(Byte(bitPattern: UInt8(truncatingIfNeeded: value >> (8 * UInt64(index)))))
        }
    }

    static func number(_ bytes: [Byte], at offset: Int) -> UInt64 {
        var value: UInt64 = 0
        (0..<8).reversed().forEach { index in
            value = value << 8 | UInt64(bytes[offset + index].bitPattern)
        }
        return value
    }

    /// An entry: the header, then the payload.
    static func entry(_ payload: [Byte], key: Key) -> [Byte] {
        var entry: [Byte] = []
        entry.reserveCapacity(header(key) + payload.count)
        entry.append(contentsOf: magic)
        number(format, into: &entry)
        entry.append(contentsOf: key.digest.bytes)
        number(UInt64(payload.count), into: &entry)
        number(UInt64(IETF.RFC.`1950`.Adler32.checksum(payload)), into: &entry)
        entry.append(contentsOf: payload)
        return entry
    }

    /// The payload of an entry, or nil when it is not a whole entry of this key.
    static func payload(_ entry: [Byte], key: Key) -> [Byte]? {
        let digest = key.digest.bytes
        let header = header(key)
        guard entry.count >= header,
            Array(entry[0..<8]) == magic,
            number(entry, at: 8) == format,
            Array(entry[16..<(16 + digest.count)]) == digest,
            number(entry, at: 16 + digest.count) == UInt64(entry.count - header)
        else { return nil }
        let payload = Array(entry[header...])
        guard number(entry, at: 24 + digest.count) == UInt64(IETF.RFC.`1950`.Adler32.checksum(payload)) else { return nil }
        return payload
    }
}

extension File.Cache {
    /// `bytes(for:)`, with the file read on a thread of `pool`, so that no thread of the cooperative pool waits for
    /// the disk; nil also when the pool cannot take the read.
    public func bytes(for key: Key, on pool: Kernel.Thread.Pool) async -> [Byte]? {
        guard let file = file(for: key) else { return nil }
        let entry: [Byte]?
        do throws(Kernel.Thread.Pool.Error) {
            entry = try await pool.run { () -> [Byte]? in
                do throws(File.System.Read.Full.Error) {
                    return try file.read.bytes()
                } catch {
                    return nil
                }
            }
        } catch {
            return nil
        }
        guard let entry, let payload = Self.payload(entry, key: key) else { return nil }
        do throws(Kernel.Thread.Pool.Error) {
            try await pool.run { Self.used(file) }
        } catch {}
        return payload
    }

    /// `keep(_:for:)`, with the directory made, the entry written and, past the limit, the entries counted and
    /// removed on threads of `pool`; the entry itself is made by the caller.
    public func keep(_ bytes: [Byte], for key: Key, on pool: Kernel.Thread.Pool) async throws(Error) {
        guard let file = file(for: key) else { return }
        let entry = Self.entry(bytes, key: key)
        let count = entry.count
        let directory = directory
        do throws(Either<Kernel.Thread.Pool.Error, Error>) {
            try await pool.run { () throws(Error) in
                do throws(File.System.Create.Directory.Error) {
                    try directory.create.recursive()
                } catch {
                    throw .directory(error)
                }
                do throws(File.System.Write.Atomic.Error) {
                    try file.write.atomic(entry.span, options: .init(durability: .none))
                } catch {
                    throw .write(error)
                }
            }
        } catch {
            switch error {
            case .left(let refused): throw .pool(refused)
            case .right(let failed): throw failed
            }
        }
        guard let limit = bound(), ledger.kept(count, within: limit) else { return }
        let left: Int
        do throws(Kernel.Thread.Pool.Error) {
            left = try await pool.run { [self] in trimmed(to: limit) }
        } catch {
            left = 0
        }
        ledger.trimmed(left)
    }
}

extension File.Cache {
    /// The bytes the entries may hold now: the limit's bytes, or for `leaving`, what the entries are known to hold
    /// plus what the disk has free, less the bytes to leave; nil for no limit, or a disk whose free space cannot be
    /// read.
    func bound() -> Int? {
        switch limit {
        case nil:
            return nil

        case .bytes(let bytes):
            return bytes

        case .leaving(let reserve):
            #if os(Windows)
                return nil
            #else
                let free: UInt64
                do throws(Kernel.File.System.Stats.Error) {
                    free = try directory.stat.available
                } catch {
                    return nil
                }
                return Swift.max(ledger.held + Int(clamping: free) - reserve, 0)
            #endif
        }
    }
}

extension File.Cache {
    #if !os(WASI)
        /// The directory `name` names in the user's caches, as the process's environment gives them now.
        public static func directory(_ name: Swift.String) -> File.Directory? {
            Self.directory(name, in: .current())
        }
    #endif

    /// The directory `name` names in the user's caches as an environment gives them: under `$HOME/Library/Caches`
    /// on Apple platforms, and elsewhere under `$XDG_CACHE_HOME`, or `$HOME/.cache` where that is unset or empty.
    /// Nil where no home is known, a variable that is empty counting as unset, or where the path is not valid.
    public static func directory(_ name: Swift.String, in environment: Environment.Snapshot) -> File.Directory? {
        func given(_ key: Swift.String) -> Swift.String? {
            environment[key].flatMap { $0.isEmpty ? nil : $0 }
        }
        #if canImport(Darwin)
            let base = given("HOME").map { $0 + "/Library/Caches" }
        #else
            let base = given("XDG_CACHE_HOME") ?? given("HOME").map { $0 + "/.cache" }
        #endif
        guard let base else { return nil }
        do throws(Path::Path.Error) {
            return try File.Directory(validating: base + "/" + name)
        } catch {
            return nil
        }
    }
}

extension File.Cache {
    /// Marks an entry as just used, by setting its times to now, so that it is removed after those used before it.
    static func used(_ file: File) {
        #if !os(Windows)
            let now = ISO.`9945`.Kernel.Time.realtime()
            do throws(Kernel.File.Times.Error) {
                try Kernel.File.Times.set(access: now, modification: now, at: file.path.view)
            } catch {}
        #endif
    }

    /// Counts the bytes of the entries' files and, past the limit, removes entries from the least recently used
    /// (kept or read) on until they hold at most nine tenths of it; gives the bytes left. Other files in the
    /// directory are neither counted nor removed. An entry another process removes meanwhile is skipped.
    func trimmed(to limit: Int) -> Int {
        let entries: [File.Directory.Entry]
        do throws(File.Directory.Contents.Error) {
            entries = try File.Directory.Contents.list(at: directory)
        } catch {
            return 0
        }
        var files: [(path: File.Path, size: Int, used: Kernel.Time)] = []
        for entry in entries where Swift.String(entry.name)?.hasSuffix(".entry") == true {
            guard let path = entry.pathIfValid else { continue }
            do throws(Kernel.File.Stats.Error) {
                let info = try File.System.Stat.info(at: path)
                files.append((path, Int(info.size.underlying), info.modificationTime))
            } catch {
                continue
            }
        }
        var total = files.reduce(0) { $0 + $1.size }
        guard total > limit else { return total }
        let goal = limit / 10 * 9
        for file in files.sorted(by: { $0.used < $1.used }) {
            guard total > goal else { break }
            do throws(File.System.Delete.Error) {
                try File(file.path).delete.ifExists()
                total -= file.size
            } catch {
                continue
            }
        }
        return total
    }
}
