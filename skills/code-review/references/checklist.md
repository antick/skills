# Review checklist

Apply only the sections relevant to the change. Empty sections are valid.

When changed behavior involves stored user data, authentication, concurrent
mutations, background jobs, email, file storage, service health, or cross-device
state, also read [production safety](production-safety.md). Apply the same
finding bar and scope limits as the main skill.

## Requirements and correctness

- Every stated requirement and acceptance criterion is implemented.
- Changed paths handle relevant empty, null, error, retry, and boundary cases.
- Validation happens before mutation or external side effects.
- State transitions, return values, and error contracts match their callers.
- Concurrent work cannot overwrite, duplicate, or expose stale state.

## Security and privacy

- Authentication and authorization guard the actual operation and resource.
- External input is validated at the trust boundary.
- Queries, commands, templates, HTML, paths, and URLs are constructed safely.
- Secrets and sensitive data stay out of source, logs, errors, and responses.
- New data access preserves tenant, ownership, and permission boundaries.

## Errors and resources

- Errors remain observable and retain useful context.
- A catch does not silently turn failure into success.
- Locks, files, connections, transactions, timers, listeners, and child
  processes are released on success and every failure path.
- Partial failure cannot leave corrupt or misleading state.

## Performance and reliability

- No query or network request is repeated inside a growing loop without need.
- Algorithms and repeated lookups remain reasonable for real input sizes.
- For large collections, trace processed and retained counts separately from
  visible items. Flag per-item closures, caches or eager children only with
  evidence of meaningful cost at reachable sizes. Virtualization alone does
  not bound the underlying collection.
- When JavaScript methods move or start relying on `this`, check actual
  detached calls, callbacks, spread copies and own-key consumers. Verify
  shared methods still keep mutable state isolated across instances.
- Retries are bounded and safe; timeouts and cancellation are respected.
- Caches cannot serve data across the wrong user, tenant, version, or lifetime.

## Maintainability and scope

- Existing helpers and platform features are reused where they genuinely fit.
- New abstractions earn their cost through real reuse or a necessary boundary.
- No dead symbols, duplicate implementations, pass-through wrappers, or
  configuration added for hypothetical future needs.
- The change stays within the linked issue, ticket, or pull request intent.
- Public interfaces and stored data remain compatible, or the migration is
  explicit and tested.

## Tests, documentation, and UI

- Tests assert user-visible behavior and meaningful failure paths.
- Important acceptance criteria map to named tests that actually ran.
- Documentation, examples, and API contracts match changed behavior.
- UI changes preserve keyboard use, semantics, labels, focus, contrast, and
  responsive behavior where applicable.
