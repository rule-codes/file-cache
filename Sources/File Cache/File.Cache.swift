public import Byte
public import Environment
public import File_System
import IETF_RFC_1950
import NIST_FIPS_180
public import Thread

extension File {
    public struct Cache: Sendable {
        public let directory: File.Directory

        public let limit: Limit?

        let ledger: Ledger

        public init(_ directory: File.Directory, limit: Limit? = nil) {
            self.directory = directory
            self.limit = limit
            self.ledger = Ledger()
        }
    }
}

extension File.Cache {
    public func bytes(for key: Key) -> [Byte]? {
        let file = file(for: key)
        let payload: [Byte]?
        do throws(File.System.Read.Full.Error) {
            payload = Self.payload(try file.read.bytes(), key: key)
        } catch {
            return nil
        }
        if payload != nil { Self.used(file) }
        return payload
    }

    public func keep(_ bytes: [Byte], for key: Key) throws(Error) {
        let file = file(for: key)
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
        Self.used(file)
        if let limit = bound(), ledger.kept(entry.count, within: limit) { ledger.trimmed(trimmed(to: limit)) }
    }

    func file(for key: Key) -> File {
        do throws(File.Path.Component.Error) {
            return directory[try File.Path.Component(key.hex + ".entry")]
        } catch {
            return File(directory.path / "unnamed.entry")
        }
    }
}

extension File.Cache {
    static let format: UInt64 = 1

    static let magic: [Byte] = "FILECACH".utf8.map(Byte.init(bitPattern:))

    static func header(_ key: Key) -> Int {
        8 + 8 + key.digest.bytes.count + 8 + 8
    }

    static func number(_ value: UInt64, into bytes: inout [Byte]) {
        for index in 0..<8 {
            bytes.append(Byte(bitPattern: UInt8(truncatingIfNeeded: value >> (8 * UInt64(index)))))
        }
    }

    static func number(_ bytes: [Byte], at offset: Int) -> UInt64 {
        bytes.dropFirst(offset).prefix(8).reversed().reduce(0) { $0 << 8 | UInt64($1.bitPattern) }
    }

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

    static func payload(_ entry: [Byte], key: Key) -> [Byte]? {
        let digest = key.digest.bytes
        let header = header(key)
        let rest = entry.dropFirst(header)
        guard entry.count >= header,
            entry.starts(with: magic),
            number(entry, at: 8) == format,
            entry.dropFirst(16).starts(with: digest),
            number(entry, at: 16 + digest.count) == UInt64(rest.count)
        else { return nil }
        let payload = Array(rest)
        guard number(entry, at: 24 + digest.count) == UInt64(IETF.RFC.`1950`.Adler32.checksum(payload)) else { return nil }
        return payload
    }
}

extension File.Cache {
    public func bytes(for key: Key, on pool: Thread.Pool) async -> [Byte]? {
        do throws(Thread.Pool.Error) {
            return try await pool.run { [self] () -> [Byte]? in bytes(for: key) }
        } catch {
            return nil
        }
    }

    public func keep(_ bytes: [Byte], for key: Key, on pool: Thread.Pool) async throws(Error) {
        do throws(Either<Thread.Pool.Error, Error>) {
            try await pool.run { [self] () throws(Error) in try keep(bytes, for: key) }
        } catch {
            switch error {
            case .left(let refused): throw .pool(refused)
            case .right(let failed): throw failed
            }
        }
    }
}

extension File.Cache {
    func bound() -> Int? {
        switch limit {
        case nil:
            return nil

        case .bytes(let bytes):
            return bytes

        case .leaving(let reserve):
            let free: UInt64
            do throws(Kernel.File.System.Stats.Error) {
                free = try directory.stat.available
            } catch {
                return nil
            }
            return Self.bound(held: ledger.held, free: free, reserve: reserve)
        }
    }

    static func bound(held: Int, free: UInt64, reserve: Int) -> Int {
        Int(clamping: Swift.max(Int128(held) + Int128(free) - Int128(reserve), 0))
    }
}

extension File.Cache {
    #if !os(WASI)
        public static func directory(_ name: Swift.String) -> File.Directory? {
            Self.directory(name) { Environment.read($0) }
        }
    #endif

    public static func directory(_ name: Swift.String, in environment: Environment.Snapshot) -> File.Directory? {
        Self.directory(name) { environment[$0] }
    }

    static func directory(_ name: Swift.String, reading value: (Swift.String) -> Swift.String?) -> File.Directory? {
        func given(_ key: Swift.String) -> Swift.String? {
            value(key).flatMap { $0.isEmpty ? nil : $0 }
        }
        func joined(_ base: Swift.String, _ infix: Swift.String) -> Swift.String {
            var path = Swift.String()
            path.reserveCapacity(base.utf8.count + infix.utf8.count + name.utf8.count)
            path += base
            path += infix
            path += name
            return path
        }
        #if canImport(Darwin)
            let path = given("HOME").map { joined($0, "/Library/Caches/") }
        #else
            let path = given("XDG_CACHE_HOME").map { joined($0, "/") } ?? given("HOME").map { joined($0, "/.cache/") }
        #endif
        guard let path else { return nil }
        do throws(Path::Path.Error) {
            return try File.Directory(validating: path)
        } catch {
            return nil
        }
    }
}

extension File.Cache {
    static func used(_ file: File) {
        let now = Time.Instant.realtime()
        do throws(Kernel.File.Times.Error) {
            try Kernel.File.Times.set(access: now, modification: now, at: file.path.view)
        } catch {}
    }

    func trimmed(to limit: Int) -> Int {
        let entries: [File.Directory.Entry]
        do throws(File.Directory.Contents.Error) {
            entries = try File.Directory.Contents.list(at: directory)
        } catch {
            return 0
        }
        var files: [(path: File.Path, size: Int, used: Time.Instant)] = []
        for path in entries.compactMap(\.validPath) where path.string.hasSuffix(".entry") {
            do throws(Kernel.File.Stats.Error) {
                let info = try File.System.Stat.info(at: path)
                files.append((path, Int(info.size.underlying), info.times.modification))
            } catch {
                continue
            }
        }
        return Self.trimmed(files, to: limit) { path in
            do throws(File.System.Delete.Error) {
                try File(path).delete.existing()
                return true
            } catch {
                return false
            }
        }
    }

    static func trimmed(
        _ files: [(path: File.Path, size: Int, used: Time.Instant)],
        to limit: Int,
        removing remove: (File.Path) -> Bool
    ) -> Int {
        var total = files.reduce(Int128.zero) { $0 &+ Int128($1.size) }
        guard total > limit else { return Int(clamping: total) }
        let goal = limit / 10 * 9
        for file in files.sorted(by: { $0.used < $1.used }) {
            guard total > goal else { break }
            if remove(file.path) { total &-= Int128(file.size) }
        }
        return Int(clamping: total)
    }
}
