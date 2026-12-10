# Implementation details: ../implementation/sync-protocol-design.md
# ("profile" events), ../implementation/ios-app-design.md (known-member
# cache, default avatar generation), ../implementation/auth-design.md
# ("Member profile resolution")

Feature: Seeing who did what
  As a family member
  I want to know which family member made a change, and recognize them by
  a picture as well as a name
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

  Scenario: A default picture appears automatically when someone signs in
    Given "Dad" has just signed in for the first time, and hasn't chosen a picture
    When his profile reaches my device
    Then I see a picture made from his initials representing him

  Scenario: Choosing a custom profile picture
    Given "Dad" is currently shown with his default initials picture
    When he chooses a new profile picture
    Then everyone else eventually sees that new picture represent him instead of his initials

  Scenario: Signing back in doesn't lose your identity
    Given a family member has signed out and their device's local data was wiped
    When they sign back in and at least one other family member is online
    Then they, and everyone else, see their same name and picture as before

  Scenario: Someone else's next login is what resyncs your view of them
    Given "Mom" changed her profile picture while I was offline
    When "Mom" later logs in again while I happen to be online
    Then I see her current picture, even though I never saw the original change
