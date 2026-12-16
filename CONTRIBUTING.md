# Contributing
We love pull requests from everyone. Any contribution is valuable!

If you have some time and are interested in working on some issues please make yourself known on the [#dev][slack-dev] channel on Slack.

We have curated all issues we consider to be a good starting point for new members of the community within the [Welcome New Developers project board][welcome-dev]. Have a look and pick the one you would prefer working on!

The core team is small and review capacity is limited, so pull requests may wait a while before someone picks them up. PRs that are tested, passing and clearly explained get reviewed sooner. You can also help move the queue along by [testing other people's PRs](#helping-with-review).

If you use AI tools, point them at [AGENTS.md](AGENTS.md): it has the project's setup, testing and git conventions in a form agents can follow.

In this guide and the pull request template, MUST, SHOULD and MAY are used as defined in [RFC 2119][rfc2119].

## Set up

Please follow the [GETTING_STARTED](GETTING_STARTED.md) guide to set up your local dev environment.

This guide assumes that the git remote name of the main repo is `upstream` and that your fork is named `origin`.

Create a new branch on your local machine to make your changes against (based on `upstream/master`):

    git checkout -b branch-name-here --no-track upstream/master

You might need to update or install missing gems:

    bundle install

Also, there might be missing dependencies, after pulling a particular branch. To update dependencies, run:

    yarn install

## Running the tests

Locally, run the specs for the code you changed, plus the system specs for the user journeys your change touches:

    bundle exec rspec spec/models/spree/variant_spec.rb spec/system/admin/products_v3

For the full suite, use GitHub Actions on your own fork. It runs the same Build workflow as the main repository, in parallel:

* On a new fork, enable Actions first (the **Actions** tab on your fork).
* The suite runs automatically each time you push to your fork, **until you open the pull request upstream**. After that, push builds on your fork are skipped, because the pull request build runs instead.
* To re-run the suite or a flaky job yourself, go to your fork's **Actions → Build → Run workflow**, pick your branch, and link the run in your pull request. Only maintainers can re-run jobs on the upstream pull request, so you don't need to push empty commits to trigger CI.

## Internationalisation (i18n)

The locale `en` is maintained in the source code, but other locales are managed at [Transifex][ofn-transifex]. Read more about [internationalisation][i18n] in the developer wiki.

## Making a change

Make your changes to the codebase. We recommend using TDD. Add a test, make changes and get the tests back to green. If your change affects a user journey (for example checkout, product editing or order cycle setup), add or update the system specs for it too.

Then follow your own "What should we test?" steps in the browser, and run the [Testing Handbook][handbook] test for each user journey your change touches. You SHOULD use an AI assistant to run them; running them yourself is fine too. Keep a screenshot or recording of each end state for the pull request, and walk through at least one journey yourself.

Once the tests are passing you can commit your changes. See [Making a great commit][great-commit] for more tips.

    git add .
    git commit -m "Add a concise commit message describing your change here"

Push your changes to a branch on your fork:

    git push origin branch-name-here

## Submitting a Pull Request

Use the GitHub UI to submit a [new pull request][pr] against upstream/master. To increase the chances that your pull request is swiftly accepted please have a look at our guide to [making a great pull request][great-pr]. 

TL;DR:
* You MUST link the issue your PR fixes
* You MUST add or update tests, including system specs for user journeys you change
* The whole test suite MUST pass. Failing tests MUST be fixed before review
* You MUST run the Testing Handbook tests for the journeys your change touches and add the evidence (skip for technical-only changes)
* If CI fails on a known flaky test, you MUST name it in a comment on the PR and confirm it passes locally (see [Automated Testing Gotchas][gotchas])
* You MUST fill in every section of the PR template that applies
* Keep your PR small, with a single focus
* Maintain a clean commit history
* Use a style consistent with the rest of the codebase
* Before submitting, [rebase your work][rebase] on the current master branch
* After submitting, be sure to check the [CI test results][ci]. Click on a ❌ result to view the logged results and investigate.

From here, your pull request will progress through the [Review, Test, Merge & Deploy process][process].

## Helping with review

Reviewing and testing other people's pull requests is one of the most useful contributions you can make. Pick any open pull request with "What should we test?" steps, follow them on your local setup, and comment with what you found, including screenshots. See the [Testing process][testing] page for how the testing team works.

[pr]: https://github.com/openfoodfoundation/openfoodnetwork/compare/
[great-pr]: https://github.com/openfoodfoundation/openfoodnetwork/wiki/Making-a-great-pull-request
[great-commit]: https://github.com/openfoodfoundation/openfoodnetwork/wiki/Making-a-great-commit
[process]: https://github.com/openfoodfoundation/openfoodnetwork/wiki/The-process-of-review%2C-test%2C-merge-and-deploy
[rebase]: https://www.atlassian.com/git/tutorials/merging-vs-rebasing/workflow-walkthrough
[slack-dev]: https://openfoodnetwork.slack.com/messages/C2GQ45KNU
[ofn-transifex]: https://www.transifex.com/open-food-foundation/open-food-network/
[i18n]: https://github.com/openfoodfoundation/openfoodnetwork/wiki/Internationalisation-%28i18n%29
[welcome-dev]: https://github.com/orgs/openfoodfoundation/projects/5
[ci]: https://github.com/openfoodfoundation/openfoodnetwork/wiki/Continuous-Integration
[gotchas]: https://github.com/openfoodfoundation/openfoodnetwork/wiki/Automated-Testing-Gotchas
[testing]: https://github.com/openfoodfoundation/openfoodnetwork/wiki/Testing-process
[handbook]: https://ofn-user-guide.gitbook.io/ofn-testing-handbook
[rfc2119]: https://www.rfc-editor.org/rfc/rfc2119
