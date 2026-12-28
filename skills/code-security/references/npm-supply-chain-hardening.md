# npm Supply Chain Hardening

Reduce the executable trust placed in dependencies and release infrastructure
while keeping builds reproducible. An audit request is read-only; a hardening
request authorizes relevant repository changes, not account changes or publishing.

## Inspect before executing

Read instructions, Git state, all workspace manifests, lockfiles, package-manager
configuration, lifecycle scripts, CI, and publish scripts before installing.
Record Node/package-manager versions and the actual manager used; npm registry
dependencies may be installed by pnpm or Yarn. Do not switch managers.

Trace direct and transitive dependencies, Git/tarball/file sources, registry scope
mapping, overrides, native binary downloads, and commands fetching remote tools.
Identify when untrusted package code runs beside credentials or write permissions.
Inspect configuration with secret values redacted; never dump complete auth files.

## Suspected compromise

Stop executing suspect packages and rerunning affected jobs. Recommend immediate
isolation of affected runners and suspension of publishing. Preserve redacted
logs, run IDs, cache metadata, package digests and registry timestamps before
cleanup. Obtain authorization for containment or account changes.

Trace all releases sharing the runner, cache or publisher, including monorepo
siblings. Reconcile registry publication times, versions and digests against
approved release artifacts and individual CI run attempts. Include reruns and
failed jobs even when the publish step was skipped, as happened in the
[TanStack incident](https://tanstack.com/blog/npm-supply-chain-compromise-postmortem).
Use retained event SHAs and logs when a PR has since changed or disappeared.
Timing alone cannot attribute a publication to a run.

Compare published tarballs with trusted builds without executing package code.
Inspect the packed manifest for unexpected optional dependencies, Git sources
and lifecycle hooks, and check for added files. Record the publication-to-removal
window and trace downstream installs or deployments, including later reuse
from caches or mirrors. Separate confirmed exposure from unknowns.

Identify exposed credentials by name. Check incident advisories for destructive
behavior triggered by revocation and coordinate prompt rotation from a clean
host. Never test stolen credentials. Before resuming, close the entry point,
rebuild from reviewed source on a fresh runner without restored caches, and
verify package contents and publisher access.

## Apply controls that fit the toolchain

- Keep the lockfile and use the manager's frozen/immutable CI install. Review
  unexpected source, integrity, and transitive changes; never regenerate the whole
  tree simply to silence an audit warning.
- Configure private scopes explicitly to prevent unintended public-registry
  resolution. Verify registry hosts and lockfile destinations without exposing
  authentication. Integrity hashes detect changed bytes, not malicious intent.
- Review lifecycle scripts and downloaded executables. Use script restrictions or
  approval controls supported by the installed manager. Start restrictive in an
  isolated test install, inventory legitimate native/build requirements, then
  allow only justified execution. Do not globally disable scripts and assume the
  app still works, or approve every package to make installation pass. With
  scripts disabled, `npm rebuild` can succeed while running nothing; re-enable
  scripts only for named, reviewed packages.
- Keep install/build jobs away from deploy/signing/publish secrets. Grant writes
  only to the release job and pin third-party actions/tools appropriately.
- For dependency changes, check registry publication dates and official migration
  notes. Use exact direct versions at least 48 hours old, preserving intentional
  peer/workspace ranges. Document skipped newer releases and necessary overrides.
  Where the installed manager and update bot support release-age cooldowns,
  configure them; frozen CI installs do not resolve, so the cooldown must apply
  where versions are chosen (local config and the update bot).
- Review package contents for secrets and unintended files. Inspect lifecycle
  hooks before even a pack dry run; packaging can execute code.

## Publishing, when in scope

Build, test and pack without publishing authority.
Default to cache-free builds in every job that produces release artifacts or
their inputs. Check implicit setup caches, post-job saves and reusable workflows.
Allow a build cache only if all writers are trusted, its scope excludes untrusted
writes and restored contents are verified against an independent trusted source
before use. A digest computed after the build cannot detect poisoned inputs.

Use a fresh publisher with caching disabled, including automatic setup caches.
Verify the trusted build run, commit, digest and contents of each tarball
before publishing those exact bytes. Keep dependency installs, project hooks
and repacking out of this job.
Treat every step with OIDC access as privileged.

Check supported trusted-publishing prerequisites, repository/workflow/environment
identity, release refs, and provenance generation/verification. Prefer short-lived
identity where supported. Provenance describes origin; it does not prove code is
safe. Account protections and credential revocation need explicit authorization.
Prepare a concrete change before asking; do not request replacement tokens when
an existing authorized credential is available. Never publish as a verification step.

Use current official [npm configuration](https://docs.npmjs.com/cli/using-npm/config/)
and [trusted publishing](https://docs.npmjs.com/trusted-publishers/) documentation,
plus the installed package manager's docs. Verify version support rather than
copying flags from another manager or release.

## Verify and report

In a disposable directory with no production credentials, perform a clean frozen
install under the new policy, build native dependencies, run tests/type/lint/build
checks, and inspect package contents. Confirm blocked scripts remain blocked and
approved build paths work. Use advisory and signature checks where supported;
classify unresolved findings by reachable impact rather than scanner count alone.
Report changed controls, legitimate exceptions, installation/build evidence,
publication checks not exercised, and any account actions awaiting authorization.
