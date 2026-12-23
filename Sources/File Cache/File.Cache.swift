public import Byte
public import Environment
public import File_System
import IETF_RFC_1950
import NIST_FIPS_180_4
public import Thread

#if !os(Windows)
    import ISO_9945_Kernel_Time
#endif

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

    func file(for key: Key) -> File? {
        do throws(File.Path.Component.Error) {
            return directory[try File.Path.Component(key.hex + ".entry")]
        } catch {
            return nil
        }
    }
}

extension File.Cache {
    static let format: UInt64 = 1

    static let magic: [Byte] = Array("FILECACH".utf8).map(Byte.init(bitPattern:))

    static func header(_ key: Key) -> Int {
        8 + 8 + key.digest.bytes.count + 8 + 8
    }

    static func number(_ value: UInt64, into bytes: inout [Byte]) {
        for index in 0..<8 {
            bytes.append(Byte(bitPattern: UInt8(truncatingIfNeeded: value >> (8 * UInt64(index)))))
        }
    }

    static func number(_ bytes: [Byte], at offset: Int) -> UInt64 {
        var value: UInt64 = 0
        for index in (0..<8).reversed() {
            value = value << 8 | UInt64(bytes[offset + index].bitPattern)
        }
        return value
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
        guard entry.count >= header,
            entry[0..<8].elementsEqual(magic),
            number(entry, at: 8) == format,
            entry[16..<(16 + digest.count)].elementsEqual(digest),
            number(entry, at: 16 + digest.count) == UInt64(entry.count - header)
        else { return nil }
        let payload = Array(entry[header...])
        guard number(entry, at: 24 + digest.count) == UInt64(IETF.RFC.`1950`.Adler32.checksum(payload)) else { return nil }
        return payload
    }
}

extension File.Cache {
    public func bytes(for key: Key, on pool: Thread.Pool) async -> [Byte]? {
        guard let file = file(for: key) else { return nil }
        let entry: [Byte]?
        do throws(Thread.Pool.Error) {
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
        do throws(Thread.Pool.Error) {
            try await pool.run { Self.used(file) }
        } catch {}
        return payload
    }

    public func keep(_ bytes: [Byte], for key: Key, on pool: Thread.Pool) async throws(Error) {
        guard let file = file(for: key) else { return }
        let entry = Self.entry(bytes, key: key)
        let count = entry.count
        let directory = directory
        do throws(Either<Thread.Pool.Error, Error>) {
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
        do throws(Thread.Pool.Error) {
            left = try await pool.run { [self] in trimmed(to: limit) }
        } catch {
            left = 0
        }
        ledger.trimmed(left)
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
        #if !os(Windows)
            let now = Time.Instant.realtime()
            do throws(Kernel.File.Times.Error) {
                try Kernel.File.Times.set(access: now, modification: now, at: file.path.view)
            } catch {}
        #endif
    }

    func trimmed(to limit: Int) -> Int {
        let entries: [File.Directory.Entry]
        do throws(File.Directory.Contents.Error) {
            entries = try File.Directory.Contents.list(at: directory)
        } catch {
            return 0
        }
        var files: [(path: File.Path, size: Int, used: Time.Instant)] = []
        for entry in entries where Swift.String(entry.name)?.hasSuffix(".entry") == true {
            guard let path = entry.validPath else { continue }
            do throws(Kernel.File.Stats.Error) {
                let info = try File.System.Stat.info(at: path)
                files.append((path, Int(info.size.underlying), info.times.modification))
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
                try File(file.path).delete.existing()
                total -= file.size
            } catch {
                continue
            }
        }
        return total
    }
}
