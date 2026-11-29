import SwiftUI
import WidgetKit

@main
struct DuoMatrixApp: App {
    @StateObject private var store = AppGroupStore.shared

    var body: some Scene {
        WindowGroup {
            MainStudioView()
                .environmentObject(store)
        }
    }
}
