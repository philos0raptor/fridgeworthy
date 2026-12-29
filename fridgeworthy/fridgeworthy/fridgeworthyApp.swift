import SwiftUI
import RevenueCat
import reactnativeartworkbrownfield

@main
struct FridgeworthyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage("fridgeTheme") private var fridgeTheme = "system"
    @State private var authService = AuthService()
    @State private var revenueCatService = RevenueCatService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(selectedColorScheme)
                .environment(authService)
                .environment(revenueCatService)
                .task {
                    await revenueCatService.checkSubscriptionStatus()
                }
        }
    }

    private var selectedColorScheme: ColorScheme? {
        switch fridgeTheme {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    init() {
        FW.registerFonts()
        ReactNativeHostManager.shared.initialize()

        // RevenueCat — only configure if key is provided
        if let rcKey = AppConfig.revenueCatAPIKey {
            Purchases.logLevel = .debug
            Purchases.configure(withAPIKey: rcKey)
        }

        // Supabase client initializes lazily via SupabaseService.shared
        _ = SupabaseService.shared
    }
}
