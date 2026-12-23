#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Byte
    import File_Cache
    import File_System
    import NIST_FIPS_180_4
    import Testing
    import Thread

    extension Allocations {
        // SAFETY: values set up once here; the tests only read them, one at a time, inside the allocation recorder.
        nonisolated(unsafe) static let folder: File.Directory = File.Cache.directory("file-cache-allocations")!

        // SAFETY: as above.
        nonisolated(unsafe) static let cache: File.Cache = File.Cache(Self.folder)

        // SAFETY: as above.
        nonisolated(unsafe) static let key = File.Cache.Key(digest: NIST.FIPS.`180-4`.Digest(bytes: Array(repeating: Byte(bitPattern: 1), count: 32)))

        // SAFETY: as above.
        nonisolated(unsafe) static let payload: [Byte] = [Byte(bitPattern: 1)]

        @Test
        func `The directory of a name in the user's caches`() {
            // CEILING: the caches folder, the string it is joined into with the name, and the path the result holds.
            Self.record("File.Cache.directory(_:)", expected: 3) {
                Benchmark.consume(File.Cache.directory("frames"))
            }
        }

        @Test
        func `A cache holds the count of the bytes it keeps`() {
            let folder = Self.folder
            // CEILING: the one object the result holds, which counts the bytes the cache keeps.
            Self.record("File.Cache.init(_:limit:)", expected: 1) { Benchmark.consume(File.Cache(folder)) }
        }

        @Test
        func `Keeping an entry writes it to its file`() {
            let cache = Self.cache
            let key = Self.key
            let payload = Self.payload
            // CEILING: the entry's name and path, its bytes, and what the file system takes to write them.
            Self.record("File.Cache.keep(_:for:)", expected: 8) {
                do { try cache.keep(payload, for: key) } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Keeping an entry on a pool writes it from a thread of the pool`() async {
            let cache = Self.cache
            let key = Self.key
            let payload = Self.payload
            // CEILING: what keeping an entry takes, and the job handed to the pool.
            await Self.record("File.Cache.keep(_:for:on:)", expected: 16) {
                do { try await cache.keep(payload, for: key, on: Thread.Pool.shared) } catch {}
            }
        }

        @Test
        func `Reading an entry reads it from its file`() {
            let cache = Self.cache
            let key = Self.key
            do { try cache.keep(Self.payload, for: key) } catch {}
            // CEILING: the entry's name and path, the bytes read, and the payload returned.
            Self.record("File.Cache.bytes(for:)", expected: 9) { Benchmark.consume(cache.bytes(for: key)) }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Reading an entry on a pool reads it from a thread of the pool`() async {
            let cache = Self.cache
            let key = Self.key
            do { try cache.keep(Self.payload, for: key) } catch {}
            // CEILING: the entry's name and path, the bytes read and the payload returned, and two jobs handed to the pool.
            await Self.record("File.Cache.bytes(for:on:)", expected: 21) {
                Benchmark.consume(await cache.bytes(for: key, on: Thread.Pool.shared))
            }
        }
    }
#endif
