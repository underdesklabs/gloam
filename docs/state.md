# Gloam — state

Stage: live (v0.1.0 pre-release, 2026-11-29) · Updated: 2026-12-01
Focus: released as a free, open-source, direct-download pre-release (ad-hoc signed). Next real step is a notarized build; otherwise light maintenance only.

Cover page only; each kind of status has one home with one writer: `_org/PROCESS.md` "Docs map" and "Status docs format".
- Open work: `docs/work/<slug>.md` (one item per file; `python3 tools/work.py board`, `new <slug> --title ...`). The owning agent edits only its item and sets `status: done` when finished; the lander deletes done items.
- Decisions: `docs/decisions.md`, append-only, written by the coordinator only, quoting Quang. Studio-level reasons for Gloam: `_org/DECISIONS.md` "Gloam".
- Landings: `docs/log/YYYY-MM.md`, appended by the lander from the commit's `Log:` trailer; never edited by hand.
- Checks: `tools/land-checks.sh` (run by the lander) lints the status docs and the vendored `tools/work.py`.
