---
title: Does the auto-off notification appear in an ad-hoc signed bundle?
status: ready
kind: question
priority: p3
needs: quang
updated: 2026-12-01
---
# Does the auto-off notification appear in an ad-hoc signed bundle?
## Decisions
none
## Done
- `SystemNotifier` posts a notification when the app restores sleep by itself (implemented; not yet checked by hand on the signed app).
## Next
### Question
Does the notification on auto-off appear in an ad-hoc signed bundle? Not checked on a real run: the Mac stayed on AC power, so no battery stop was triggered.
### Options
Check on battery power with a real battery-floor stop (Quang; touches real sleep behavior, see CLAUDE.md safety rules), or check again after the Developer ID build.
## Open findings
none
