# Implementation details: ../implementation/ios-app-design.md (data model,
# weekly rollover), ../implementation/sync-protocol-design.md (how a change
# reaches other devices).

Feature: Shared family todo list
  As a family member
  I want to see and manage a combined list of recurring and one-off todos
  So that everyone in the family stays in sync on what needs to get done

  Background:
    Given I am signed in as an approved family member

  Scenario: A recurring weekly todo appears for the current week
    Given "Take out the trash" is part of the recurring weekly todo set
    When a new week begins
    Then "Take out the trash" appears in my todo list for this week
    And it starts out not completed

  Scenario: Completing a weekly todo
    Given "Take out the trash" is in my todo list for this week
    When I mark it as done
    Then it shows as completed in my todo list

  Scenario: A completed weekly todo resets the following week
    Given I completed "Take out the trash" this week
    When next week begins
    Then "Take out the trash" appears again in my todo list
    And it starts out not completed

  Scenario: Adding an ad-hoc todo
    When I add a new one-off todo called "Pick up dry cleaning"
    Then it appears in my todo list immediately
    And it does not reset or reappear on its own in a future week

  Scenario: Completing and removing an ad-hoc todo
    Given "Pick up dry cleaning" is in my todo list
    When I mark it as done
    Then it shows as completed in my todo list
    When I delete it
    Then it no longer appears in my todo list

  Scenario: Weekly and ad-hoc todos appear together
    Given "Take out the trash" is a recurring weekly todo for this week
    And "Pick up dry cleaning" is an ad-hoc todo I added
    When I open my todo list
    Then I see both todos in the same list
