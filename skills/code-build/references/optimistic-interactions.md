# Optimistic interactions

For each frequent edit, decide what can appear immediately, what requires
confirmation and how the user recovers. Prefer the project's mutation and
cache primitives. Keep server authorization and validation authoritative.

- For reversible changes such as starring a record, show the intended state
  immediately when the client can reconcile failure. Indicate pending work.
- For payments, access changes and irreversible actions, acknowledge input
  promptly but wait for the authoritative outcome before claiming success
  or enabling dependent actions. Prevent duplicate submissions.
- Keep unrelated controls usable. Preserve input, selection and focus through
  background refreshes. Announce failures accessibly and offer recovery.

## Repeated submissions

Decide what a repeat means. Block accidental resubmission of one order, count
each intentional increment, and combine or supersede edits only when earlier
values can be discarded. A queue preserves order but can still submit twice.
Enforce one effect per intended order on the server even across tabs and retries.

Derive pending feedback from the operation through settlement. Capture submitted
values at dispatch so a delayed action uses the right input. Preserve correctable
input on failure and define when to clear fields and result messages. A late
completion must not erase a newer draft or repopulate a reset form.

With React 19 [useActionState](https://react.dev/reference/react/useActionState),
use `isPending` for queue feedback and read submitted fields from the action's
`FormData`. Calls to the same dispatcher run sequentially. Return expected
validation failures as state when later actions should proceed. An unexpected
throw reaches an error boundary and cancels queued actions.

React [resets uncontrolled fields](https://react.dev/reference/react-dom/components/form)
when a form action resolves, even if it returns validation errors. Keep editable
drafts in controlled fields, or return only safe submitted values as defaults
when editing is blocked during submission. Never echo passwords or tokens in
action state. Verify that a late validation result leaves newer edits intact.

## Reconcile overlapping work

Scope updates to the account, entity and affected views. Track pending changes
by operation. Cancel or ignore stale reads that would replace a newer edit.
Track local intent order separately from server revisions. Serialize conflicting
writes if the server cannot enforce their order. Ignoring a late response
cannot undo a stale write already applied on the server.

Settle each response against its own operation. Never replace confirmed state
with an older revision. When a newer title is confirmed, stop displaying or
retrying earlier title replacements even if their responses are still pending.
A late success or rejection for those replacements must leave the title intact.
Reapply only pending changes still valid against the confirmed state, in intent
order. Preserve independent edits and avoid replaying increments or other
operations already included in the result. If inclusion is unclear, reconcile
with the server before replaying.

On rejection remove only the failed change. Restoring an entire list snapshot
can erase unrelated work. Revalidate affected entries and dependent counts.
On timeout the write may have succeeded. Check its status or reuse a supported
idempotency key before retrying. Keep unsaved text available for recovery.

## Verify

Save title A then B. Confirm B first and check that B stays visible while A
is pending, after A fails or returns an older revision, and after reload. Keep
an unrelated pending edit visible throughout reconciliation. Test
stale refreshes, rejection, offline recovery, retry and account changes as
applicable. Compare input-to-feedback and confirmation times separately.
