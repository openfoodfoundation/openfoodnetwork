<!-- Thank you for contributing! The core team is small and review capacity
     is limited, so your PR may wait a while before someone picks it up.
     A PR that is tested, passing and clearly explained gets reviewed sooner.

     MUST, SHOULD and MAY are used as defined in RFC 2119.
     Guidance sits in comments like this one and won't show in the published PR. -->

## Linked issue (MUST)

- Closes #

<!-- Use "Relates to #" if this PR doesn't fully fix the issue.
     If the issue is thin, update it first. -->

## What changed and why (MUST)

<!-- 2-4 sentences: the problem, the solution you chose, and anything
     you ruled out. Provide context for others to understand it. -->

## What should we test? (MUST)

<!-- Tell the reviewer what to check and how. This can be similar to the
     Steps to Reproduce in the issue. For bug fixes, include how to confirm
     the fix. Follow these steps yourself before requesting review. -->

- Visit ... page.
-

**Screenshots or recording:**

<!-- Show the change working. For bug fixes, show before and after.
     Use test data only, never real customer details.
     Skip for technical-only changes with no user-facing effect. -->

## User journeys touched (MUST)

<!-- Which user flows could this affect? (e.g. shopfront checkout, product
     editing in /admin/products, order cycle setup, reports)
     Use names from the OFN Testing Handbook where they fit:
     https://ofn-user-guide.gitbook.io/ofn-testing-handbook
     Note any you could not test yourself. -->

-

## Testing

### 1. Automated tests (MUST)

- [ ] The relevant specs (unit and system specs for the journeys above) pass locally, or I linked a passing CI run on my fork or a community workspace run
- [ ] I added or updated specs for this change, or I explain below why none are needed
- [ ] All CI checks pass. If a known flaky test failed, I named it in a comment and confirmed it passes locally

<!-- Failing tests MUST be fixed before review: PRs with failing checks
     are treated as work in progress. -->

### 2. Journey tests (MUST)

<!-- Run the handbook test for each journey above, end to end. You SHOULD use
     an AI assistant; running it yourself is fine. Evidence: a screenshot of
     the end state.
     Payments, checkout, fees, permissions or personal data: run every test.
     Minor (S3) bugs, copy or UI changes, small enhancements: you MAY run one
     test per group of near-identical journeys.
     Skip for technical-only changes with no user-facing effect. -->

| Journey | Handbook test | Run by (AI / me) | Result | Evidence |
|---|---|---|---|---|
|  |  |  |  |  |

**Skipped tests and why:**

### 3. Human check (MUST)

- [ ] I followed the "What should we test?" steps myself and walked through at least one journey (name it):
- [ ] I reviewed the journey results and evidence above and they match what I expect
- [ ] Security- or payment-sensitive change: I ran these extra manual tests (or write N/A):

## AI use (MUST)

- [ ] This PR includes code written by AI

<!-- This helps us understand how AI is used in contributions.
     Using AI tools? Point your agent at AGENTS.md in the repository root. -->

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
