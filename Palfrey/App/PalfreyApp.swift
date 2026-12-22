import SwiftUI

@main
struct PalfreyApp: App {
    init() {
        Typeface.register()
    }

    var body: some Scene {
        WindowGroup {
            OnboardingView()
                .preferredColorScheme(.light)
        }
    }
}
