import AuthenticationServices
@testable import FamilySync
import Foundation
import Testing

@Test func givenTheAppleSheetWasCancelled_whenMappingTheError_thenTheOutcomeIsCancelled() {
    #expect(AppleAuthenticator.outcome(for: ASAuthorizationError(.canceled)) == .cancelled)
}

@Test func givenAnyOtherAuthorizationError_whenMappingTheError_thenTheOutcomeIsUnreachable() {
    #expect(AppleAuthenticator.outcome(for: ASAuthorizationError(.failed)) == .unreachable)
}

@Test func givenAFullName_whenFormatting_thenItBecomesTheDisplayName() {
    let name = PersonNameComponents(givenName: "Ada", familyName: "Lovelace")
    #expect(AppleAuthenticator.displayName(of: name) == "Ada Lovelace")
}

@Test func givenAnEmptyName_whenFormatting_thenThereIsNoDisplayName() {
    #expect(AppleAuthenticator.displayName(of: PersonNameComponents()) == nil)
    #expect(AppleAuthenticator.displayName(of: nil) == nil)
}
