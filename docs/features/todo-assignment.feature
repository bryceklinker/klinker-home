# Implementation details: ../implementation/ios-app-design.md ("Assigning
# todos to people"), ../implementation/sync-protocol-design.md (how an
# assignment change reaches other devices)

Feature: Assigning todos to a specific person
  As a family member
  I want to assign a todo to a specific person
  So it's clear who's actually responsible for it

  Background:
    Given I am signed in as an approved family member

  Scenario: Assigning a todo to a known family member
    Given "Mom" is a known family member
    And "Take out the trash" is in my todo list
    When I assign "Take out the trash" to "Mom"
    Then "Take out the trash" shows as assigned to "Mom" on every family member's device

  Scenario: Only known family members can be assigned
    Given I have never seen a profile for a particular allowlisted family member
    When I open the assignment picker for a todo
    Then that family member does not appear as an option

  Scenario: A todo can be unassigned
    Given "Take out the trash" is assigned to "Mom"
    When I remove the assignment
    Then "Take out the trash" shows as unassigned on every family member's device

  Scenario: Reassigning a todo
    Given "Take out the trash" is assigned to "Mom"
    When I assign it to "Dad" instead
    Then "Take out the trash" shows as assigned to "Dad", not "Mom"

  Scenario: Assignment applies to both recurring and one-off todos
    Given "Take out the trash" is a recurring todo for this week
    And "Pick up dry cleaning" is an ad-hoc todo
    When I assign both to "Mom"
    Then both show as assigned to "Mom"

  Scenario: A new period's recurring todo starts unassigned
    Given this week's "Take out the trash" was assigned to "Mom"
    When next week's "Take out the trash" is created
    Then it starts out unassigned, independent of this week's assignment
