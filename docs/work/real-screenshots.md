---
title: Real screenshots for README and website
status: ready
kind: task
priority: p3
needs: quang
updated: 2026-12-14
---
# Real screenshots for README and website
## Decisions
none
## Done
- 2026-12-14: `tools/render-popover.sh` renders the real PopoverView with sample data at any scale; the website images are now 2x (1488 px) and sharp. README images (shown 260 px) kept.
- Popover images for README and website are rendered from the real SwiftUI views with fake data (inactive-window colors).
## Next
### Goal
Real screenshots when Quang wants them. Accessibility and Screen Recording are not granted to the agent terminal, so Quang grants them or captures by hand.
### Done when
README and site use real screenshots of the signed app.
## Open findings
- 2026-12-14, Quang: the website popover image looks blurry. Cause: the PNGs are 744 px wide and the page shows them 744 CSS px wide, so a Retina screen upscales them 2x. Fixed 2026-12-14 (re-render, deployed).
