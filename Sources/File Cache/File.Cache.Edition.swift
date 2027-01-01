public import NIST_FIPS_180

extension File.Cache {
    public struct Edition: Sendable, Hashable {
        public let digest: NIST.FIPS.`180`.Digest

        public init(digest: NIST.FIPS.`180`.Digest) {
            self.digest = digest
        }
    }
}

extension File.Cache.Edition {
    public init?(hex: Swift.String) {
        guard let digest = NIST.FIPS.`180`.Digest(hex: hex) else { return nil }
        self.init(digest: digest)
    }

    public func joined(with other: Self) -> Self {
        Self(digest: NIST.FIPS.`180`.SHA256.digest(digest.bytes + other.digest.bytes))
    }
}
