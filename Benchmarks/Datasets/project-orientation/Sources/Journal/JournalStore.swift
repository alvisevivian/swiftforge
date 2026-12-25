actor JournalStore {
    private var entries: [String] = []
    func append(_ title: String) { entries.append(title) }
    func allTitles() -> [String] { entries }
}
