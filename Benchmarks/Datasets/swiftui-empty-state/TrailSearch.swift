import SwiftUI
struct TrailSearch: View {
    let query: String
    let matches: [String]
    var body: some View {
        List(matches, id: \.self) { Text($0) }
    }
}
