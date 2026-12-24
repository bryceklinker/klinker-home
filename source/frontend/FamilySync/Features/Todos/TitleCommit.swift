/// Why: titles commit on disappear, and the auth gate swapping the list out also fires onDisappear. A
/// commit then would raise an Apple sheet nobody asked for over the verify screen, so the edit is dropped.
func shouldCommitTitle(_ edited: String, over current: String, auth: AuthState) -> Bool {
    auth == .signedIn && edited != current
}
