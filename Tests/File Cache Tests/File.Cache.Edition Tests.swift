import Byte
import File_Cache_Edition_Build
import File_System_Test_Support
import NIST_FIPS_180
import Testing

@testable import File_Cache

@Suite struct `File.Cache.Edition Tests` {
    typealias Build = File.Cache.Edition.Build

    static let temporary = File.Directory.Temporary.Scope(prefix: "file-cache-edition-tests")

    static func edition(_ text: Swift.String) -> File.Cache.Edition {
        File.Cache.Edition(digest: NIST.FIPS.`180`.SHA256.digest([Byte](utf8: text)))
    }

    @Test func `the build writes the edition of a target into it, and none where the native build system builds it`() {
        let native = CommandLine.arguments.contains { $0.contains(/\/[^\/-]+-[^\/-]+-[^\/]+\/(debug|release)\//) }
        #expect((File.Cache.Edition.target == nil) == native)
    }

    @Test func `a changed file, another name, another fact and contents that moved each give another edition`() throws {
        try Self.temporary { directory in
            let one = File(directory.path / "one.swift")
            let two = File(directory.path / "two.swift")
            func edition(_ first: Swift.String, _ second: Swift.String, name: Swift.String = "A/one.swift", fact: Swift.String = "compiler 1") throws -> File.Cache.Edition? {
                try one.write.atomic([Byte](utf8: first).span)
                try two.write.atomic([Byte](utf8: second).span)
                return try Build.edition(listed: "fact\t\(fact)\nfile\t\(name)\t\(one.path.string)\nfile\tA/two.swift\t\(two.path.string)")
            }
            let first = try #require(try edition("let a = 1", "let b = 2"))
            #expect(try edition("let a = 1", "let b = 2") == first)
            let others = [
                try edition("let a = 3", "let b = 2"),
                try edition("let b = 2", "let a = 1"),
                try edition("let a = 1l", "et b = 2"),
                try edition("let a = 1", "let b = 2", name: "B/one.swift"),
                try edition("let a = 1", "let b = 2", fact: "compiler 2"),
            ]
            #expect(Set(others + [first]).count == 6)
        }
    }

    @Test func `where no edition is true of the program, none is written`() throws {
        #expect(try Build.edition(listed: "none") == nil)
        #expect(Build.source(stating: nil, as: .target(joining: [])).contains("static let target: Self? = nil"))
        #expect(Build.source(stating: nil, as: .target(joining: ["Part0"])).contains("static let target: Self? = nil"))
        let edition = Self.edition("a")
        #expect(Build.source(stating: edition, as: .target(joining: [])).contains("static let target: Self? = Self(hex: \"\(edition.digest.hex)\")"))
        #expect(File.Cache.Edition(hex: edition.digest.hex) == edition)
        #expect(File.Cache.Edition(hex: "no digest") == nil)
    }

    @Test func `a part states its own edition, and the target joins every part to its own`() {
        let edition = Self.edition("a")
        let value = "Self(hex: \"\(edition.digest.hex)\")"
        #expect(Build.source(stating: edition, as: .part("Part1")).contains("static let targetPart1: Self? = \(value)"))
        let target = Build.source(stating: edition, as: .target(joining: ["Part0", "Part1"]))
        #expect(target.contains("([targetPart0, targetPart1] as [Self?])"))
        #expect(target.contains(".reduce(\(value))"))
    }

    @Test func `a build step is a part with its name or the target with its parts, and nothing else`() {
        #expect(Build.Role(["part", "Part0"][...]) == .part("Part0"))
        #expect(Build.Role(["target"][...]) == .target(joining: []))
        #expect(Build.Role(["target", "Part0", "Part1"][...]) == .target(joining: ["Part0", "Part1"]))
        #expect(Build.Role(["part"][...]) == nil)
        #expect(Build.Role(["other"][...]) == nil)
    }

    @Test func `a build step writes the source of its role to the file it is given, and stops without one`() throws {
        try Self.temporary { directory in
            let listing = File(directory.path / "listing")
            let source = File(directory.path / "Edition.swift")
            try listing.write.atomic([Byte](utf8: "none").span)
            try Build.run(["tool", listing.path.string, source.path.string, "part", "Part0"])
            let written = Swift.String(decoding: try source.read.bytes(), as: UTF8.self)
            #expect(written == Build.source(stating: nil, as: .part("Part0")))
            #expect(throws: Build.Error.self) { try Build.run(["tool", listing.path.string, source.path.string]) }
        }
    }

    @Test func `a listing that cannot be read, or holds another line, stops the build`() {
        #expect(throws: Build.Error.self) { try Build.edition(listed: "file\tA/gone.swift\t/no/such/file.swift") }
        #expect(throws: Build.Error.self) { try Build.edition(listed: "something") }
    }

    @Test func `the same description under another edition, or on another system, is another key`() {
        let what = [Byte](utf8: "a note")
        let keys = [
            File.Cache.Key(Self.edition("a"), of: what, on: "one"),
            File.Cache.Key(Self.edition("b"), of: what, on: "one"),
            File.Cache.Key(Self.edition("a"), of: what, on: "two"),
            File.Cache.Key(Self.edition("a"), of: [Byte](utf8: "another note"), on: "one"),
            File.Cache.Key(Self.edition("a").joined(with: Self.edition("b")), of: what, on: "one"),
            File.Cache.Key(Self.edition("b").joined(with: Self.edition("a")), of: what, on: "one"),
        ]
        #expect(Set(keys).count == keys.count)
        #expect(File.Cache.Key(Self.edition("a"), of: what) == File.Cache.Key(Self.edition("a"), of: what))
    }
}
