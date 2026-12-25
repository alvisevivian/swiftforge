func nextPage(current: Int, pageSize: Int, total: Int) -> Int? {
    let candidate = current + 1
    return candidate <= total / pageSize ? candidate : nil
}
