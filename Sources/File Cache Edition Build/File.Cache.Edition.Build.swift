import Byte
package import File_Cache
import NIST_FIPS_180

extension File.Cache.Edition {
    package enum Build {}
}

extension File.Cache.Edition.Build {
    package static func run(_ arguments: [Swift.String]) throws(Error) {
        guard arguments.count >= 4, let role = Role(arguments[3...]) else { throw .arguments }
        let listing = try read(try path(arguments[1]))
        let edition = try edition(listed: Swift.String(decoding: listing, as: UTF8.self))
        let file = File(try path(arguments[2]))
        do throws(File.System.Write.Atomic.Error) {
            try file.write.atomic([Byte](utf8: source(stating: edition, as: role)).span)
        } catch {
            throw .write(error)
        }
    }
}

extension File.Cache.Edition.Build {
    static func path(_ argument: Swift.String) throws(Error) -> File.Path {
        do throws(Path::Path.Error) {
            return try File.Path(validating: argument)
        } catch {
            throw .path(argument)
        }
    }

    static func read(_ path: File.Path) throws(Error) -> [Byte] {
        do throws(File.System.Read.Full.Error) {
            return try File(path).read.bytes()
        } catch {
            throw .read(path, error)
        }
    }

    package static func edition(listed listing: Swift.String) throws(Error) -> File.Cache.Edition? {
        var hasher = NIST.FIPS.`180`.SHA256.Hasher()
        for line in listing.split(separator: "\n") {
            let fields = line.split(separator: "\t").map(Swift.String.init)
            switch (fields.first, fields.count) {
            case ("none", 1):
                return nil

            case ("fact", 2):
                hasher.update(NIST.FIPS.`180`.SHA256.digest([Byte](utf8: fields[1])).bytes)

            case ("file", 3):
                hasher.update(NIST.FIPS.`180`.SHA256.digest([Byte](utf8: fields[1])).bytes)
                hasher.update(NIST.FIPS.`180`.SHA256.digest(try read(try path(fields[2]))).bytes)

            default:
                throw .line(Swift.String(line))
            }
        }
        return File.Cache.Edition(digest: hasher.finalize())
    }

    package static func source(stating edition: File.Cache.Edition?, as role: Role) -> Swift.String {
        let value = edition.map { "Self(hex: \"\($0.digest.hex)\")" } ?? "nil"
        let declaration =
            switch role {
            case .part(let name):
                "static let target\(name): Self? = \(value)"

            case .target(let parts) where edition == nil || parts.isEmpty:
                "static let target: Self? = \(value)"

            case .target(let parts):
                """
                static let target: Self? = ([\(parts.map { "target\($0)" }.joined(separator: ", "))] as [Self?])
                            .reduce(\(value)) { whole, part in part.flatMap { whole?.joined(with: $0) } }
                """
            }
        return """
            #if canImport(File_Cache)
                import File_Cache

                extension File.Cache.Edition {
                    \(declaration)
                }
            #endif

            """
    }
}
