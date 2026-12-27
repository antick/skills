# React web performance

Start with the affected route or interaction. Use the order below when the
bottleneck is unknown. Follow measurements when available. Use the project's
existing loaders, bundler, and cache conventions.

## 1. Request waterfalls

When a page needs two independent reads, sequential waits put both latencies
on the critical path. For example, after access checks pass:

```diff
-const profile = await getProfile(id)
-const alerts = await getAlerts(id)
+const [profile, alerts] = await Promise.all([getProfile(id), getAlerts(id)])
```

Keep dependent or ordered work sequential. Only overlap calls when both can
safely run even if one fails. Move optional reads behind their guards. If a
child effect waits for a parent fetch just to mount, start independent reads
in the route loader. Verify overlap in a trace and test skipped and failed paths.

## 2. Initial JavaScript

An editor imported by a shared layout can slow every route. When only an
optional dialog uses it, load it on demand with the framework's split point
or `lazy(() => import('./Editor'))` under a suitable Suspense boundary.
Render it only when needed. Keep immediately visible content on the initial
path if splitting adds a wait. Compare production route chunks and time to
open the dialog, including loading and failure states.

## 3. Server work and payloads

With Server Components, keep static layout on the server and put the client
boundary around the interactive control. Instead of passing a whole public
catalogue to a badge that only shows a count, pass the count. Keep fields
needed for client interactions. Compare serialized bytes and count repeated
reads within one request before adding deduplication. Follow the
[privacy and cache rules](react-component-resilience.md).

## 4. Client requests

Two panels fetching the same account on mount can double the work. Reuse a
route result or an existing shared query keyed by the same tenant, account,
and inputs. Keep independent freshness or permission scopes separate. Check
actual network calls on mount, navigation, and account changes, including
invalidation after edits. Preserve [effect cleanup](react-effect-cleanup.md).

## 5. Repeated renders

An effect that copies filtered rows into state adds a second update. Derive
`rows.filter(matches)` during render when the result has no independent edits.
Subscribe to the field a component displays when the store supports selectors.
For expensive pure initial state, use `useState(() => parse(seed))` instead of
`useState(parse(seed))` only when later seed changes should be ignored.
Keep browser storage out of server rendering. Profile commits and duration
before adding memoization.

## 6. Rendering large views

Mounting thousands of rows, even in hidden panels, can make typing or scrolling
slow. Defer an unopened panel if its state and effects need not exist yet.
For long lists, consider existing pagination or windowing where search, focus,
and assistive technology still work. Compare DOM size, layout and paint time,
scrolling, and first open with representative data.

## 7. Navigation and interaction

Inspect the production request chain to the first usable view. Preload critical
modules only when late discovery delays that view. For likely next destinations,
reuse router prefetch on focus or hover, or schedule optional work after the
current view is usable. Respect data-saving preferences, account scope and
freshness. Prefetch only safe reads. Compare cold start, first navigation,
return visits and wasted bytes, including when the user never follows the link.

For searches, reuse complete, authorized local data when it matches server
semantics. For edits, follow [optimistic interactions](optimistic-interactions.md).
Compare visible feedback with confirmed completion under delayed responses.
