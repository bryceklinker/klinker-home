@testable import FamilySync
import Foundation
import Testing

private let templateId = UUID(uuidString: "3F2504E0-4F89-41D3-9A0C-0305E82C3301")

@Test func givenDNSNamespaceAndPythonOrg_whenUUIDv5_thenMatchesRFCVector() throws {
    let dns = try #require(UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8"))
    #expect(uuidV5(namespace: dns, name: "python.org") == UUID(uuidString: "886313e1-3b8a-5372-9b90-0c9aee199e5d"))
}

/// The template id is uppercase on purpose: the name must use its lowercased form.
@Test func givenUppercaseTemplateId_whenInstanceID_thenMatchesPinnedUUID() throws {
    let instanceID = try TodoItem.instanceID(templateId: #require(templateId), periodIdentifier: "2026-12-17")
    #expect(instanceID == UUID(uuidString: "893e4dac-8159-5f73-a34e-890b12974243"))
}

@Test func givenSameTemplate_whenDifferentPeriods_thenInstanceIDsDiffer() throws {
    let template = try #require(templateId)
    let first = TodoItem.instanceID(templateId: template, periodIdentifier: "2026-12-17")
    let second = TodoItem.instanceID(templateId: template, periodIdentifier: "2026-12-24")
    #expect(first != second)
}
