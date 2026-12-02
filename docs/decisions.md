# Gloam — decisions

Append-only log of small product decisions, oldest first. Written by the coordinator (the main session) only, quoting Quang; agents propose decisions in their report. Format: `- D-YYYYMMDD-N · date · who · decision (reason)`; a replaced entry gets ` · superseded by D-…` (or `partly superseded by`), never deleted. Costly-to-reverse decisions are ADRs in `decisions/`. Older lines are moved by hand to `decisions-archive.md` (newest last) when lint warns. Lint: `work.py lint` (studio-core). Migrated from the old single-file `state.md` on 2026-12-01 (who = "not recorded" where the old text did not say Quang decided).

- D-20261129-1 · 2026-11-29 · not recorded · Free, MIT, open source, direct download; purpose is experience and a portfolio repo. No stop criterion: publish and leave it. Reasons: `_org/DECISIONS.md` "Gloam".
- D-20261129-2 · 2026-11-29 · not recorded · Renamed LidAwake to Gloam (10+ same-name repos in the niche). Bundle `com.underdesklabs.gloam`, sudoers file `/etc/sudoers.d/gloam`.
- D-20261129-3 · 2026-11-29 · not recorded · Keep the sudoers mechanism for now; a privileged helper is the later fix for the "killed app leaves the flag on" gap.
- D-20261129-4 · 2026-11-29 · not recorded · Copyright line "Underdesk Labs" (default; Quang can change it).
