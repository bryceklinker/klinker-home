@testable import FamilySync
import SwiftUI
import Testing

@MainActor
private final class MessageBox {
    var message: String?

    init(_ message: String?) {
        self.message = message
    }

    var binding: Binding<String?> {
        Binding(get: { self.message }, set: { self.message = $0 })
    }
}

@MainActor
@Test func givenErrorMessage_whenPresentationRead_thenAlertShown() {
    #expect(isPresentingError(MessageBox("Disk full").binding).wrappedValue)
}

@MainActor
@Test func givenShownAlert_whenDismissed_thenErrorMessageCleared() {
    let box = MessageBox("Disk full")
    isPresentingError(box.binding).wrappedValue = false
    #expect(box.message == nil)
}
