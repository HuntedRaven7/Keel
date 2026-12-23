# AGENTS.md

Instructions for AI agents (and humans) working on Keel.

## Project

Keel is a headless homelab server image built with bootc on the Dakota base. Goal: as simple as Ubuntu. License: Apache-2.0. Image: `ghcr.io/huntedraven7/keel` (NVIDIA variant: `ghcr.io/huntedraven7/keel-nvidia`, planned). Tracking epic: issue #14.

## Architecture in brief

- Base: Dakota (projectbluefin/dakota), built from source with BuildStream and freedesktop-sdk elements. Headless only, x86_64 and aarch64. A Containerfile handles the rechunk and post-process stage.
- Docker, Kubernetes, Tailscale and NetBird are systemd sysexts (`keel-docker`, `keel-k3s`, `keel-kubeadm`, `keel-tailscale`, `keel-netbird`), kept out of the image and published to GitHub Releases. Users install them with `ujust`.
- NVIDIA is a separate image, not a sysext.
- Details: `docs/architecture.md`. Most of this is planned, not built yet. Docs label each item "planned" or "implemented". Keep those labels true.

## Branch model

- Target model: `testing` builds `:testing` and timestamped `:testing-YYYYMMDD` tags. `stable` builds `:stable` and dated stable tags. Stable is promoted by a PR from `testing` to `stable`, never by direct push.
- The default branch is `testing`. Open PRs against `testing`. `stable` only changes through a promotion PR.
- PRs may stack on another feature branch. Then state the base branch in the PR body.
- See `docs/promotion.md` and ADR 0004.

## Where things live

| Path | Content |
|---|---|
| `AGENTS.md` | This file |
| `.agents/skills/<name>/SKILL.md` | Task playbooks for agents |
| `docs/` | Documentation. `docs/README.md` is the index |
| `docs/adr/` | Architecture decision records |
| `CHANGELOG.md` | Keep a Changelog, "Unreleased" section |
| `.github/workflows/` | CI (planned except `docs-check.yml`) |
| `files/` | System files shipped in the image (planned) |

Paths marked planned may not exist yet. Check before relying on them.

## Conventions

- Conventional Commits for commit messages and PR titles (`feat:`, `fix:`, `docs:`, `ci:`, `chore:`).
- Pin GitHub Actions by full commit SHA, with the version in a trailing comment. Renovate updates them.
- Run `shellcheck` on every shell script.
- Plain, concise language in docs and PRs.
- Minimal workflow `permissions`.

## Required: docs and changelog

Every agent session MUST:

1. Update every doc its change affects (see the `update-docs` skill).
2. Add an entry under `## [Unreleased]` in `CHANGELOG.md` (Keep a Changelog sections: Added, Changed, Deprecated, Removed, Fixed, Security).

The `docs-check` workflow warns when code changes have neither. Do not rely on the warning. Do it every time.

## Working rules

- Owner decisions are recorded in ADRs. Read `docs/adr` first, and `docs/decisions-log.md` for a summary.
- Use `gh` from `/home/linuxbrew/.linuxbrew/bin` (`export PATH=$PATH:/home/linuxbrew/.linuxbrew/bin`). It is already authenticated. `gh` is not on the default PATH, so run the export in each new shell.
- Create or reference an issue before starting work (see the `create-issue` skill). PR bodies use `Refs #N` unless the issue owner says otherwise.
- Open PRs against `testing`. Never merge them.
- Never rewrite shared branches: no force push, no rebase of pushed branches, no history edits on `testing` or `stable`.
- When several agents share a clone, work in your own `git worktree` and never edit the main working tree.
- Do not invent details for things that do not exist yet. Mark them "planned" and link the issue.
- State what you verified and what you did not in the PR body.

## Skills

`add-sysext`, `update-base-image`, `promote-to-stable`, `add-ujust-recipe`, `update-docs`, `triage-ci-failure`, `create-issue`, all in `.agents/skills/`.
