@testable import FamilySync
import Testing

@Test(arguments: ["", "   ", "\n\t "])
func givenBlankTitle_whenNormalized_thenRejected(raw: String) {
    #expect(normalizedTitle(raw) == nil)
}

@Test func givenPaddedTitle_whenNormalized_thenWhitespaceAndNewlinesTrimmed() {
    #expect(normalizedTitle("  Take out the trash \n") == "Take out the trash")
}
