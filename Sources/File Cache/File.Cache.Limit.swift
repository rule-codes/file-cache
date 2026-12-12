extension File.Cache {
    public enum Limit: Sendable, Hashable {
        case bytes(Int)

        case leaving(Int)
    }
}

extension File.Cache.Limit: ExpressibleByIntegerLiteral {
    public init(integerLiteral bytes: Int) {
        self = .bytes(bytes)
    }
}
