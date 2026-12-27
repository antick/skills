# GitHub Actions and public-repository review

Review workflows together with invoked scripts, local/composite actions,
reusable workflows, and release consumers. Include non-PR entry points such
as comments, dispatches, tags, releases, and scheduled automation. Record the
event, actor, checked-out ref, attacker-controlled inputs, effective privileges,
runner, and outputs for each security-sensitive job.

## Execution and privilege boundaries

Use GitHub's [secure use reference](https://docs.github.com/en/actions/reference/security/secure-use)
for workflow controls:

- Trace untrusted expression values into shell or generated programs,
  including `github-script` code and writes to `$GITHUB_ENV` or `$GITHUB_PATH`,
  which control later steps. Passing input through an environment variable
  still needs safe quoting and use.
- Determine effective token permissions and secret availability per job,
  including inherited settings. Omitted YAML permissions do not alone prove
  write access. Inspect checkout credential persistence and later commands.
- Check remote actions for full commit pinning or verified workflow lockfile
  coverage, including transitive actions. A tag in an onboarded workflow with
  valid `.github/workflows/actions.lock` coverage is pinned. File presence alone
  is insufficient: verify onboarding, entries, source identities, and upkeep.
  External reusable-workflow calls still need full SHA pins; inspect their
  dependencies in the source repository and local workspace actions separately.
  Use read-only verification; report unavailable verification as a coverage gap.
  Check executable downloads for integrity and containers for immutable digests.
  Pinning alone does not establish that code is trustworthy, and a pinned
  action can still pull unpinned code at run time (nested composite `uses:`,
  Docker `FROM`, a downloaded CLI defaulting to the latest release). See GitHub's
  [lockfile guidance](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles).
- Inspect self-hosted runner reachability from untrusted jobs, isolation,
  persistence, and access to internal networks or credentials.

Use the [workflow event reference](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows)
to reason about `pull_request`, `pull_request_target`, and `workflow_run`:

- Trace whether a privileged context checks out, installs, builds, tests, or
  otherwise executes contributor-controlled content. Recent `actions/checkout`
  refuses common fork-PR checkouts there; `allow-unsafe-pr-checkout: true`, old
  pins, and manual fetches bypass that guard. Public repos block
  `pull_request_target` by default unless an event policy allows it; check the
  effective policy rather than assuming either way. A metadata-only labeling
  workflow is not vulnerable merely because it uses `pull_request_target`.
- For workflow chaining, validate origin, triggering event, branch, run identity,
  and artifact association before trusting outputs. Successful completion does
  not make a contributor-produced artifact trusted.
- Follow cache, artifact, and generated-file movement between untrusted and
  privileged jobs. Report poisoning only when the producer can influence data
  the privileged consumer actually uses across an allowed platform boundary.
  Check `cache-mode` where supported: release jobs need no cache restore, and an
  explicit write mode on a low-trust trigger overrides the read-only default.
  Inspect implicit setup caches and post-job saves separately from token
  permissions. Follow reusable workflows. An implicit read default allows a
  callee to request writes, while an explicit caller limit caps access.
  Download cross-run artifacts by run ID and extract them safely.
- Account for fork policies, approval gates, and exact event semantics. Do not
  assume all fork jobs receive secrets or that an approval makes code safe.

## Cloud credentials and release authority

For [OIDC](https://docs.github.com/en/actions/concepts/security/openid-connect),
inspect `id-token` permission alongside the provider's audience, subject, repo,
ref or environment restrictions, and granted role. OIDC issuance alone does
not confer cloud access. `id-token: write` applies to every step in the job, so
a publish job that also builds or runs project code exposes its token. An unavailable provider trust policy is a coverage gap;
do not assert that any fork can assume a role without evidence.

Trace who can choose release source, modify tags, approve environments, obtain
publishing authority, or replace artifacts. Examine registry trusted-publishing
configuration if accessible. Check that attestations bind the intended source,
builder, and artifact, and that consumers verify what they rely on. Missing
attestations alone are a hardening opportunity, not a proven compromise.

## Hosted controls and public exposure

Inspect live settings with read-only tools where available; record which
settings could not be inspected. Follow pagination for list APIs. Relevant
surfaces include:

- Visibility and default branch; branch protection and effective organization
  or repository [rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets),
  enforcement mode, bypass actors, required reviews/checks, and tag protections.
  A ruleset in evaluation mode is not enforced. CODEOWNERS does not by itself
  require approval, and a missing local file says nothing about hosted rules.
- Actions permissions, permitted actions, fork approval and token policies;
  environment restrictions and reviewers; runner groups and release access.
- [Secret scanning](https://docs.github.com/en/code-security/concepts/secret-security/secret-scanning),
  push protection, code scanning, dependency alerts, and their actual coverage.
  Do not equate unavailable alert access with no alerts. A missing vendor-specific
  scanner does not prove vulnerabilities or justify a severity by itself.
- Public logs, downloadable artifacts, packages, history, and documentation
  that expose sensitive material; disclosure instructions in SECURITY.md and
  available private reporting channels. Avoid copying sensitive payloads into
  a public issue or report destination.

Public visibility changes who can supply inputs and retrieve outputs; it is
not itself a defect. Explain the specific authority or data at risk. Missing
process documents or defense-in-depth controls belong in hardening observations
unless evidence establishes a concrete attack path.
