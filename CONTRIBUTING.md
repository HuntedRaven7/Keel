# Contributing

Thanks for helping with Keel. By participating you agree to the [Code of Conduct](CODE_OF_CONDUCT.md).

## Commits and PR titles

Use [Conventional Commits](https://www.conventionalcommits.org/): `type(scope): description`.

Allowed types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. Mark breaking changes with `!` after the type or scope.

PRs are squash-merged, so the PR title becomes the commit message. CI checks that it follows this format.

## Branches

- `testing` is the development branch. Open PRs against it.
- `stable` receives changes only by a PR that promotes `testing` to `stable`.
- Work on a topic branch such as `feat/short-name` or `fix/short-name`.

Until the default branch is renamed (see [#2](https://github.com/HuntedRaven7/Keel/issues/2)), PRs target `main`.

## Pull requests

- Keep each PR focused on one change.
- Link the related issue with `Refs #N`, or `Closes #N` when the PR completes it.
- The PR title check must pass. Other checks will be added as CI lands.
- Sign-off (`Signed-off-by`) is not required.

## Licensing

Contributions are licensed under Apache-2.0, as in [LICENSE](LICENSE).
