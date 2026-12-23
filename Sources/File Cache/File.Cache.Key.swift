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
    public var hex: Swift.String { digest.hex }
}
