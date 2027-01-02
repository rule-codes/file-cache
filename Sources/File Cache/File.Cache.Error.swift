public import File_System
public import Thread

extension File.Cache {
    public enum Error: Swift.Error, Equatable {
        case directory(File.System.Create.Directory.Error)

        case write(File.System.Write.Atomic.Error)

        case pool(Thread.Pool.Error)
    }
}

extension File.Cache.Error: Swift.Hashable {}
