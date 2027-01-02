extension Plugin {
    enum Error: Swift.Error {
        case tool(any Swift.Error)
        case compiler(any Swift.Error)
        case files(any Swift.Error)
        case listing(any Swift.Error)
    }
}
