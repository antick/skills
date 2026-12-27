# Measure a journey

Use existing platform profilers, test recordings or traces from a production
build when available. Record build, device, data size, cache state, network
conditions and sample count. Compare like runs, repeat noisy cases and report
a typical value and spread. Keep cold starts separate from warm returns.

For each run mark elapsed time from launch or input to each applicable event.

| Event | How to recognize it |
| --- | --- |
| First feedback | First visible or accessible acknowledgment of that input |
| Useful result | Intended content appears or the edit is reflected locally |
| Ready for the next action | A follow-up input actually works and is retained |
| Confirmation | The authoritative result arrives and the UI reconciles it |

For example, open search, type immediately and select a result. A painted
dialog can still drop the first keystroke. Check the resulting query and
selection. A spinner counts only as feedback.

Align frames with input dispatch, busy main-thread intervals, layout, paint
and the request timeline. Compare normal and simulated slow responses while
holding device and data fixed. If feedback moves with the response, trace
the await or subscription that links them. If it stays slow with cached
data, inspect computation, rendering and transition gates.

Use timings only for events the tools can observe. A request duration alone
cannot establish what the user waited for. Label missing milestones unknown.
Base regression targets on product budgets or a repeatable baseline.
