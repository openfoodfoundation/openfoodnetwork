<!-- Thank you for contributing! The core team is small and review capacity
     is limited, so your PR may wait a while before someone picks it up.
     A PR that is tested, passing and clearly explained gets reviewed sooner.

     MUST, SHOULD and MAY are used as defined in RFC 2119.
     Guidance sits in comments like this one and won't show in the published PR. -->

## Linked issue (MUST)

- Closes #

<!-- Use "Relates to #" instead if this PR doesn't fully fix the issue.
     If the issue is thin, update it first. -->

## What changed and why (MUST)

<!-- In 2-4 sentences: the problem, the solution you chose, and anything
     you ruled out. Give enough context for others to understand it. -->

## What should we test? (MUST)

<!-- Tell the reviewer or tester what to check and how. Name journeys from
     the User journeys list below where they apply. For bug fixes, include
     the steps to reproduce the bug and to confirm it's fixed.
     Follow these steps yourself before requesting review. -->

- Visit ... page.
-

## User journeys touched (SHOULD)

<!-- If using AI, list every user journey this change could affect, using the names in the
     OFN Testing Handbook: https://ofn-user-guide.gitbook.io/ofn-testing-handbook
     Example:
     - Shopfront > customer checkout with Stripe
     - Admin > enterprise manager captures payment; check transaction fees
     If a journey isn't in the handbook, describe it here and flag it for adding. -->

-

## Testing

### 1. Automated tests (MUST)

- [ ] The relevant specs (unit and system specs for the journeys above) pass locally, or I linked a passing CI run on my fork or a community workspace run
- [ ] I added or updated specs for this change, or I explain below why none are needed
- [ ] All CI checks pass. If a known flaky test failed, I named it in a comment

<!-- Failing tests MUST be fixed before review: PRs with failing checks
     are treated as work in progress. -->

### 2. Journey tests (MUST)

<!-- Run the handbook test for each journey listed above, end to end.
     You SHOULD use an AI assistant (point it at AGENTS.md in the repository
     root); running a test yourself is fine too. Fill in one row per test.

     Evidence: a screenshot or recording of the end state. For bug fixes,
     show before and after. Use test data only, never real customer details.
     Skip this section for technical-only changes with no user-facing effect.

     How many tests to run:
     - Payments, checkout, fees, permissions or personal data: you MUST run
       every listed test.
     - Minor (S3) bugs, copy or UI changes and small enhancements: you MAY run
       one representative test per group of near-identical journeys instead.
       List what you skipped and why. -->

| Journey | Handbook test | Run by (AI / me) | Result | Evidence |
|---|---|---|---|---|
|  |  |  |  |  |

**Skipped tests and why:**

### 3. Human check (MUST)

- [ ] I reviewed the journey results and evidence above and they match what I expect
- [ ] I personally walked through at least one journey (name it):
- [ ] Security- or payment-sensitive change: I ran these extra manual tests (or write N/A):

## AI use (MUST)

- [ ] This PR includes code written by AI

<!-- Tick if any of the code was written by AI. Who ran each journey test
     is recorded in the table above. -->

## Release notes (MUST)

<!-- Tick one category. The PR title goes into the release notes, so write it
     for a user of the Open Food Network app. -->

Changelog Category (reviewers may add a label for the release notes):

- [ ] User facing changes
- [ ] API changes (V0, V1, DFC or Webhook)
- [ ] Technical changes only
- [ ] Feature toggled

The title of the pull request will be included in the release notes.

## Dependencies (optional)

<!-- Does this PR depend on another one? Add the link or remove this section. -->

## Documentation updates (optional)

<!-- Are there any wiki pages that need updating after merging this PR?
     List them here or remove this section. -->
