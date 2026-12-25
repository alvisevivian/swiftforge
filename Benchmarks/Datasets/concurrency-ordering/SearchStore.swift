actor SearchStore {
    private(set) var names: [String] = []
    func search(_ load: @Sendable () async -> [String]) async {
        let response = await load()
        names = response
    }
}
