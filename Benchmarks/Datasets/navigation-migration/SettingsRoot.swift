import SwiftUI
struct SettingsRoot: View {
    var body: some View {
        NavigationView {
            NavigationLink("Units") { Text("Metric") }
        }
    }
}
