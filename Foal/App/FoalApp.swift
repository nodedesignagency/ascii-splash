import SwiftUI

@main
struct FoalApp: App {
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
