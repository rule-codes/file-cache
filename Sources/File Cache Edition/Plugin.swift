import Foundation
import PackagePlugin

@main struct Plugin: BuildToolPlugin {
}

extension Plugin {
    func createBuildCommands(context: PluginContext, target: any Target) throws(Error) -> [Command] {
        let tool: URL
        do {
            tool = try context.tool(named: "File Cache Edition Tool").url
        } catch {
            throw .tool(error)
        }
        var facts: Set<String> = []
        var sources: [String: URL] = [:]
        var inputs: [URL] = []

        var compiler: URL?
        if !tool.lastPathComponent.hasSuffix("-tool") {
            do {
                compiler = try context.tool(named: "swiftc").url
            } catch {
                compiler = nil
            }
        }
        if let compiler {
            let real = compiler.resolvingSymlinksInPath()
            let attributes: [FileAttributeKey: Any]
            do {
                attributes = try FileManager.default.attributesOfItem(atPath: real.path)
            } catch {
                throw .compiler(error)
            }
            let size = attributes[.size] as? Int ?? 0
            let changed = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            facts.insert("fact\tcompiler \(real.path) \(size) \(changed)")
            inputs.append(real)
            for each in [target] + target.recursiveTargetDependencies {
                for (name, file) in try Self.files(of: each) {
                    sources["\(each.name)/\(name)"] = file
                }
                if let swift = each as? SwiftSourceModuleTarget {
                    facts.insert("fact\tconditions \(swift.name) \(swift.compilationConditions.sorted())")
                }
                if let clang = each as? ClangSourceModuleTarget {
                    facts.insert("fact\tdefinitions \(clang.name) \(clang.preprocessorDefinitions.sorted())")
                }
            }
        } else {
            facts.insert("none")
        }

        let named = sources.sorted { $0.key < $1.key }
        var commands: [Command] = []
        var parts: [String] = []
        for start in stride(from: 0, to: named.count, by: Self.filesInAPart) {
            let files = named[start..<min(start + Self.filesInAPart, named.count)]
            let part = "Part\(parts.count)"
            parts.append(part)
            commands.append(
                try Self.command(
                    "Edition of \(target.name), \(part)",
                    tool: tool,
                    in: context.pluginWorkDirectoryURL,
                    suffix: ".\(part)",
                    lines: files.map { "file\t\($0.key)\t\($0.value.path)" },
                    inputs: files.map(\.value),
                    arguments: ["part", part]
                )
            )
        }
        commands.append(
            try Self.command(
                "Edition of \(target.name)",
                tool: tool,
                in: context.pluginWorkDirectoryURL,
                suffix: "",
                lines: facts.sorted(),
                inputs: inputs,
                arguments: ["target"] + parts
            )
        )
        return commands
    }

    static var filesInAPart: Int { 64 }

    static func command(
        _ displayName: String,
        tool: URL,
        in directory: URL,
        suffix: String,
        lines: [String],
        inputs: [URL],
        arguments: [String]
    ) throws(Error) -> Command {
        let output = directory.appending(path: "File.Cache.Edition+Target\(suffix).swift")
        let listing = directory.appending(path: "Listing\(suffix).txt")
        let text = lines.joined(separator: "\n")
        let unchanged: Bool
        do {
            unchanged = try String(contentsOf: listing, encoding: .utf8) == text
        } catch {
            unchanged = false
        }
        if !unchanged {
            do {
                try text.write(to: listing, atomically: true, encoding: .utf8)
            } catch {
                throw .listing(error)
            }
        }
        return .buildCommand(
            displayName: displayName,
            executable: tool,
            arguments: [listing.path, output.path] + arguments,
            inputFiles: [listing] + inputs,
            outputFiles: [output]
        )
    }

    static func files(of target: some Target) throws(Error) -> [(name: String, file: URL)] {
        let root =
            switch target {
            case let binary as BinaryArtifactTarget: binary.artifactURL
            default: target.directoryURL
            }
        var found: [(name: String, file: URL)] = []
        do {
            if try root.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                found.append((root.lastPathComponent, root))
            } else if let inside = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles) {
                for case let file as URL in inside where try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                    found.append((String(file.path.dropFirst(root.path.count)), file))
                }
            }
            var folder = root
            while folder.path != "/" {
                folder.deleteLastPathComponent()
                let manifests = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                    .filter { $0.lastPathComponent.hasPrefix("Package") && $0.pathExtension == "swift" }
                guard manifests.isEmpty else { return found + manifests.map { ($0.lastPathComponent, $0) } }
            }
        } catch {
            throw .files(error)
        }
        return found
    }
}
