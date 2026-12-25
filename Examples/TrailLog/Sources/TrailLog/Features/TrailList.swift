import SwiftUI

struct TrailList: View {
    let trails: [Trail]
    let save: (Trail) -> Void

    var body: some View {
        NavigationView {
            List(trails.sorted { $0.name < $1.name }) { trail in
                HStack {
                    VStack(alignment: .leading) {
                        Text(trail.name)
                        Text(trail.distance.formatted())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        save(trail)
                    } label: {
                        Image(systemName: trail.isSaved ? "bookmark.fill" : "bookmark")
                    }
                    .buttonStyle(.borderless)
                }
            }
            .navigationTitle("Trails")
        }
    }
}
