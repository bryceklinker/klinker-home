# Implementation details: ../implementation/auth-design.md

Feature: Signing in and family-only access
  As the family
  I want only specific people to ever see our data
  So our family's todos stay private to us

  Scenario: An approved family member signs in
    Given my Apple ID email is on the family's approved list
    When I sign in with Apple
    Then I see the family's shared todo list

  Scenario: Someone not on the approved list tries to sign in
    Given my Apple ID email is not on the family's approved list
    When I sign in with Apple
    Then I am not let in
    And I see no family data of any kind
    And I am not told why I was rejected

  Scenario: A new family member is approved before they ever sign in
    Given a new family member's Apple ID email has been added to the approved list
    When they sign in with Apple for the first time
    Then they see the family's shared todo list immediately

  Scenario: Signing out wipes local data
    Given I am signed in and my device has a local copy of the family's todos
    When I sign out
    Then all family todo data is removed from my device
    And I see none of it if I open the app again before signing back in
