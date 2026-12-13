# Gloam — state

Stage: live (v0.1.1 pre-release, notarized, 2026-12-13) · Updated: 2026-12-13
Focus: v0.1.1 released 2026-12-13 as a Developer ID signed, notarized pre-release (GitHub Releases); light maintenance only.

Cover page only; each kind of status has one home with one writer: `_org/PROCESS.md` "Docs map" and "Status docs format".
- Open work: `docs/work/<slug>.md` (one item per file; `python3 "${STUDIO_CORE:-/Volumes/DATA/underdesklabs/studio-plugins/plugins/studio-core}/scripts/work.py" --root . board`, `new <slug> --title ...`). The owning agent edits only its item and sets `status: done` when finished; the lander deletes done items.
- Decisions: `docs/decisions.md`, append-only, written by the coordinator only, quoting Quang. Studio-level reasons for Gloam: `_org/DECISIONS.md` "Gloam".
- Landings: `git log --grep '^Log:'` (the commit's `Log:` trailer; no log files).
- Checks: `tools/land-checks.sh` (run by the lander) lints the status docs with the studio-core `work.py`.
