# Implementation details: ../implementation/ios-app-design.md (data model,
# recurrence rollover), ../implementation/sync-protocol-design.md (how a
# change reaches other devices).

Feature: Shared family todo list
  As a family member
  I want to see and manage a combined list of recurring and one-off todos
  So that everyone in the family stays in sync on what needs to get done

  Background:
    Given I am signed in as an approved family member

  Scenario Outline: A recurring todo appears for its current period, at the default or a configured interval
    Given "<todo>" is part of the recurring todo set, recurring "<interval>"
    When a new "<interval>" period begins
    Then "<todo>" appears in my todo list for that period
    And it starts out not completed

    Examples:
      | todo                | interval  |
      | Take out the trash  | weekly    |
      | Water the garden    | bi-weekly |
      | Pay the mortgage    | monthly   |
      | Deep clean the roof | annually  |

  Scenario: Completing a recurring todo
    Given "Take out the trash" is in my todo list for this week
    When I mark it as done
    Then it shows as completed in my todo list

  Scenario Outline: A completed recurring todo resets the following period
    Given I completed "<todo>" during its current "<interval>" period
    When the next "<interval>" period begins
    Then "<todo>" appears again in my todo list
    And it starts out not completed

    Examples:
      | todo                | interval  |
      | Take out the trash  | weekly    |
      | Pay the mortgage    | monthly   |

  Scenario: Adding an ad-hoc todo
    When I add a new one-off todo called "Pick up dry cleaning"
    Then it appears in my todo list immediately
    And it does not reset or reappear on its own in a future period

  Scenario: Completing and removing an ad-hoc todo
    Given "Pick up dry cleaning" is in my todo list
    When I mark it as done
    Then it shows as completed in my todo list
    When I delete it
    Then it no longer appears in my todo list

  Scenario: Recurring and ad-hoc todos appear together
    Given "Take out the trash" is a recurring todo for this week
    And "Pick up dry cleaning" is an ad-hoc todo I added
    When I open my todo list
    Then I see both todos in the same list
