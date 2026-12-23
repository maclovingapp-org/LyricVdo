import MaclovingOnboarding

/// The first-run pages, in the shared Macloving template: what it does, and how a video comes together.
enum Onboarding {
    @MainActor @OnboardingBuilder
    static func pages() -> [OnboardingPage] {
        OnboardingPage.welcome(
            title: MaclovingOnboarding.welcomeTitle,
            message: "Turn a song, its words and a few pictures into a lyric video.",
            items: [
                OnboardingItem(symbol: "hand.tap", title: "Time the words your way", detail: "Tap along with the song, or let your Mac suggest the times."),
                OnboardingItem(symbol: "character.textbox", title: "Bangla, Hindi, English and more", detail: "Every script keeps its proper shapes, even mixed in one line."),
                OnboardingItem(symbol: "lock", title: "Stays on this Mac", detail: "Nothing is uploaded, and your own files are never changed."),
            ])
        OnboardingPage.done(
            title: "Five steps, left to right",
            message: "The steps are at the top of every project. Go back to any of them at any time.",
            items: [
                OnboardingItem(symbol: "square.and.arrow.down", title: "Import and Lyrics", detail: "Drop in a song and pictures, then paste the words."),
                OnboardingItem(symbol: "waveform", title: "Sync and Style", detail: "Set the timing, then choose how the words look and move."),
                OnboardingItem(symbol: "film", title: "Export", detail: "Save an HD or 4K video. LyricVdo checks the file before it says it’s done."),
            ],
            finishTitle: "Start")
    }
}
