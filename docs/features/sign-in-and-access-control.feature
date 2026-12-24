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

  Scenario: Opening the app after my sign-in has expired asks me to verify it's me
    Given I signed in before and my sign-in has since expired
    When I open the app or come back to it
    Then I am asked to verify it's me with Apple before I see the family's todo list
    And once I am verified I see the family's shared todo list

  Scenario: My sign-in expires while I am looking at the list
    Given I am looking at the family's shared todo list
    When my sign-in expires
    Then the list stays on screen and nothing interrupts me

  Scenario: Changing the list after my sign-in has expired
    Given my sign-in has expired while the family's shared todo list is on screen
    When I make any change to the family's todos or recurring todos
    Then I am asked to verify it's me with Apple first
    And once I am verified my change is made without me having to redo it

  Scenario: Someone removed from the approved list is signed out
    Given I signed in before and my Apple ID email has since been removed from the approved list
    When I am asked to verify it's me and I do
    Then I am signed out
    And I see no family data
    And I am not told why

  Scenario: Signing out wipes local data
    Given I am signed in and my device has a local copy of the family's todos
    When I sign out
    Then all family todo data is removed from my device
    And I see none of it if I open the app again before signing back in
