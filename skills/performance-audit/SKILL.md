---
name: performance-audit
description: Audit how queries, jobs, polling, scripts, and client memory scale with data size. Use for scalability audits, unbounded reads, or large collections that retain too much memory. Verify with query plans or memory profiles on synthetic workloads and rank fixes. Read-only. Use responsiveness-audit for delays across user workflows, code-build for fixes and code-debug for a single reported slowdown.
---

# Performance Audit

Find work whose cost keeps growing as the data grows, prove it, and rank the
fixes by impact and frequency. Follow the client or database path as relevant.
For a client-only audit, start with the collection and skip database checks.

## Boundaries

- Read-only. Do not edit code, create migrations or indexes, file issues, or
  change data unless the user separately asks; fixes then go through `code-build`
  and the repository's approval rules.
- Measure database work only on a local or disposable database that mirrors production schema,
  policies, and roles. Load synthetic rows only inside `BEGIN … ROLLBACK`. Never
  write to shared, staging, or production environments.
- Remote evidence, such as query statistics or slow-query logs, is read-only and
  needs the user's authorization. Report counts, timings, and plans, never row
  contents or personal data.
- Never recommend deleting audit or compliance history to save time. Separate
  storage growth from read cost.

## 1. Map growth

1. List the tables that grow with use: one row per visitor, request, message,
   event, order, appointment, upload, or audit entry. Note which are never
   deleted and which state flags are never cleared (for example a `*_pending_at`
   kept after sending, or records that stay in an open status forever).
2. Mark bounded tables and say why: catalogs, staff accounts (headcount),
   tenants, reference directories (sized by the outside world, not by usage).
3. Find how often each path runs: client polling (`setInterval`, effects that
   refetch), scheduled jobs and their intervals, list endpoints, imports, and
   batch scripts. Frequency times growth decides severity.

## 2. Hunt the patterns

Search the API, background jobs, scripts, client code, and migrations. For each
hit, trace the relevant code and callers before calling it a finding.

- **Exact totals on lists:** `count(*)` beside a page. Bound it with a capped
  count (count up to a limit and report "N+") or drop the total.
- **Unsortable order:** `ORDER BY CASE WHEN $direction …`, or one CTE feeding
  both the page and the count, which materializes every match. Use a fixed
  direction per statement, an ID tie-breaker, and a separate capped count.
- **Deep or unbounded paging:** `OFFSET` with no cap, list endpoints or JSON
  aggregation with no `LIMIT`. Prefer keyset pagination for deep lists.
- **Missing or unusable indexes:** filters and orders without a matching index
  (`(tenant_id, created_at, id)` is a common list index); columns cast or wrapped
  in the predicate (`id::text ILIKE`, `lower(email) =` without an expression
  index); `VALUES` or `LATERAL` expansions that hide a column from the planner;
  foreign-key lookups made by jobs without an index.
- **Row-level security:** non-leakproof predicates (`ILIKE`, `LIKE`, most casts
  and functions) cannot be used as index conditions under row-level security,
  while plain equality on UUID and text can. Check `pg_policies` and
  `pg_proc.proleakproof`. Policies can also apply to security-definer owners, so
  results as a local superuser can mislead.
- **Jobs reading history:** due-work queries without an index on the due column,
  or whose set grows because finished rows keep their flag.
- **Per-row loops in transactions:** one statement or audit call per row inside a
  locked transaction, and N+1 queries in request handlers. Prefer set-based
  statements and batched inserts.
- **Client collections:** count records fetched, processed, retained and rendered
  separately. A virtualized view can show 20 rows while holding models for every
  record. Trace eager child objects, per-item closures, duplicate metadata and
  caches. Check whether paging actually releases earlier pages.
- **Client amplification:** effects whose dependencies restart an interval or
  refetch on every state change, and duplicate concurrent requests.
- **Bulk scripts:** staging tables queried before `ANALYZE`; updates that rewrite
  rows already in the target state (missing a `WHERE` guard on the current value).
- **Batches without progress:** selections that return the same first rows on
  every run.

Translate these patterns to the actual engine and ORM; verify engine-specific
claims against official documentation. Some engines commit implicitly on
statistics or schema commands (MySQL's `ANALYZE TABLE` does), so check that the
rollback still holds there.

## 3. Prove each candidate

### Client memory

Use bounded local synthetic data and a production build when available. Keep
the viewport and features fixed while varying record count, then vary width or
children per record separately. Compare small, typical and large cases within
device limits. In fresh sessions, wait for readiness and record retained heap,
live object counts and rendered elements before and after the same interaction.
Use comparable garbage collection points and repeat noisy samples. Keep heap
snapshots private.

Trace which references keep objects alive. Compare extra retained bytes per
additional record with the raw data alone where feasible. Report measured
growth separately from static estimates. A large live dataset alone does not
prove a leak or avoidable overhead.

### Database work

1. Confirm the indexes (`pg_indexes`), policies (`pg_policies`), and grants the
   query meets. A partial index is used only when the planner can prove the
   query predicate implies the index predicate.
2. Load a realistic synthetic volume in a rolled-back transaction, `ANALYZE` the
   tables, then run the repository function as the application's runtime role
   with its tenant or session settings, and `EXPLAIN (ANALYZE, BUFFERS)` its
   statements. Application code usually opens its own pooled connection, which
   cannot see uncommitted rows: run the function on the same transaction or
   client by passing the transaction handle, or capture its SQL and run that
   inside the transaction. Never commit the synthetic rows. Reuse an existing test helper that explains every statement when
   the repository has one.
3. Keep distributions realistic: rare filter values as rare as in production,
   one-to-one relationships kept one-to-one. Skewed seeds change the plan. Rows
   created by triggers are invisible to later parts of the same statement, and
   tiny tables are scanned whatever the indexes.
4. Record before and after timings at two volumes. A finding is **measured** when
   you timed it and **static** when it rests on code and plan shape; say which.

`EXPLAIN ANALYZE` executes the statement. Run it only on the disposable database,
and never on statements with side effects outside the rolled-back transaction.

## 4. Rank

Prioritize a demonstrated memory limit or crash even on an infrequent path.
Otherwise order by frequency times growth: per-tab polling, then list pages, frequent jobs,
daily jobs, then manual scripts. A correctness or cross-tenant data issue found on
the way ranks above every performance item.

## Output

Start with a one-line verdict and the volumes tested. Then one entry per finding,
most severe first, with a blank line between labels:

```markdown
### <Severity>: <path in plain words>

**Where:** `path/to/file.ts:line`

**Runs:** How often, and who or what triggers it.

**Grows with:** The dataset, dimensions and work that scale together.

**Evidence:** Measured or static. Give plans and timings or heap and object counts by size.

**Fix:** Smallest justified change and any approvals it needs.

**Regression test:** The behavior, memory budget or plan shape to verify.
```

Finish with **Checked and fine** (with why each path is bounded), **Gaps**
(volumes not tested, missing statistics such as `pg_stat_statements`,
environments not checked, and plan effects of uncommitted rows, such as an empty
visibility map that makes index-only scans look worse than in production), and a statement that the audit made no changes.
