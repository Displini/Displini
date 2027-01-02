/// What only belongs in versions to try out, never in the App Store.
///
/// On in debug builds, and in a release build made with `SWIFT_ACTIVE_COMPILATION_CONDITIONS=TRYOUT`.
enum TryOut {
    static var isOn: Bool {
        #if DEBUG || TRYOUT
        return true
        #else
        return false
        #endif
    }

    /// Raise this to open the welcome screens once more for someone who already finished them.
    /// They then start like they do for a new person, and store only what someone doesn't have yet.
    static let welcomeRound = 2
}
