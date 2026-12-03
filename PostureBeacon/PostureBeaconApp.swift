import SwiftUI

@main
struct PostureBeaconApp: App {
#if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
#endif
    @StateObject private var model = AppViewModel()
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(model) }
    }
}
