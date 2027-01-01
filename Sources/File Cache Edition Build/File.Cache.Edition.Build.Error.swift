import Byte
package import File_Cache
import NIST_FIPS_180

extension File.Cache.Edition.Build {
    package enum Error: Swift.Error {
        case arguments
        case line(Swift.String)
        case path(Swift.String)
        case read(Swift.String, File.System.Read.Full.Error)
        case write(File.System.Write.Atomic.Error)
    }
}
