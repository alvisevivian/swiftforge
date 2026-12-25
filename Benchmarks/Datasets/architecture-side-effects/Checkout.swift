import Foundation
struct CheckoutPolicy {
    func shouldAllowOrder(at endpoint: URL, itemCount: Int) async throws -> Bool {
        guard itemCount > 0 else { return false }
        let (_, response) = try await URLSession.shared.data(from: endpoint)
        return (response as? HTTPURLResponse)?.statusCode == 200
    }
}
