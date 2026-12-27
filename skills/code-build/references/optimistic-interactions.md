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

## Reconcile overlapping work

Scope updates to the account, entity and affected views. Track pending changes
by operation. Cancel or ignore stale reads that would replace a newer edit.
Use the server's canonical result and revision when available, then reapply
outstanding changes in order. Serialize conflicting writes if the server
cannot establish ordering. Ignoring an old response alone cannot fix writes
applied out of order on the server.

On rejection remove only the failed change. Restoring an entire list snapshot
can erase unrelated work. Revalidate affected entries and dependent counts.
On timeout the write may have succeeded. Check its status or reuse a supported
idempotency key before retrying. Keep unsaved text available for recovery.

## Verify

Delay a save, edit again, then fail the first request. Verify the latest intent
survives in every affected view and after reload. Test reversed responses,
stale refreshes, rejection, offline recovery, retry and account changes as
applicable. Compare input-to-feedback and confirmation times separately.
