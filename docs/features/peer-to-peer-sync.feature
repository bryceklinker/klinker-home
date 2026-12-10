# Implementation details: ../implementation/sync-protocol-design.md,
# ../implementation/backend-relay-design.md

Feature: Keeping everyone's devices in sync
  As a family member
  I want changes I make to reach everyone else's phone
  So the whole family sees the same up-to-date todo list

  Scenario: A change reaches another family member who is online at the same time
    Given two family members' phones are both connected at the same time
    When one of them completes a todo
    Then the other family member sees it marked complete shortly after, without doing anything

  Scenario: Catching up after being offline
    Given my phone was offline while other changes were made
    When my phone reconnects while at least one other family member is online
    Then my todo list updates to reflect everything that changed while I was away

  Scenario: A change is not lost just because everyone else was offline
    Given no other family member's phone is reachable when I make a change
    When I make the change
    Then my own device keeps the change
    And other family members eventually see it once they and I, or another already-synced device, are online together

  Scenario: Background sync without opening the app
    Given my phone is not actively open in the app
    When the phone gets a chance to sync in the background
    Then my todo list is already updated the next time I open the app, without me having to wait for it to load
