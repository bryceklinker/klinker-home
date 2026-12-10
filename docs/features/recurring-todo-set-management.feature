# Implementation details: ../implementation/ios-app-design.md ("Maintaining
# the recurring template set"), ../implementation/sync-protocol-design.md
# (how a change to the set reaches other devices).

Feature: Maintaining the recurring todo set
  As a family member
  I want to add, change, pause, or remove items in the recurring todo set,
  and choose how often each one comes back
  So the family's normal chores stay accurate over time, at whatever
  cadence actually fits each one

  Background:
    Given I am signed in as an approved family member
    And any approved family member can manage the recurring todo set, with no separate admin role

  Scenario: Weekly is the default interval
    When I add "Take out the trash" to the recurring todo set without choosing an interval
    Then it recurs weekly

  Scenario Outline: Choosing a different recurrence interval
    When I add "<todo>" to the recurring todo set with a "<interval>" interval
    Then it recurs "<interval>" instead of the weekly default

    Examples:
      | todo                | interval  |
      | Water the garden    | bi-weekly |
      | Pay the mortgage    | monthly   |
      | Deep clean the roof | annually  |

  Scenario: Different todos can recur on different intervals at the same time
    Given "Take out the trash" recurs weekly
    And "Pay the mortgage" recurs monthly
    When I open the recurring todo set
    Then I see both, each on its own interval

  Scenario: Renaming a recurring todo only affects future periods
    Given "Water the plants" is in my todo list for this week
    When I rename the recurring item to "Water the garden"
    Then this week's todo still reads "Water the plants"
    And next week's todo reads "Water the garden"

  Scenario: Changing a recurring todo's interval only affects future periods
    Given "Pay the mortgage" currently recurs monthly
    When I change its interval to annually
    Then the current period's todo is unaffected
    And the next new todo created from it recurs annually

  Scenario: Pausing a recurring todo
    Given "Water the plants" is a recurring todo
    When I pause it in the recurring todo set
    Then this week's existing "Water the plants" todo is unaffected
    But it does not appear again in future periods

  Scenario: Removing a recurring todo
    Given "Water the plants" is a recurring todo
    When I remove it from the recurring todo set
    Then it no longer appears in the recurring todo set on anyone's device
    And any todo already created for its current period is unaffected

  Scenario: Reordering the recurring todo set
    Given the recurring todo set lists "Take out the trash" before "Water the plants"
    When I move "Water the plants" above "Take out the trash"
    Then the recurring todo set shows "Water the plants" before "Take out the trash" for every family member

  Scenario: Two family members add the same recurring todo while offline
    Given two family members are both offline
    When each of them separately adds a recurring todo called "Feed the cat"
    And both devices reconnect
    Then "Feed the cat" may appear twice in the recurring todo set
    And a family member can remove the duplicate manually
