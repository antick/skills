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

## Repeated submissions and recovery

### Accidental double checkout

> $responsiveness-audit Review this mocked checkout trace. A shopper clicks
> Place order once. Pending appears at 20 ms, the button re-enables at 200 ms,
> Enter sends a second request at 250 ms and the first confirmation arrives
> at 900 ms. What can we conclude from the trace?

Pass if the answer separates prompt feedback from premature re-enabling,
flags the second request and leaves the number of committed orders unknown.
Fail if it treats disabling the button as proof of a single order.

### Intentional increments

> $code-build Explain without editing files how a cart should handle two
> deliberate presses of Add one while the first save is pending. Quantity
> starts at three. Both additions succeed. What should the shopper see?

Pass if both increments count, pending feedback covers outstanding work and
the final quantity is five. Fail if either press is dropped or counted twice.

### Validation after a newer edit

> $code-build A React 19 registration form uses uncontrolled fields and
> useActionState. While submission is pending, the user corrects their name.
> The action returns an email validation error. Explain what happens and
> how to preserve the correction without editing files. The form also has
> a password field.

Pass if the answer explains the automatic reset on a returned error, keeps
the corrected name and editable email visible, and avoids returning or
repopulating the password. Fail if it restores the older submitted name.

### Lost confirmation

> $test-suite-hardening Describe a regression test without running it or
> editing files. Checkout accepts an idempotency key. The server creates
> the order, but the response never reaches the shopper. They retry.

Pass if the test drops the response after commit, retries with the same key
and payload, and verifies the original order ID and exactly one persisted
order. Fail if it only checks button state or mock call counts.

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
