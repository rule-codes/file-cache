import Foundation
import PackagePlugin

@main struct Plugin: BuildToolPlugin {
}

extension Plugin {
    func createBuildCommands(context: PluginContext, target: any Target) throws -> [Command] {
        let tool = try context.tool(named: "File Cache Edition Tool").url
        let output = context.pluginWorkDirectoryURL.appending(path: "File.Cache.Edition+Target.swift")
        let listing = context.pluginWorkDirectoryURL.appending(path: "Listing.txt")
        var lines: Set<String> = []
        var files: Set<URL> = []

        let compiler = tool.lastPathComponent.hasSuffix("-tool") ? nil : try? context.tool(named: "swiftc").url
        if let compiler {
            let real = compiler.resolvingSymlinksInPath()
            let attributes = try FileManager.default.attributesOfItem(atPath: real.path)
            let size = attributes[.size] as? Int ?? 0
            let changed = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            lines.insert("fact\tcompiler \(real.path) \(size) \(changed)")
            files.insert(real)
            for each in [target] + target.recursiveTargetDependencies {
                for (name, file) in try Self.files(of: each) {
                    lines.insert("file\t\(each.name)/\(name)\t\(file.path)")
                    files.insert(file)
                }
                if let swift = each as? SwiftSourceModuleTarget {
                    lines.insert("fact\tconditions \(swift.name) \(swift.compilationConditions.sorted())")
                }
                if let clang = each as? ClangSourceModuleTarget {
                    lines.insert("fact\tdefinitions \(clang.name) \(clang.preprocessorDefinitions.sorted())")
                }
            }
        } else {
            lines.insert("none")
        }

        let text = lines.sorted().joined(separator: "\n")
        if (try? String(contentsOf: listing, encoding: .utf8)) != text {
            try text.write(to: listing, atomically: true, encoding: .utf8)
        }
        return [
            .buildCommand(
                displayName: "Edition of \(target.name)",
                executable: tool,
                arguments: [listing.path, output.path],
                inputFiles: [listing] + files.sorted { $0.path < $1.path },
                outputFiles: [output]
            )
        ]
    }

    static func files(of target: some Target) throws -> [(name: String, file: URL)] {
        let root =
            switch target {
            case let binary as BinaryArtifactTarget: binary.artifactURL
            default: target.directoryURL
            }
        var found: [(name: String, file: URL)] = []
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
        return found
    }
}
