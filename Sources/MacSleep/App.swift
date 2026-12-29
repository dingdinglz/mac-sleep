import Foundation
import SleepCore

@main
struct MacSleepApp {
    static func main() async throws {
        let state = try await SleepController().inspect()
        print("mode = \(state.mode), live = \(state.live)")
    }
}
