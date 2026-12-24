/// The auth gate swapping the list out also fires onDisappear, which must not commit and raise an Apple sheet.
func shouldCommitTitle(_ edited: String, over current: String, auth: AuthState) -> Bool {
    auth == .signedIn && edited != current
}
