# Implementation details: ../implementation/sync-protocol-design.md
# ("profile" events), ../implementation/ios-app-design.md (known-member
# cache), ../implementation/auth-design.md ("Member profile resolution")

Feature: Seeing who did what
  As a family member
  I want to know which family member made a change
  So the shared list feels personal, not anonymous

  Scenario: Seeing a familiar family member's name
    Given I have previously seen "Mom" identify herself on this device
    When "Mom" completes a todo
    Then I see that "Mom" completed it

  Scenario: A family member's name isn't known yet
    Given I have never seen this family member identify themselves on this device
    When they complete a todo
    Then I see it was completed by an unnamed family member rather than nothing at all

  Scenario: Learning a new family member's name later
    Given I previously saw an unnamed family member's change
    When that family member's name later reaches my device
    Then that family member's name appears wherever their changes are shown, going forward
