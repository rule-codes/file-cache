import File_Cache
import File_Cache_Edition_Build

@main enum Tool {}

extension Tool {
    static func main() throws(File.Cache.Edition.Build.Error) {
        try File.Cache.Edition.Build.run(CommandLine.arguments)
    }
}
