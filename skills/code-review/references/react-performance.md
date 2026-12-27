# React web performance review

Trace a changed line to a supported route and user action. Compare the old and
new paths. Start with the first applicable row unless evidence points elsewhere.
The order guides investigation. Use the main review rubric for severity.

| Area | Regression to check and possible fix | Evidence and exceptions |
| --- | --- | --- |
| Waterfalls | A child now mounts after a parent fetch before starting an independent read. Start both in the loader. | Trace request start conditions. Keep waits required for authorization, input, ordering, or failure handling. |
| Initial JavaScript | A shared layout now imports an editor used only on demand. Split at the dialog. | Confirm inclusion in initial production chunks and check first-open cost. A source import alone cannot establish that shipped bytes increased. |
| Server work | A badge now receives a full list instead of a count, or siblings repeat a server read. Pass the count or reuse the request result. | Check serialized fields, client interactions, and actual reads after framework deduplication. Preserve access boundaries. |
| Client fetching | Two panels now fetch the same account separately. Reuse the route result. | Confirm duplicate calls with equivalent inputs, permissions, and freshness. Exclude development-only effect replay and intentional revalidation. |
| Re-renders | An effect now copies derived rows into state, or a broad subscription updates an expensive view on unrelated edits. Derive rows directly or select the needed field. | Trace the extra update and its cost. Exclude independently edited state. A render count alone does not establish a slowdown. |
| Rendering | A closed tab now mounts a large table on page load. Consider mounting on first open. | Verify realistic row counts and layout or scripting cost. Check state preservation, keyboard focus, and first-open latency. |
| Feedback | A reversible edit now waits for a full cache refresh or replaces usable content with a spinner. | Trace the newly blocked action and invalidation scope. Preserve required confirmation and freshness checks. |
| Reconciliation | A failed save restores a snapshot over a later successful edit. | Trace two overlapping edits and a stale read. Verify operation ordering and recovery after retry. |
| Navigation | New speculative downloads compete with startup or a local search now waits for remote results. | Check actual request timing and unused bytes. Confirm local coverage, permissions and freshness before recommending reuse. |
| Motion | A transition delays focus or ignores the next input. | Try acting mid-transition. Separate blocked input from layout or paint cost and check reduced motion. |

Report the trigger, added work, user impact, and smallest safe correction.
Distinguish what the code proves from measured timings. For example, a trace
can show two independent reads now run in series. Without timing data, describe
the added dependency and omit a latency estimate. Skip speculative findings
such as missing memoization without evidence of expensive repeated work.
