import File_Cache

extension File.Cache.Edition.Build {
    package enum Role: Equatable {
        case part(Swift.String)
        case target(joining: [Swift.String])
    }
}

extension File.Cache.Edition.Build.Role {
    package init?(_ arguments: ArraySlice<Swift.String>) {
        switch (arguments.first, arguments.count) {
        case ("part", 2):
            self = .part(arguments[arguments.startIndex + 1])

        case ("target", _):
            self = .target(joining: Swift.Array(arguments.dropFirst()))

        default:
            return nil
        }
    }
}
