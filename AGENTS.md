# AGENTS.md

Notes for AI coding agents working in `culturecreates/artsdata-pipeline-action`.

## Repo at a glance

- Ruby (see `.ruby-version`) GitHub Action that crawls websites, extracts RDFa/JSON-LD with the `linkeddata` gem, cleans the graph with SPARQL (`sparql/`) and pushes it to Artsdata via the Databus.
- The action itself runs a Docker image, `ghcr.io/culturecreates/artsdata-pipeline-action/artsdata-rdf-fetcher:<version>`, pinned in `action.yml`.
- Consumers (e.g. `culturecreates/artsdata-orion` and the `artsdata-planet-*` repos) use the floating major tag: `culturecreates/artsdata-pipeline-action@v4`.
- Tests: `bundle exec rake test` (minitest, `test/**/*_test.rb`). CI does not run them, so run them locally before merging.
- PRs are merged with **merge commits**, not squash.

## Releasing a new version

Versions are `vMAJOR.MINOR.PATCH`. A bug fix bumps PATCH (v4.1.4 → v4.1.5).

1. **Merge the PR(s)** into `main` with a merge commit.
2. **Bump the image version in `action.yml`** (the `version="vX.Y.Z"` line in the docker pull step) to the new version. Commit it straight to `main` as `bump vX.Y.Z`, the same as earlier bumps. Pushing from a shallow clone needs `git -c push.negotiate=true push origin main`.
3. **Publish a GitHub release right away**: tag `vX.Y.Z`, created from `main` at the bump commit, title `vX.Y.Z`, marked **Latest**. Release notes are a short "What's changed" list with one line per change, each naming its issue/PR:
   ```
   ## What's changed
   - <change in plain words>. Fixes #<issue> (#<pr>).
   ```
   Include every PR merged since the previous tag, not only the one that prompted the release. Compare `git log vPREV..main --merges`.
4. **Check that the `Release new version` workflow succeeded** (`.github/workflows/release.yml`, triggered by `release: published`). It:
   - builds and pushes the Docker image tagged `vX.Y.Z` to GHCR, and
   - force-moves the floating major tag (`v4`) to the new release.

   If the floating tag job fails, re-run the workflow with `workflow_dispatch` and `tag: vX.Y.Z`.

### Pitfalls

- Between step 2 and step 4, `action.yml` on `main` points at an image that does not exist yet, so anything using `@main` fails. Keep that gap short.
- Pushing a git tag alone does **not** build the image. Only a published release triggers `release.yml`.
- Claude Code cloud sessions can't create releases through the GitHub API ("Creating, editing, or deleting releases is not permitted for this session type"). In that case open `https://github.com/culturecreates/artsdata-pipeline-action/releases/new?tag=vX.Y.Z&target=main&title=vX.Y.Z` in the browser the user is signed in to, paste the notes, keep **Latest** selected and click **Publish release**. Only do this when the user has asked for the release to be published.
