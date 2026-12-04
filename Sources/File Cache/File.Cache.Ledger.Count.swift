extension File.Cache.Ledger {
    struct Count {
        /// What was counted plus what was kept since; nil until the directory is first counted.
        var held: Int?
        /// Whether a keep is counting the directory and removing entries now.
        var trimming = false
        /// What was kept while the directory was being counted.
        var pending = 0
    }
}
