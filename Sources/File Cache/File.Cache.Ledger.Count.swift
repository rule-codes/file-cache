extension File.Cache.Ledger {
    struct Count {
        var held: Int?
        var trimming = false
        var pending = 0
    }
}
