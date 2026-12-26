# React Component Resilience Review

Apply this when the change touches React web components, providers, or hooks.
First establish how the app runs: server rendering, Server Components, more than
one root, iframes or pop-out windows, `<Activity>`, and the installed React
version. Skip every row whose condition the app does not meet.

| Condition | Report when |
| --- | --- |
| Server rendering | Render code, including a `useState` initializer, reads `window`, `document`, `localStorage`, or `navigator` without a safe server path. `"use client"` is not a safe path |
| Hydration | The first client output differs from the server output, or a saved preference visibly flashes the wrong state |
| Inline script | It inserts an unescaped dynamic value, or the project's Content Security Policy blocks it |
| Several copies on a page | A fixed DOM ID makes a label, `aria-*` reference, or script target the wrong copy |
| Injected props | `cloneElement` targets a child that is lazy, wrapped, or from a Server Component, so the prop does not arrive |
| Server Components | A client component receives a secret or private field, even one it never displays |
| Server Components | Several components repeat the same expensive read in one request without `cache()` or framework deduplication |
| Iframe or pop-out window | Listeners use the global `window` while the component renders in another document |
| `<Activity>` | Hidden content leaves a global style, playing media, or another DOM effect active. Check content that starts hidden too: its effects have not run, so a cleanup cannot help |
| `useMemo` | Behavior breaks, not just slows down, when the value is recalculated |

## Severity and evidence

Name the component, the condition, and a real route or caller that meets it. A
condition that only a future use could meet is not a finding.

- Use `CRITICAL` when a usable credential or another person's private data
  reaches the browser, or a script inserts attacker-controlled input.
- Use `HIGH` when a supported page fails to build or render.
- Use `MEDIUM` for reachable wrong behavior, such as a clashing ID, a dead
  shortcut, or a hydration mismatch that shows wrong content.
- Use `LOW` for a brief visual flash or a small repeated read.

These are not findings:

- A browser API used only in an effect or event handler, unless it causes a visible
  flash covered by the hydration row.
- A portal that renders into the same document and uses the global `window`.
- A fixed ID on an element that can appear only once.
- `useMemo` used only for speed.
- Missing `useId`, `cache()`, or taint APIs without a demonstrated failure.

Recommend the smallest fix. For exposed data, select the needed fields on the
server; do not recommend experimental taint APIs as the fix.
