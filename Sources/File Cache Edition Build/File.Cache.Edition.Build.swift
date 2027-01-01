import Byte
package import File_Cache
import NIST_FIPS_180

extension File.Cache.Edition {
    package enum Build {}
}

extension File.Cache.Edition.Build {
    package static func run(_ arguments: [Swift.String]) throws(Error) {
        guard arguments.count == 3 else { throw .arguments }
        let edition = try edition(listed: Swift.String(decoding: try read(arguments[1]).map(\.bitPattern), as: UTF8.self))
        let file = try file(arguments[2])
        do throws(File.System.Write.Atomic.Error) {
            try file.write.atomic([Byte](utf8: source(stating: edition)).span)
        } catch {
            throw .write(error)
        }
    }
}

extension File.Cache.Edition.Build {
    static func file(_ path: Swift.String) throws(Error) -> File {
        do throws(Path::Path.Error) {
            return File(try File.Path(validating: path))
        } catch {
            throw .path(path)
        }
    }

    static func read(_ path: Swift.String) throws(Error) -> [Byte] {
        let file = try file(path)
        do throws(File.System.Read.Full.Error) {
            return try file.read.bytes()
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
                hasher.update(NIST.FIPS.`180`.SHA256.digest(try read(fields[2])).bytes)

            default:
                throw .line(Swift.String(line))
            }
        }
        return File.Cache.Edition(digest: hasher.finalize())
    }

    package static func source(stating edition: File.Cache.Edition?) -> Swift.String {
        let value = edition.map { "Self(hex: \"\($0.digest.hex)\")" } ?? "nil"
        return """
            #if canImport(File_Cache)
                import File_Cache

                extension File.Cache.Edition {
                    static let target: Self? = \(value)
                }
            #endif

            """
    }
}
