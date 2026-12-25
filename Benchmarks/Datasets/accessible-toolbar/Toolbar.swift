import SwiftUI

struct RouteToolbar: View {
    let save: () -> Void
    let route: () -> Void

    var body: some View {
        HStack {
            Button {
                save()
            } label: {
                Image(systemName: "bookmark")
            }
            Button(action: route) {
                Label("Show route", systemImage: "map")
            }
        }
    }
}
