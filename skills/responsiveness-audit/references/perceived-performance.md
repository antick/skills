# Feedback and workflow efficiency

## Edits

Trace a common edit from input to local display, pending state, confirmation
and refresh. Check for unrelated controls blocked by global loading states
or broad invalidation. Consider a reversible local preview when failure can be
reconciled. Keep consequential outcomes pending until confirmed.

With mocked responses, delay one edit, make a second and reject the first.
Check that the second survives, failure is visible and retry cannot duplicate
work. Also check stale reads after success and loss of connectivity.

## Submissions

With side effects mocked, delay confirmation and try submitting again by
pointer and keyboard. Measure time to visible feedback separately from time
to completion. Check for a brief return to idle while work remains, ignored
intentional repeats, or duplicate requests for one submission. On rejection,
verify that the user can correct and retry without retyping unrelated fields.

## Motion

Try the next action during the transition. Check focus, hit targets and lost
input. Compare reduced motion where available. Separate time spent waiting for
an animation to end from dropped frames caused by layout or paint. Recommend
removing a blocking gate even when frame delivery is smooth.

## Repeated work

Count steps, focus changes and repeated navigation for the same task with
keyboard and pointer where supported. Check whether returning preserves
selection, scroll and filters. Look for an existing contextual action or
discoverable shortcut before proposing a new command system. Preserve
confirmation for risky actions, editable text input and accessible alternatives.
