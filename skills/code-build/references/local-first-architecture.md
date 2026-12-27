# Choosing local-first storage

Start with the required behavior during slow connections, disconnection and
restart. Identify the source of truth, permitted staleness and data that may
remain on this device. Choose the smallest design that meets those needs.

| Need | Starting point |
| --- | --- |
| Faster revisits within a session | Scoped in-memory query cache and background refresh |
| Immediate reversible edits | [Optimistic interactions](optimistic-interactions.md) |
| Offline reading across restarts | Bounded persistent snapshot with freshness and eviction rules |
| Offline edits that survive restart | Durable pending operations and explicit reconciliation |

Reuse existing storage and sync libraries. Compare their conflict, recovery
and maintenance costs before introducing a custom protocol. Keep partial
datasets visibly scoped. A cached subset must not imply complete search.

## When durable offline editing is required

1. Partition storage, subscriptions and queues by account and workspace.
   Keep sensitive data within product policy. Stop replay on sign-out or
   revoked access. Follow the product's retention rules for pending work.
2. Render from a local observable view. Persist the edit and queued operation
   atomically before promising local durability. Include a stable operation
   ID and base revision. Distinguish queued, synchronized and failed states.
3. Coordinate writers across tabs or processes. Use a single replay owner or
   equivalent coordination plus server deduplication. Preserve dependent
   order, retry transient failures with bounded backoff and surface permanent
   rejections. Recheck authorization on the server.
4. Resume incremental changes from a durable cursor. Apply deltas, deletions
   and cursor advancement atomically. On gaps or expired cursors, rebuild
   from a snapshot and reconcile pending edits. Define conflict handling per
   field or operation. Preserve competing edits for user resolution where
   automatic merging could lose work.
5. Version migrations and bound storage. Evict recoverable cache entries
   first. Handle quota failure explicitly and never silently drop pending work.

Test restart before acknowledgment, duplicate delivery, conflicting devices,
two open tabs, offline schema upgrades, revoked permissions and account
switches. Verify convergence after reconnect and recovery from interrupted
migration or storage loss. Document any limits on durability.
