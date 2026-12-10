# Implementation details: ../implementation/ios-app-design.md ("Maintaining
# the weekly template set"), ../implementation/sync-protocol-design.md (how
# a change to the set reaches other devices).

Feature: Maintaining the recurring weekly todo set
  As a family member
  I want to add, change, pause, or remove items in the recurring weekly todo set
  So the family's normal weekly chores stay accurate over time

  Background:
    Given I am signed in as an approved family member
    And any approved family member can manage the weekly todo set, with no separate admin role

  Scenario: Adding a new recurring weekly todo
    When I add "Water the plants" to the recurring weekly todo set
    Then "Water the plants" appears in this week's todo list right away
    And it will appear again automatically every following week

  Scenario: Renaming a recurring weekly todo only affects future weeks
    Given "Water the plants" is in my todo list for this week
    When I rename the recurring item to "Water the garden"
    Then this week's todo still reads "Water the plants"
    And next week's todo reads "Water the garden"

  Scenario: Pausing a recurring weekly todo
    Given "Water the plants" is a recurring weekly todo
    When I pause it in the weekly todo set
    Then this week's existing "Water the plants" todo is unaffected
    But it does not appear again in future weeks

  Scenario: Removing a recurring weekly todo
    Given "Water the plants" is a recurring weekly todo
    When I remove it from the weekly todo set
    Then it no longer appears in the weekly todo set on anyone's device
    And any todo already created for this week from it is unaffected

  Scenario: Reordering the recurring weekly todo set
    Given the weekly todo set lists "Take out the trash" before "Water the plants"
    When I move "Water the plants" above "Take out the trash"
    Then the weekly todo set shows "Water the plants" before "Take out the trash" for every family member

  Scenario: Two family members add the same recurring todo while offline
    Given two family members are both offline
    When each of them separately adds a recurring todo called "Feed the cat"
    And both devices reconnect
    Then "Feed the cat" may appear twice in the weekly todo set
    And a family member can remove the duplicate manually
