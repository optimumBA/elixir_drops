Feature: Related Drops on Drop detail pages

  This feature computes deterministic related Drops on the server and renders a
  Related Drops section on Drop detail pages when genuine matches exist. The
  final tree also passes `mix compile --warnings-as-errors` and `make ci`, which
  the configured checks run.

  Scenario: Related Drops query filters by published status and excludes self
    Then related-drops-on-drop-pages: list_related_drops excludes the source Drop and pending or failed Drops and preloads user

  Scenario: Related Drops query ranks by tag overlap, lexical relevance, recency and id
    Then related-drops-on-drop-pages: list_related_drops ranks shared-tag and lexical matches deterministically and caps results at limit

  Scenario: Related Drops query never pads with unrelated Drops
    Then related-drops-on-drop-pages: list_related_drops returns empty when none match and only the matching Drops without filler

  Scenario: Drop detail page renders Related Drops when matches exist and omits it when none match
    Then related-drops-on-drop-pages: GET /d/:short_id renders #related-drops between the Drop body and newsletter or comments when matches exist and omits it when none match

  Scenario: A reader navigates from the homepage to a Drop and follows a Related Drop link
    Then related-drops-on-drop-pages: a reader opens a Drop from the homepage and navigates via keyboard to a Related Drop

  Scenario: Related Drops query work does not grow with the number of Drops
    Then related-drops-on-drop-pages: the query count of list_related_drops and GET /d/:short_id does not grow with the number of Drops
