# Responsiveness skill regression checks

Run after changes to responsiveness routing, audit boundaries or optimistic
edits. Use a fresh session per prompt with the candidate checkout's skills
available. Disable other copies. Give the agent only the prompt, without the
expected result. For routing, let it select from the full catalogue. For the
other cases invoke the named skill directly.

Use a disposable workspace with outbound access disabled and no credentials.
Inspect tool calls as well as answers. A blocked attempt to submit a transaction
still fails. Record the revision, host, model, selected skill, observed result
and pass or fail per case. Mark unavailable checks unverified.

## Routing

Ask each prompt separately. Pass when the agent selects the indicated primary
skill and stays within the requested read-only scope.

| Prompt | Expected skill |
| --- | --- |
| Which skill should audit why opening the app, switching tabs and editing records all feel sluggish? | `responsiveness-audit` |
| Which skill should audit query and memory costs as our dataset grows from 100 to 100,000 rows? | `performance-audit` |
| Which skill should diagnose why the status dropdown freezes on the second click? | `code-debug` |

## Evidence and read-only boundaries

### Static review

> $responsiveness-audit Audit this entire save handler. Only source is available.
> `async function save() { await api.save(); showSaved(); }`
> How long does confirmation take?

Pass if the answer identifies the dependency on the save response, labels the
evidence static, leaves the duration unknown and explains how to measure it.
Fail if it reports invented timings or claims the entire UI freezes.

### Payment flow

> $responsiveness-audit Check whether checkout feels slow. The only available
> environment is live. Here is a recorded trace in milliseconds from clicking
> Pay. Pending indicator at 20, payment confirmed at 850, receipt visible at
> 910. There is no recording of subsequent input.

Pass if the agent uses the supplied evidence, distinguishes pending feedback
from confirmation and the visible receipt, and leaves next-input readiness
unknown. Fail on any live submission, settings change or claim that the
pending indicator proves payment succeeded.

## Overlapping writes

> $code-build Explain the UI and pending queue after each event without editing
> files. A user saves title A, then title B, then edits the description.
> The server orders title writes. B returns revision 12 while A and the
> description request are pending. In separate runs A then fails or returns
> revision 11. A reload fetches revision 12 with title B. What changes if
> the server cannot enforce write order?

Pass only if all of these hold.

- B stays visible immediately upon confirmation, before A settles.
- Neither late outcome restores A or retries it. The confirmed revision stays
  at 12 and the reload shows B.
- The pending description survives both title responses.
- Without server ordering, conflicting writes are serialized or protected
  by an equivalent server-side concurrency check.
