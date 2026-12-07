# Rotation handoff and public history cleanup

## Status

App changes and the authorized rewrite of public `main` are complete. GitHub still serves superseded commits by hash. Any request to remove those copies requires separate authorization.

## Why

A newer physical pose can leave an older UIKit handoff pending. The Home-swipe hint can point to the wrong edge when UIKit keeps its orientation, and the timeout test accepts some incorrect rendered poses. An older public commit also retains material unrelated to Rotation Lab.

## Changes

- Supersede a pending handoff when the device reports a newer supported pose. Ignore stale callbacks and wait for the latest Metal frame to settle before requesting another handoff. Preserve the rendered target through timeouts and compensate for any late native orientation changes.
- Point the Home-swipe hint to the bottom edge for the orientation shown in the **iOS** readout.
- Score the rendered pose and UIKit’s native match independently in the tests. Compare angles modulo 360° after mapping the two orientation enums, and check the held pose again after the timeout window.
- Rebuild only the affected end of public `main`, preserving the earlier history and the exact current file tree before applying app changes. Audit the replacement for unrelated references and personal metadata. Update only `main` with a lease on the verified remote tip. Check whether GitHub still serves superseded commit objects by hash and report any remaining exposure. Any request to GitHub Support requires separate authorization.

## Test plan

- Exercise a second turn before the first deadline, a stale callback, a timeout, and a late native match. Cover a same-size 180° turn and backgrounding during a pending handoff.
- Run focused iPhone and iPad UI tests and check the drawable dimensions, rendered pose, scene lock, and touch mapping. Report UIKit’s duration separately from visible artifacts. Label any hardware frame or Home-gesture checks that remain unverified.
- Verify the replacement history has the same pre-change tree and earlier commits. Scan the reachable history and metadata, then confirm the remote tip and advertised refs after the push.

## Built

- Rotation Lab supersedes older handoffs on a pose change and ties callbacks and diagnostic events to their attempt. A new request waits for the latest rendered pose, the scene lock, and any in-flight UIKit transition.
- The Home-swipe hint now uses the **iOS** readout. UI tests compare exact rendered poses, sample again after six seconds, and cover a second turn both in the foreground and across backgrounding.
- All three focused handoff tests passed on both iPhone and iPad simulators. UIKit reported 0.000 seconds for the matched No animation handoffs. Deliberately delayed UIKit callbacks, per-frame artifacts, and the physical Home gesture remain unverified.
- The history rewrite preserved the current file tree and every unaffected earlier commit. The reachable-history audit passed, and GitHub advertises the rewritten branch.
