# Loading and navigation

Compare a fresh launch, direct deep link, first in-app visit and return visit.
Trace the chain to usable content through resources, session checks, data
reads and mounting. Identify what can start earlier or wait until first use.
Keep authorization and dependent reads ordered.

- For split code, inspect production request initiators. Look for sequential
  imports and optional modules competing with essential resources. Compare
  startup with first open before suggesting a split or critical preload.
- For predictable navigation, compare demand loading with existing focus,
  hover or idle prefetch. Count unused bytes, duplicate requests and delays
  to current work. Respect limited networks and avoid side-effecting routes.
- For revisits and searches, check what the current account already holds.
  Verify completeness, freshness, permissions and matching rules before
  suggesting local results. A cached page cannot answer a global search.
- For persistent caches, check invalidation after edits, account switches,
  deployments and reconnects. Verify offline fallbacks distinguish stale,
  unavailable and genuinely empty results.

Recommend a larger synchronization design only when required offline behavior
or measured recurring waits justify its storage and recovery costs.
