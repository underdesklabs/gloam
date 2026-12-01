#!/usr/bin/env python3
# VENDORED COPY: never edit here; fix the source, then run `bash tools/sync-vendored.sh`.
#   Source: template-godot-game tools/work.py (template commit 3bc3703).
# VENDORED-SHA256: 4dd205e7a7180d66bc1aa30a021c889abcb1d53aea40d03d4c4068e532c22429
"""Work items, digest, board and doc lint for a product repo (layout: _org/PROCESS.md "Docs map").

Usage (from the repo root, or pass --root DIR):
  python3 tools/work.py digest [--budget N]   cover page + generated work digest (SessionStart hook prints it)
  python3 tools/work.py board                 every open item by status
  python3 tools/work.py list [--status S] [--needs N] [--kind K]
  python3 tools/work.py new SLUG --title T [--kind K] [--needs N] [--priority P]
  python3 tools/work.py lint                  budgets, frontmatter, links, forbidden sections, decision ids
  python3 tools/work.py rotate                move the oldest decision lines to docs/decisions/YYYY-MM.md
                                              (W = warning, E = error; exit 1 on any error)

Homes (one writer each, so parallel agents do not edit the same file):
  docs/state.md          cover page: Stage/Updated/Focus + pointers. Coordinator or Quang only.
  docs/work/<slug>.md    one open item: YAML-like frontmatter (FIELDS below) + body. The owning agent edits it;
                         set `status: done` when finished: the lander deletes the file at landing and logs it.
                         Body headings, always these four in this order (an empty one says "none"):
                         `## Decisions`, `## Done`, `## Next`, `## Open findings`. A review item keeps its
                         "How to check" (and the captures command) under Next.
  docs/decisions.md      append-only decision log `- D-YYYYMMDD-N · date · who · text`. Coordinator only.
                         Holds the newest lines; `rotate` moves the oldest into docs/decisions/YYYY-MM.md (by
                         the decision's month) until the active lines fit half of DECISIONS_BUDGET. Archived lines stay
                         valid ids; the coordinator may still append ` · superseded by …` to them.
  docs/log/YYYY-MM.md    one line per landing, appended by the lander (studio-core land.sh) from the
                         `Log:` commit trailer (else the subject). Never edited by hand.
"""
import argparse, datetime, os, re, sys

# --- config: every budget and enum lives here ------------------------------------------------------
DIGEST_BUDGET = 6000          # chars printed by `digest` (SessionStart hook)
STATE_BUDGET = 2000           # docs/state.md cover page
FOCUS_BUDGET = 400            # the Focus line
ITEM_MAX_LINES = 40           # body lines per work item
OPEN_ITEMS_MAX = 80           # open items before the backlog needs pruning
DECISIONS_BUDGET = 12000      # chars of docs/decisions.md lines not wholly superseded; over it lint warns
                              # (never fails: agents' landings must not block on the coordinator's file) and
                              # `rotate` archives the oldest lines into docs/decisions/YYYY-MM.md
READY_TOP = 12                # ready items shown in the digest
DECISIONS_SHOWN = 5           # newest decision ids shown in the digest
STALE_QUANG_DAYS = 14         # needs-quang items older than this are listed by lint (W)
HARD_FACTOR = 2               # size budgets warn above the budget and fail above HARD_FACTOR x budget

SECTIONS = ["Decisions", "Done", "Next", "Open findings"]   # every item body: these `## ` headings, this order
STATUSES = ["doing", "blocked", "review", "ready", "done"]
KINDS = ["feature", "task", "bug", "question", "review"]
PRIORITIES = ["p1", "p2", "p3"]
NEEDS = ["agent", "quang"]
REQUIRED = ["title", "status", "kind", "priority", "needs", "updated"]
OPTIONAL = ["owner", "captures", "blocked_by", "feature"]   # `feature`: legacy, accepted and ignored
FORBIDDEN_STATE_SECTIONS = ["Features", "Next", "Open questions", "Decisions", "Done"]
SLUG_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
DECISION_RE = re.compile(r"^- (D-(\d{8}|YYYYMMDD)-(\d+)) · (\d{4}-\d{2}-\d{2}|YYYY-MM-DD) · ([^·]+?) · (.+)$")  # YYYY: template
ARCHIVE_RE = re.compile(r"\d{4}-\d{2}\.md")   # docs/decisions/YYYY-MM.md (ADRs there are NNNN-slug.md)
ARCHIVE_HEAD = ("# Decisions archive, {month}\n\nOlder lines of docs/decisions.md, moved by `tools/work.py rotate`. "
                "Same format and ids; the coordinator may append ` · superseded by …`; nothing else changes.\n\n")
SUPERSEDE_RE = re.compile(r"(partly )?superseded by ((?:D-\d{8}-\d+|ADR \d{4})(?:, (?:D-\d{8}-\d+|ADR \d{4}))*)")
LOG_LINE_RE = re.compile(r"^- \d{4}-\d{2}-\d{2} \S")
MD_LINK_RE = re.compile(r"\]\(([^)#\s]+)(?:#[^)]*)?\)")
PATH_RE = re.compile(r"`((?:docs|tools|game|tests)/[A-Za-z0-9_./-]+\.[a-z0-9]+)`")


# --- parsing ------------------------------------------------------------------------------------------
def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def parse_item(path):
    """-> (meta dict, body str, error str|None). Frontmatter: `key: value` lines between --- fences."""
    text = read(path)
    m = re.match(r"---\n(.*?)\n---\n?(.*)\Z", text, re.S)
    if not m:
        return {}, text, "no frontmatter (--- fenced `key: value` lines at the top)"
    meta = {}
    for line in m.group(1).splitlines():
        if not line.strip():
            continue
        k, sep, v = line.partition(":")
        if not sep:
            return meta, m.group(2), f"bad frontmatter line {line!r}"
        meta[k.strip()] = v.strip()
    return meta, m.group(2), None


class Repo:
    def __init__(self, root):
        self.root = os.path.abspath(root)
        self.docs = os.path.join(self.root, "docs")
        self.work = os.path.join(self.docs, "work")

    def p(self, *parts):
        return os.path.join(self.root, *parts)

    def items(self):
        out = []
        if not os.path.isdir(self.work):
            return out
        for f in sorted(os.listdir(self.work)):
            if f.endswith(".md"):
                meta, body, err = parse_item(os.path.join(self.work, f))
                out.append(dict(meta, slug=f[:-3], _body=body, _err=err, _path=os.path.join(self.work, f)))
        return out

    def open_items(self):
        return [i for i in self.items() if i.get("status") != "done"]

    def decisions(self):
        path = self.p("docs", "decisions.md")
        if not os.path.isfile(path):
            return []
        return [l for l in read(path).splitlines() if l.startswith("- D-")]

    def decision_archives(self):
        d = self.p("docs", "decisions")
        if not os.path.isdir(d):
            return []
        return [os.path.join(d, f) for f in sorted(os.listdir(d)) if ARCHIVE_RE.fullmatch(f)]

    def log_lines(self):
        d = self.p("docs", "log")
        out = []
        if os.path.isdir(d):
            for f in sorted(os.listdir(d)):
                if re.fullmatch(r"\d{4}-\d{2}\.md", f):
                    out += [l for l in read(os.path.join(d, f)).splitlines() if LOG_LINE_RE.match(l)]
        return out


def sort_key(i):
    pr = i.get("priority", "p9")
    upd = i.get("updated", "0000-00-00")
    return (pr, "".join(chr(255 - ord(c)) for c in upd), i["slug"])  # priority, then newest first


def line(i, extra=""):
    tags = [i.get("priority", "?")]
    if i.get("kind") not in (None, "task"):
        tags.append(i["kind"])
    if extra:
        tags.append(extra)
    return f"- {i['slug']} [{', '.join(tags)}]: {i.get('title', '?')}"


# --- views --------------------------------------------------------------------------------------------
def cover(repo):
    sp = repo.p("docs", "state.md")
    if not os.path.isfile(sp):
        return ""
    lines = read(sp).rstrip().splitlines()
    return "\n".join(l for l in lines if not l.startswith("# ")).strip()


def digest(repo, budget=DIGEST_BUDGET):
    items = repo.open_items()
    by = lambda pred: sorted([i for i in items if pred(i)], key=sort_key)
    doing = by(lambda i: i.get("status") == "doing")
    blocked = by(lambda i: i.get("status") == "blocked")
    questions = by(lambda i: i.get("kind") == "question" and i.get("status") not in ("doing", "blocked"))
    quang = by(lambda i: i.get("needs") == "quang" and i.get("status") not in ("doing", "blocked")
               and i.get("kind") != "question")
    ready = by(lambda i: i.get("needs") != "quang" and i.get("status") in ("ready", "review")
               and i.get("kind") != "question")
    counts = {s: sum(1 for i in items if i.get("status") == s) for s in STATUSES[:-1]}
    nq = sum(1 for i in items if i.get("needs") == "quang")
    name = os.path.basename(repo.root.rstrip("/"))
    head = [f"[studio-core] {name}: cover page (docs/state.md) + work digest generated from docs/work/ "
            f"(tools/work.py). Trust files over memory. Read docs/work/<slug>.md before touching an item; edit "
            f"only your own item; commit with a `Log: <one line>` trailer.", cover(repo), "",
            f"## Work: {len(items)} open" + (f" ({', '.join(f'{v} {k}' for k, v in counts.items() if v)})" if items else "") + "; "
            f"{nq} need Quang"]
    sections = [  # (title, entries, more-hint); trimmed from the end of the last trimmable list first
        ("### Doing", [line(i, i.get("owner", "")) for i in doing], "tools/work.py list --status doing"),
        ("### Blocked", [line(i) + (f" (by {i['blocked_by']})" if i.get("blocked_by") else "") for i in blocked],
         "tools/work.py list --status blocked"),
        ("### Needs Quang (play, judge or decide)", [line(i) for i in quang], "tools/work.py list --needs quang"),
        ("### Open questions for Quang", [line(i) for i in questions], "tools/work.py list --kind question"),
        (f"### Ready for agents (top {READY_TOP})", [line(i) for i in ready[:READY_TOP]],
         "tools/work.py list --needs agent"),
    ]
    extra_ready = max(0, len(ready) - READY_TOP)
    decs = repo.decisions()[-DECISIONS_SHOWN:]
    dec_lines = []
    for d in decs:
        m = DECISION_RE.match(d)
        text = m.group(6) if m else d
        dec_lines.append(f"- {m.group(1) if m else '?'}: {text[:110]}{'…' if len(text) > 110 else ''}")
    tail = ["", "Board: `python3 tools/work.py board`. Decisions: docs/decisions.md "
            "(coordinator only). Landings: docs/log/."]

    def render(secs, dl):
        out = list(head)
        for title, entries, hint, more in secs:
            if entries or more:
                out.append(title)
                out += entries
                if more:
                    out.append(f"- … +{more} more: `python3 {hint}`")
        if dl:
            out.append(f"### Newest decisions (docs/decisions.md)")
            out += dl
        return "\n".join(out + tail)

    secs = [[t, list(e), h, extra_ready if t.startswith("### Ready") else 0] for t, e, h in sections]
    text = render(secs, dec_lines)
    # Over budget: trim the longest list (keeping at least 5 lines each), then decisions; never silently.
    while len(text) > budget:
        s = max(secs, key=lambda s: len(s[1]))
        if len(s[1]) > 5:
            s[1].pop(); s[3] += 1
        elif dec_lines:
            dec_lines.pop(0)
        elif s[1]:
            s[1].pop(); s[3] += 1
        else:
            text = text[: budget - 60] + "\n… digest cut at the budget: run `python3 tools/work.py board`"
            break
        text = render(secs, dec_lines)
    return text


def board(repo):
    items = repo.open_items()
    out = [f"# Board: {os.path.basename(repo.root)} ({len(items)} open items, generated from docs/work/)"]
    for s in STATUSES[:-1]:
        group = sorted([i for i in items if i.get("status") == s], key=sort_key)
        if group:
            out.append(f"\n## {s} ({len(group)})")
            out += [line(i, "needs quang" if i.get("needs") == "quang" else "") for i in group]
    return "\n".join(out)


# --- lint ---------------------------------------------------------------------------------------------
def size_check(msgs, where, n, budget, what="chars"):
    if n > budget * HARD_FACTOR:
        msgs.append(("E", where, f"{n} {what} > {HARD_FACTOR}x budget {budget}"))
    elif n > budget:
        msgs.append(("W", where, f"{n} {what} > budget {budget}"))


def link_checks(msgs, repo, path, text):
    base = os.path.dirname(path)
    for target in MD_LINK_RE.findall(text):
        if re.match(r"^[a-z]+:", target):
            continue
        if not os.path.exists(os.path.normpath(os.path.join(base, target))):
            msgs.append(("E", path, f"broken link ({target})"))
    for target in PATH_RE.findall(text):
        if "YYYY" in target or "<" in target:
            continue
        if not any(os.path.exists(repo.p(pre + target)) for pre in ("", "game/")):
            msgs.append(("W", path, f"`{target}` does not exist"))


def lint(repo):
    msgs = []
    sp = repo.p("docs", "state.md")
    if not os.path.isfile(sp):
        msgs.append(("E", sp, "missing cover page"))
    else:
        text = read(sp)
        size_check(msgs, sp, len(text), STATE_BUDGET)
        if not re.search(r"^Stage:\s*[a-z]+[^\n]*·\s*Updated:\s*(\d{4}-\d{2}-\d{2}|YYYY-MM-DD)", text, re.M):
            msgs.append(("E", sp, "missing `Stage: <stage> (since …) · Updated: <date>` line"))
        fm = re.search(r"^Focus:\s*(\S.*)$", text, re.M)
        if not fm:
            msgs.append(("E", sp, "missing `Focus:` line"))
        else:
            size_check(msgs, sp + " Focus", len(fm.group(1)), FOCUS_BUDGET)
        for s in FORBIDDEN_STATE_SECTIONS:
            if re.search(rf"^##\s+{re.escape(s)}\s*$", text, re.M):
                msgs.append(("E", sp, f"section `## {s}` is not allowed: open items live in docs/work/, decisions "
                                      f"in docs/decisions.md, landings in docs/log/"))
        link_checks(msgs, repo, sp, text)
    items = repo.items()
    today = datetime.date.today()
    for i in items:
        p = i["_path"]
        if i["_err"]:
            msgs.append(("E", p, i["_err"]))
            continue
        if not SLUG_RE.match(i["slug"]):
            msgs.append(("E", p, "file name must be a kebab-case slug"))
        for k in REQUIRED:
            if not i.get(k):
                msgs.append(("E", p, f"frontmatter `{k}:` missing"))
        for k in i:
            if not k.startswith("_") and k != "slug" and k not in REQUIRED + OPTIONAL:
                msgs.append(("W", p, f"unknown frontmatter key `{k}` (known: {', '.join(REQUIRED + OPTIONAL)})"))
        for k, allowed in (("status", STATUSES), ("kind", KINDS), ("priority", PRIORITIES), ("needs", NEEDS)):
            if i.get(k) and i[k] not in allowed:
                msgs.append(("E", p, f"{k} `{i[k]}` not one of {allowed}"))
        if i.get("updated") and not DATE_RE.match(i["updated"]):
            msgs.append(("E", p, "updated must be YYYY-MM-DD"))
        if i.get("kind") == "review" and not i.get("captures"):
            msgs.append(("E", p, "a review item needs `captures:` (the command that regenerates its captures, "
                                 "or `none`); images never go into git"))
        if i.get("status") == "blocked" and not i.get("blocked_by"):
            msgs.append(("W", p, "blocked without `blocked_by:`"))
        size_check(msgs, p, len(i["_body"].strip().splitlines()), ITEM_MAX_LINES, "body lines")
        if i.get("needs") == "quang" and DATE_RE.match(i.get("updated", "")):
            age = (today - datetime.date.fromisoformat(i["updated"])).days
            if age > STALE_QUANG_DAYS:
                msgs.append(("W", p, f"needs Quang for {age} days: ask, re-scope or close"))
        heads = re.findall(r"^## (.+?)\s*$", i["_body"], re.M)
        found = [h for h in heads if h in SECTIONS]
        for sec in SECTIONS:
            if sec not in heads:
                msgs.append(("W", p, f"missing section `## {sec}` (every item has: {', '.join(SECTIONS)})"))
        if all(sec in heads for sec in SECTIONS) and found != SECTIONS:
            msgs.append(("W", p, f"sections out of order: want {', '.join(SECTIONS)}"))
        link_checks(msgs, repo, p, i["_body"])
    n_open = sum(1 for i in items if i.get("status") != "done")
    size_check(msgs, repo.work, n_open, OPEN_ITEMS_MAX, "open items")
    dp = repo.p("docs", "decisions.md")
    if os.path.isfile(dp):
        ids = set()
        files = repo.decision_archives() + [dp]
        texts = {f: read(f) for f in files}
        active = 0
        for f in files:
            for n, l in enumerate(texts[f].splitlines(), 1):
                if not l.startswith("- "):
                    continue
                m = DECISION_RE.match(l)
                if not m:
                    msgs.append(("E", f"{f}:{n}", "decision line must be `- D-YYYYMMDD-N · YYYY-MM-DD · who · text`"))
                    continue
                did, ddate = m.group(1), m.group(4)
                if did in ids:
                    msgs.append(("E", f"{f}:{n}", f"duplicate id {did}"))
                ids.add(did)
                if m.group(2) != ddate.replace("-", "") and "YYYY" not in did:
                    msgs.append(("E", f"{f}:{n}", f"id {did} does not match date {ddate}"))
                if f != dp and not os.path.basename(f).startswith(ddate[:7]):
                    msgs.append(("E", f"{f}:{n}", f"{did} belongs in {ddate[:7]}.md"))
                sm = SUPERSEDE_RE.search(l)
                if f == dp and (not sm or sm.group(1)):
                    active += len(l)
        for f in files:
            for n, l in enumerate(texts[f].splitlines(), 1):
                for ref in re.findall(r"superseded by ([^()]*)", l):
                    for rid in re.findall(r"D-\d{8}-\d+", ref):
                        if rid not in ids:
                            msgs.append(("E", f"{f}:{n}", f"superseded by unknown id {rid}"))
            link_checks(msgs, repo, f, texts[f])
        if active > DECISIONS_BUDGET:
            msgs.append(("W", dp + " (active lines)", f"{active} chars > budget {DECISIONS_BUDGET}: coordinator runs "
                                                      f"`python3 tools/work.py rotate`"))
    ld = repo.p("docs", "log")
    if os.path.isdir(ld):
        for f in sorted(os.listdir(ld)):
            if f.startswith("."):
                continue
            if not re.fullmatch(r"\d{4}-\d{2}\.md", f):
                msgs.append(("E", os.path.join(ld, f), "log files are named YYYY-MM.md"))
                continue
            for n, l in enumerate(read(os.path.join(ld, f)).splitlines(), 1):
                if l.startswith("- ") and not LOG_LINE_RE.match(l):
                    msgs.append(("W", f"{ld}/{f}:{n}", "log line must start `- YYYY-MM-DD `"))
    if os.path.isfile(sp):
        full = len(digest(repo, budget=10 ** 9))
        if full > DIGEST_BUDGET:
            msgs.append(("W", "digest", f"{full} chars before trimming > budget {DIGEST_BUDGET}: the hook shows "
                                        f"'+N more' lines; close or merge items"))
    return msgs


# --- commands -----------------------------------------------------------------------------------------
def active_len(line_):
    sm = SUPERSEDE_RE.search(line_)
    return len(line_) if not sm or sm.group(1) else 0


def cmd_rotate(repo):
    """Move the oldest decision lines (with any wrapped text under them) into docs/decisions/YYYY-MM.md until the
    active lines of docs/decisions.md fit half of DECISIONS_BUDGET (room for the next days). Links are rewritten for the deeper folder."""
    dp = repo.p("docs", "decisions.md")
    lines = read(dp).splitlines()
    first = next((k for k, l in enumerate(lines) if l.startswith("- D-")), None)
    if first is None:
        print("work.py rotate: no decision lines"); return
    head, body = lines[:first], lines[first:]
    entries = []                              # [decision line, continuation lines...]
    for l in body:
        if l.startswith("- D-") or not entries:
            entries.append([l])
        else:
            entries[-1].append(l)
    active = sum(active_len(e[0]) for e in entries)
    moved = {}
    while entries and active > DECISIONS_BUDGET // 2:
        e = entries.pop(0)
        m = DECISION_RE.match(e[0])
        if not m or "YYYY" in m.group(1):
            entries.insert(0, e); break
        active -= active_len(e[0])
        moved.setdefault(m.group(4)[:7], []).extend(e)
    if not moved:
        print(f"work.py rotate: {active} active chars, within half the budget {DECISIONS_BUDGET}; nothing moved"); return
    os.makedirs(repo.p("docs", "decisions"), exist_ok=True)
    fix = lambda t: re.sub(r"\]\((?![a-z]+:|/|#)(?:decisions/)?", lambda mm: "](" if mm.group(0).endswith("decisions/")
                           else "](../", t)
    for month, ls in sorted(moved.items()):
        ap = repo.p("docs", "decisions", month + ".md")
        old = read(ap).rstrip("\n") + "\n" if os.path.isfile(ap) else ARCHIVE_HEAD.format(month=month)
        with open(ap, "w", encoding="utf-8") as f:
            f.write(old + "\n".join(fix(l) for l in ls) + "\n")
    with open(dp, "w", encoding="utf-8") as f:
        f.write("\n".join(head + [l for e in entries for l in e]) + "\n")
    print(f"work.py rotate: moved {sum(len(v) for v in moved.values())} line(s) to "
          f"{', '.join('docs/decisions/' + k + '.md' for k in sorted(moved))}; {active} active chars left")


def cmd_new(repo, a):
    if not SLUG_RE.match(a.slug):
        sys.exit(f"work.py: slug must be kebab-case: {a.slug}")
    path = os.path.join(repo.work, a.slug + ".md")
    if os.path.exists(path):
        sys.exit(f"work.py: {path} exists")
    os.makedirs(repo.work, exist_ok=True)
    meta = [("title", a.title), ("status", "ready"), ("kind", a.kind), ("priority", a.priority),
            ("needs", a.needs), ("updated", datetime.date.today().isoformat())]
    if a.kind == "review":
        meta.append(("captures", "<command that regenerates the captures, or none>"))
    nxt = {"review": "### How to check\n- \n", "question": "### Question\n\n### Options\n- \n"}.get(
        a.kind, "### Goal\n\n### Done when\n- \n")
    body = "\n".join(f"## {sec}\n" + (nxt if sec == "Next" else "none\n") for sec in SECTIONS)
    with open(path, "w", encoding="utf-8") as f:
        f.write("---\n" + "".join(f"{k}: {v}\n" for k, v in meta if v) + f"---\n# {a.title}\n\n{body}")
    print(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=".")
    sub = ap.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("digest"); d.add_argument("--budget", type=int, default=DIGEST_BUDGET)
    sub.add_parser("board"); sub.add_parser("lint"); sub.add_parser("rotate")
    ls = sub.add_parser("list")
    for k in ("status", "needs", "kind"):
        ls.add_argument("--" + k)
    n = sub.add_parser("new"); n.add_argument("slug"); n.add_argument("--title", required=True)
    n.add_argument("--kind", default="task", choices=KINDS); n.add_argument("--needs", default="agent", choices=NEEDS)
    n.add_argument("--priority", default="p2", choices=PRIORITIES)
    a = ap.parse_args()
    repo = Repo(a.root)
    if a.cmd == "digest":
        print(digest(repo, a.budget))
    elif a.cmd == "board":
        print(board(repo))
    elif a.cmd == "list":
        for i in sorted(repo.open_items(), key=sort_key):
            if all(getattr(a, k) in (None, i.get(k)) for k in ("status", "needs", "kind")):
                print(line(i, i.get("status", "?")))
    elif a.cmd == "new":
        cmd_new(repo, a)
    elif a.cmd == "rotate":
        cmd_rotate(repo)
    elif a.cmd == "lint":
        msgs = lint(repo)
        for level, where, msg in msgs:
            print(f"{level} {os.path.relpath(where, repo.root) if where.startswith('/') else where}: {msg}")
        errors = sum(1 for m in msgs if m[0] == "E")
        print(f"work.py lint: {errors} error(s), {len(msgs) - errors} warning(s)")
        sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
