extension File.Cache {
    public enum Limit: Sendable, Hashable {
        case bytes(Int)

        case leaving(Int)
    }
}
