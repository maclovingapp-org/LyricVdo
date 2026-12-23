#if DEBUG
import AppKit
import LyricCore
import LyricEditor
import MaclovingOnboarding
import SwiftUI

@MainActor
enum DebugSnapshots {
    static func run(to folder: URL) async {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let document = try LyricDocument.example()
            let model = document.model, screen = document.screen
            screen.name = "River Morning"
            screen.saveStatus = .saved
            while model.waveform.waveform == nil { try await Task.sleep(for: .milliseconds(50)) }
            model.transport.seek(to: MediaTime(seconds: 7.6))
            model.selection = .lines([model.project.lyrics[1].id])

            func editor(_ name: String, size: CGSize = Metrics.defaultWindow) async {
                await render(name, size: size, to: folder) { EditorView(model: model, screen: screen) }
            }
            for step in WorkStep.allCases where step != .style { screen.step = step; await editor("editor-\(step.rawValue)") }
            screen.step = .style
            for tab in StyleTab.allCases { screen.styleTab = tab; await editor("editor-style-\(tab.rawValue)") }
            screen.step = .lyrics
            model.selection = .word(line: model.project.lyrics[1].id, index: 1)
            await editor("editor-word")
            screen.step = .add
            model.selection = .picture(model.project.background.pictures[1].id)
            await editor("editor-small-picture", size: Metrics.minimumWindow)
            screen.step = .sync
            model.beginSync(unit: .line)
            model.transport.pause()
            await editor("editor-tapping")
            model.endSync()
            model.canvas = .portrait
            UserDefaults.standard.set(true, forKey: Preferences.safeAreas)
            await editor("editor-portrait")
            UserDefaults.standard.set(false, forKey: Preferences.safeAreas)

            let voice = folder.appending(path: "voice.caf")
            let spoken = try await DebugVoice.speak(["आज सुबह आसमान में बादल छाए हैं", "Come on let us go back home", "चलो हम घर वापस चलते हैं"], voice: "Lekha", to: voice)
            let song = LyricDocument(project: Project())
            song.screen.name = "Auto Sync"
            song.screen.step = .sync
            await song.model.importSong(voice)
            song.model.edit("Lyrics") { $0.lyrics = spoken.map { LyricLine(text: $0.text) } + [LyricLine(text: "A line nobody sang at all")] }
            song.model.addSection()
            await song.model.autoSync.loadLanguages()
            await render("auto-sync-setup", size: Metrics.defaultWindow, to: folder) { EditorView(model: song.model, screen: song.screen) }
            song.model.beginAutoSync()
            await song.model.autoSync.wait()
            await render("auto-sync-result", size: Metrics.defaultWindow, to: folder) { EditorView(model: song.model, screen: song.screen) }
            song.model.useSuggestions(replacing: false)
            await render("auto-sync-review", size: Metrics.defaultWindow, to: folder) { EditorView(model: song.model, screen: song.screen) }
            song.close()
            try FileManager.default.removeItem(at: voice)

            let empty = LyricDocument(project: Project())
            empty.screen.name = "Untitled"
            await render("editor-empty", size: Metrics.minimumWindow, to: folder) { EditorView(model: empty.model, screen: empty.screen) }
            await render("start", size: CGSize(width: 600, height: 400), to: folder) { StartView().environment(AppState.shared) }
            await render("all-lyrics", size: CGSize(width: 560, height: 520), to: folder) { AllLyricsSheet(model: model) }
            await render("shortcuts", size: CGSize(width: 460, height: 620), to: folder) { ShortcutsView() }
            for category in SettingsCategory.allCases {
                await render("settings-\(category.rawValue)", size: Metrics.settingsSize, to: folder) { SettingsView(category: category) }
            }
            _ = try MaclovingOnboarding.writeSnapshots(to: folder.appending(path: "onboarding"), pages: Onboarding.pages)
            document.close()
            empty.close()
            print("PASS snapshots")
        } catch { print("FAIL snapshots: \(error)") }
    }

    /// Draws the window's views. Glass isn't composited this way, so text on glass can come out black in dark mode.
    private static func picture(of window: NSWindow) -> NSBitmapImageRep? {
        guard let frame = window.contentView?.superview, let image = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { return nil }
        frame.cacheDisplay(in: frame.bounds, to: image)
        return image
    }

    private static func render(_ name: String, size: CGSize, to folder: URL, @ViewBuilder view: () -> some View) async {
        for (label, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let window = KeyLookingWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
                                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            window.contentView = NSHostingView(rootView: view().frame(width: size.width, height: size.height))
            window.setFrame(CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size), display: false)
            window.orderBack(nil)
            try? await Task.sleep(for: .milliseconds(900))
            if let image = picture(of: window) {
                do { try image.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-\(label).png")) } catch { print("FAIL \(name): \(error)") }
            }
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
    }
}
#endif
