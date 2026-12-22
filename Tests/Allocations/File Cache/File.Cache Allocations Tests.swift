#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import File_Cache
    import Testing

    extension Allocations {
        @Test
        func `The directory of a name in the user's caches`() {
            // CEILING: the caches folder, the string it is joined into with the name, and the path the result holds.
            Self.record("File.Cache.directory(_:)", expected: 3) {
                Benchmark.consume(File.Cache.directory("frames"))
            }
        }
    }
#endif
