# Performance Optimization

Optimize an observed bottleneck under a representative workload. Do not replace
measurement with intuition or claim an improvement from code shape alone.

## Define the experiment

Read instructions, architecture, runtime versions, instrumentation, and tests.
Identify the slow user action or workload, relevant metric, target, and constraints.
Specify dataset size, concurrency, device/runtime, build mode, network, cache state,
and measurement method. Use existing telemetry and bounded local profiling; do
not load-test production or export private traces without authorization.

Capture a repeatable baseline with multiple samples when noise matters. Distinguish
startup/warm operation, median/tail behavior, CPU/wall time, allocation/retention,
and client/server/network time. Keep raw measurements and environment details in
the normal task artifact location without secrets or customer data.

## Trace the cost

Use the profiler appropriate to the actual runtime and installed tools. Follow
the critical path: input, rendering/compute, I/O, storage, serialization, and
external calls. Confirm which stage dominates before choosing a change.

### React web

When the cause is unclear, investigate in this order. Follow a trace that points
elsewhere first. Skip stages the affected route does not use.

1. Trace the interaction through loaders, server calls, and effects. Mark which
   requests need earlier results or authorization and which merely start late.
2. Inspect the production chunks loaded before the route becomes usable. Trace
   large imports to their entry point. Measure first use too if deferring code.
3. Count server reads per request after deduplication and measure serialized
   data crossing into client components.
4. Match network requests to cache keys and effect triggers. Profile React
   commits and browser layout and paint during the same interaction.
5. Inspect individual computations only when CPU samples show meaningful cost.
   Compare the original user-facing metric even if the computation gets faster.

### Common candidates across runtimes

- Rendering: identify repeated work and actual rerender causes before memoization.
- Bundles/startup: inspect shipped chunks, imports, initialization, and lazy-load
  tradeoffs rather than comparing source file sizes.
- Queries: inspect query shape and execution evidence with representative data;
  indexes have write/storage costs. Executing query plans needs a safe target.
- Caches: specify keys, scope, invalidation, TTL, memory bound, and stale-data
  contract. Never share tenant/private data through an under-scoped key.
- Concurrency: bound queues and in-flight work; measure rate limits, contention,
  backpressure, and cancellation instead of parallelizing everything.
- Memory: distinguish temporary allocation from retained growth using comparable
  lifecycle samples. Verify listeners, timers, subscriptions, and buffer disposal.

### Large collections

Benchmark a production build with small, typical and large synthetic inputs.
Hold features, viewport and runtime constant. Start each sample in a fresh
context, wait for readiness, then repeat the same scroll, page or edit sequence.
Record processed and rendered counts, retained heap at comparable collection
points, peak allocation and interaction latency. If supported, force garbage
collection only in isolated profiling runs, outside timed interactions.

If profiles show many copies of the same behavior, compare shared functions
or prototype methods with per-instance closures, bound methods or arrow fields.
Keep mutable state and caches local to each instance. Scope shared behavior to
the owning configuration when plugins differ. For rarely used child objects,
measure lazy creation against first-use latency and repeated access costs.

Before moving methods, exercise detached calls, callback consumers, key
enumeration and spread copies. A method using `this` can lose its receiver,
and spread omits inherited methods. Preserve supported calls and instance
isolation. Treat incompatible changes as migrations requiring explicit scope.

## Change one causal factor

Protect affected behavior with existing tests and representative failure cases.
Prefer deletion of proven redundant work, better algorithms, batching, or existing
platform facilities before adding caches or new infrastructure. Check current
official docs for version-sensitive optimizations. Preserve ordering, consistency,
access controls, accessibility, and error behavior.

Run the same workload after each coherent change. Reject or revise changes whose
benefit disappears under comparable conditions or shifts unacceptable cost to
another operation. Avoid fixed timing assertions in ordinary unit tests; use the
project's performance budgets with tolerances and controlled environments.

## Report evidence

Run available tests and relevant type/lint/build checks. Present baseline and
final measurements, sample counts, environment, tradeoffs, and target attainment.
Distinguish measured improvement from expected benefit and untested production
behavior. If a profiler/device/service is unavailable, provide bounded hypotheses
and the next measurement; do not label speculative cleanup an optimization win.
