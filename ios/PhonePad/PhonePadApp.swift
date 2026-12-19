import SwiftUI

@main
struct PhonePadApp: App {
    @StateObject private var link = PadLink()
    var body: some Scene {
        WindowGroup {
            PadView()
                .environmentObject(link)
                .onOpenURL { link.open($0) }
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }   // a controller must not fall asleep mid-fight
                .persistentSystemOverlays(.hidden)
                .statusBarHidden()
        }
    }
}
