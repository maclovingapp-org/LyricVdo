import LyricRender
import MaclovingKit
import MaclovingOnboarding
import SwiftUI

@main
struct LyricVdoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// Nil in check runs, which must never look for updates or show an alert.
    private let macloving: Macloving?
    private let state = AppState.shared

    init() {
        #if DEBUG
        macloving = DebugRuns.isActive ? nil : Macloving(appSlug: "lyricvdo")
        #else
        macloving = Macloving(appSlug: "lyricvdo")
        #endif
        Preferences.register()
        FontLibrary.registerBundledFonts()
    }

    var body: some Scene {
        Window("New Project", id: StartView.windowID) {
            StartView()
                .environment(state)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(startBehavior)
        .commandsRemoved()
        .commands {
            if let macloving { MaclovingCommands(macloving: macloving) }
            MaclovingOnboardingCommand(pages: Onboarding.pages)
            FileCommands(state: state)
            EditCommands(state: state)
            ViewCommands(state: state)
            TimingCommands(state: state)
            HelpCommands()
        }

        Window("Keyboard Shortcuts", id: ShortcutsView.windowID) {
            ShortcutsView()
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings {
            SettingsView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }

    private var startBehavior: SceneLaunchBehavior {
        #if DEBUG
        if DebugRuns.isActive { return .suppressed }
        #endif
        return .automatic
    }
}
