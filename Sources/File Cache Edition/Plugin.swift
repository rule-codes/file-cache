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
        let output = context.pluginWorkDirectoryURL.appending(path: "File.Cache.Edition+Target.swift")
        let listing = context.pluginWorkDirectoryURL.appending(path: "Listing.txt")
        var lines: Set<String> = []
        var files: Set<URL> = []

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
