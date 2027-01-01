public import Byte
public import NIST_FIPS_180

extension File.Cache {
    public struct Key: Sendable, Hashable {
        public let digest: NIST.FIPS.`180`.Digest

        public init(digest: NIST.FIPS.`180`.Digest) {
            self.digest = digest
        }
    }
}

extension File.Cache.Key {
    public init(_ edition: File.Cache.Edition, of bytes: [Byte]) {
        let system = Kernel.Name.current.map { "\($0.system) \($0.release) \($0.machine)" } ?? ""
        self.init(edition, of: bytes, on: system)
    }

    init(_ edition: File.Cache.Edition, of bytes: [Byte], on system: Swift.String) {
        var hasher = NIST.FIPS.`180`.SHA256.Hasher()
        hasher.update(NIST.FIPS.`180`.SHA256.digest(edition.digest.bytes).bytes)
        hasher.update(NIST.FIPS.`180`.SHA256.digest([Byte](utf8: system)).bytes)
        hasher.update(bytes)
        self.init(digest: hasher.finalize())
    }

    public var hex: Swift.String { digest.hex }
}
