---
name: responsiveness-audit
description: Audit why an app feels slow across everyday workflows, from startup and navigation to feedback, motion and repeated actions. Read-only. Use performance-audit for costs that grow with data size, code-debug for one reported slowdown and code-build for requested fixes.
---

# Responsiveness Audit

Find where people wait or repeat work. Separate how quickly the interface
responds, when the next action works and when the underlying operation finishes.

## Boundaries

Keep the audit read-only. Do not patch code, change settings, clear the user's
cache or submit real transactions. Use existing traces or an isolated local
session with synthetic fixtures and mocked writes. Check for external side
effects before replaying a flow. Keep traces private and omit personal data.
If runtime access is unavailable, continue with a static review and list the
measurements still needed. Handle separately requested fixes with `code-build`.

## Trace the journeys

1. Start with the user's workflows. Otherwise select frequent tasks from the
   routes, tests and product documentation. State how frequency was inferred.
   Include opening the app, navigating to work and repeating a common action
   where relevant. Define a concrete finish, such as typing in the editor.
2. Follow [interaction measurement](references/interaction-measurement.md).
   Trace input through event handling, local state, requests, rendering and
   confirmation. Identify the dependency that actually blocks progress.
3. For startup, navigation or searches, check
   [loading and navigation](references/loading-and-navigation.md). For edits,
   motion and repeated steps, check [perceived performance](references/perceived-performance.md).
4. Challenge each proposed fix. Would it move the wait to first use, show stale
   data, hide failure or break keyboard access? Compare against the simplest
   safe alternative. Keep necessary waits and explain why they matter.

## Report

Lead with the most consequential delay and the journeys tested. Prioritize
correctness risks, then frequency and time or steps lost. Keep estimates
separate from observations. For each finding give the following.

- **Path** — user action, blocking dependency and code location.
- **Evidence** — measured timings and conditions or a static dependency trace.
- **Impact** — what users cannot do yet and how often that matters.
- **Change** — smallest justified fix, tradeoff and required safeguards.
- **Regression check** — repeatable steps, observable outcome and failure case.

Close with paths that worked well, coverage gaps and any unverified assumptions.
