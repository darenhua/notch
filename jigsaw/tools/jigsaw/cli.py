"""Command line for the spec store. Every write to the store goes through here."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

from .store import STATES, Store, StoreError, find_store, slugify


def _store(args) -> Store:
    s = Store(args.store or find_store())
    if args.cmd not in ("init",) and not s.exists():
        raise StoreError(f"no spec store at {s.path}; run `spec init` first")
    return s


def _out(args, obj, text: str):
    if getattr(args, "json", False):
        print(json.dumps(obj, indent=2, ensure_ascii=False))
    else:
        print(text)


def _maybe_commit(s: Store, msg: str, args):
    meta = s.meta()
    if getattr(args, "commit", None) is True or (meta.get("autocommit") and getattr(args, "commit", None) is not False):
        s.commit(msg)


# --------------------------------------------------------------------------
# core commands
# --------------------------------------------------------------------------


def cmd_init(args):
    s = Store(args.store or find_store())
    repo = os.path.abspath(args.repo or os.path.dirname(s.path))
    sha = args.sha
    if not sha:
        try:
            sha = subprocess.run(["git", "rev-parse", "HEAD"], cwd=repo, capture_output=True, text=True, check=True).stdout.strip()
        except Exception:
            sha = "unknown"
    s.init(args.project or os.path.basename(repo), os.path.relpath(repo, s.path.parent) or ".", sha)
    meta = s.meta()
    meta["autocommit"] = bool(args.autocommit)
    (s.path / "store.json").write_text(json.dumps(meta, indent=2) + "\n")
    print(f"Spec store created at {s.path} (pinned {sha[:10]})")


def render_tree(tree: dict, depth: int | None = None, under: str = "root") -> str:
    nodes = tree["nodes"]
    mark = {"drafted": "○", "specified": "●", "verified": "✔"}
    lines = []

    def walk(nid, level):
        for c in nodes[nid]["children"]:
            n = nodes[c]
            flags = "".join(f" [{k}]" for k, v in (n.get("flags") or {}).items() if v)
            kind = "" if n["type"] == "tray" else f" ({n['kind']})"
            lines.append(f"{'  ' * level}{mark.get(n['state'], '?')} {n['number']} {n['name']}{kind} `{c}`{flags}")
            if depth is None or level + 1 < depth:
                walk(c, level + 1)

    head = nodes[under]
    lines.append(f"{head['name']}  —  " + ", ".join(f"{tree['counts'][s]} {s}" for s in STATES) + f", {len(tree['inbox'])} open")
    walk(under, 0)
    return "\n".join(lines)


def cmd_tree(args):
    s = _store(args)
    tree = s.materialize() if args.rebuild else s.tree()
    if args.json:
        print(json.dumps(tree, indent=1, ensure_ascii=False))
        return
    under = "root"
    if args.id:
        under = s.replay().resolve(args.id)
    print(render_tree(tree, args.depth, under))


def cmd_show(args):
    s = _store(args)
    m = s.replay()
    nid = m.resolve(args.id)
    n = m.get(nid)
    nums = m.numbering()
    rec = json.loads(((s.path / ("pieces" if n["type"] == "piece" else "trays")) / f"{nid}.json").read_text())
    if args.json:
        rec["sectionMarkdown"] = (s.path / "sections" / f"{nid}.md").read_text()
        rec["path"] = [{"id": p, "name": m.nodes[p]["name"], "number": nums.get(p, "")} for p in _path(m, nid)]
        print(json.dumps(rec, indent=2, ensure_ascii=False))
        return
    print((s.path / "sections" / f"{nid}.md").read_text())
    print(f"state: {n.get('state') if n['type'] == 'piece' else m.tray_state(nid)}   kind: {n.get('kind')}   weight: {m.weight(nid)}")
    if n["type"] == "tray":
        for c in n["children"]:
            cn = m.nodes[c]
            print(f"  - {nums[c]} {cn['name']} `{c}` ({cn.get('state', m.tray_state(c))})")
    else:
        for a in n.get("anchors", [])[:12]:
            print(f"  code: {a}")
        for i in n.get("intent", [])[:6]:
            print(f"  intent: {i}")
        if n.get("test"):
            print(f"  test: {json.dumps(n['test'])}")
    for l in rec["links"]["out"]:
        print(f"  → {l['kind']} {l['to']}")
    for l in rec["links"]["in"]:
        print(f"  ← {l['kind']} {l['from']}")


def _path(m, nid):
    out = []
    cur = m.nodes[nid].get("parentId")
    while cur and cur != "root":
        out.append(cur)
        cur = m.nodes[cur].get("parentId")
    return list(reversed(out))


def cmd_inbox(args):
    s = _store(args)
    props = s.proposals()
    tree = s.tree()
    order = {nid: i for i, nid in enumerate(tree["order"])}
    # rank: tree order of the section, then age (spec 9.3 reduced to tree order)
    props.sort(key=lambda p: (order.get(p.get("sectionId"), -1 if p.get("sectionId") in (None, "root") else 10**6), p.get("at", "")))
    if args.json:
        print(json.dumps(props, indent=2, ensure_ascii=False))
        return
    if not props:
        print("Inbox empty.")
        return
    for p in props:
        print(f"{p['id']}  [{p.get('kind')}] {p.get('sectionId') or '-'}: {p['prompt']}")
        for o in p["options"]:
            rec = " (recommended)" if o["key"] == p["recommended"] else ""
            print(f"    {o['key']}: {o.get('label', o['key'])}{rec}")


def cmd_next(args):
    """The next proposal, formatted as a question the agent can ask."""
    s = _store(args)
    props = s.proposals()
    if args.kind:
        props = [p for p in props if p.get("kind") == args.kind]
    tree = s.tree()
    order = {nid: i for i, nid in enumerate(tree["order"])}
    props.sort(key=lambda p: (order.get(p.get("sectionId"), -1 if p.get("sectionId") in (None, "root") else 10**6), p.get("at", "")))
    if not props:
        _out(args, None, "Inbox empty.")
        return
    p = props[0]
    if args.json:
        print(json.dumps(p, indent=2, ensure_ascii=False))
        return
    print(format_question(p))


def format_question(p: dict) -> str:
    lines = [f":::question {p['id']}", p["prompt"]]
    for o in p["options"]:
        lines.append(f"- {o['key']}: {o.get('label', o['key'])}" + (f" — {o['description']}" if o.get("description") else ""))
    lines.append(f"Recommended: {p['recommended']}")
    for k, lab in (("shows", "Shows"), ("why", "Why"), ("assumes", "Assumes"), ("stakes", "Stakes")):
        if p.get(k):
            lines.append(f"{lab}: {p[k]}")
    if p.get("sectionId"):
        lines.append(f"Spec: {p['sectionId']}")
    if p.get("evidence"):
        lines.append("Evidence: " + ", ".join(str(e) for e in p["evidence"][:8]))
    lines.append(":::")
    return "\n".join(lines)


def cmd_propose(args):
    s = _store(args)
    data = json.loads(Path(args.file).read_text() if args.file and args.file != "-" else sys.stdin.read())
    items = data if isinstance(data, list) else [data]
    out = []
    for item in items:
        p = s.propose(item)
        out.append(p["id"])
    s.materialize()
    _out(args, out, "\n".join(f"proposed {i}" for i in out))


def cmd_decide(args):
    s = _store(args)
    line = s.decide(args.id, args.choose, args.note, by=args.by)
    rec = line["record"]
    _maybe_commit(s, f"spec: {line['kind']} {rec.get('sectionId') or ''} → {rec['chosen']}\n\n{rec['prompt']}\n\nDecision: {line['id']}", args)
    _out(args, line, f"decided {line['id']} → {rec['chosen']} (seq {line['seq']}, {len(rec['ops'])} ops applied)")


def cmd_undo(args):
    s = _store(args)
    line = s.undo(args.note)
    _maybe_commit(s, f"spec: undo {line['record']['target']}", args)
    _out(args, line, f"undid {line['record']['target']}")


def cmd_mint(args):
    s = _store(args)
    m = s.replay()
    base = "sec-" + slugify(args.name)
    nid, i = base, 2
    while m.taken(nid):
        nid = f"{base}-{i}"
        i += 1
    print(nid)


def cmd_log(args):
    s = _store(args)
    recs = s.records()[-args.n :]
    if args.json:
        print(json.dumps(recs, indent=2, ensure_ascii=False))
        return
    for r in recs:
        rec = r["record"]
        print(f"{r['seq']:>4} {r['at']} {r['kind']:<12} {rec.get('sectionId') or '-':<28} {rec.get('chosen', '')}  {(rec.get('prompt') or rec.get('target') or '')[:70]}")


def cmd_check(args):
    """Traceability report (spec 3.4): sections without tests, tests naming nothing."""
    s = _store(args)
    tree = s.materialize()
    nodes = tree["nodes"]
    pieces = [n for n in nodes.values() if n["type"] == "piece"]
    no_test = [p["id"] for p in pieces if not p.get("test")]
    no_text = [p["id"] for p in pieces if not p["hasText"]]
    dangling = []
    tests_dir = s.path / "tests"
    if tests_dir.exists():
        for d in tests_dir.iterdir():
            if d.is_dir() and d.name not in nodes and d.name not in tree["aliases"]:
                dangling.append(d.name)
    report = {
        "pieces": len(pieces),
        "states": tree["counts"],
        "withoutText": no_text,
        "withoutTest": no_test,
        "testsNamingNothing": dangling,
        "openProposals": len(tree["inbox"]),
    }
    _out(
        args,
        report,
        f"{len(pieces)} pieces: "
        + ", ".join(f"{tree['counts'][k]} {k}" for k in STATES)
        + f"\n{len(no_text)} without section text, {len(no_test)} without a test, {len(dangling)} test folders naming nothing, {len(tree['inbox'])} open proposals",
    )


def cmd_reset(args):
    """Start the tree over: empty log, inbox and rejections; evidence is kept."""
    s = _store(args)
    if not args.yes:
        raise StoreError("reset drops every decision; pass --yes to confirm")
    s.log_path.write_text("")
    (s.path / "rejections.jsonl").write_text("")
    for p in s.inbox.glob("*.json"):
        p.unlink()
    for p in ("charter.md",):
        if (s.path / p).exists():
            (s.path / p).unlink()
    s.materialize()
    print("store reset: no decisions; evidence kept")


def cmd_checkpoint(args):
    s = _store(args)
    cp_root = s.path.parent / ".jigsaw" / "checkpoints"
    cp_root.mkdir(parents=True, exist_ok=True)
    if args.action == "list":
        for d in sorted(cp_root.iterdir()):
            meta = json.loads((d / "checkpoint.json").read_text())
            print(f"{d.name}  seq {meta['seq']}  {meta['at']}")
        return
    name = args.name or "default"
    dest = cp_root / name
    if args.action == "save":
        if dest.exists():
            shutil.rmtree(dest)
        shutil.copytree(s.path, dest / "spec")
        from .store import now

        (dest / "checkpoint.json").write_text(json.dumps({"seq": s.tree()["seq"], "at": now()}) + "\n")
        print(f"checkpoint {name} saved at seq {s.tree()['seq']}")
    elif args.action == "restore":
        if not dest.exists():
            raise StoreError(f"no checkpoint {name}")
        shutil.rmtree(s.path)
        shutil.copytree(dest / "spec", s.path)
        s.materialize()
        print(f"checkpoint {name} restored (seq {s.tree()['seq']})")


# --------------------------------------------------------------------------
# entry
# --------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="spec", description="Spec jigsaw store. The only writer of spec/.")
    ap.add_argument("--store", help="path to the spec store (default: spec/ at the git root)")
    sub = ap.add_subparsers(dest="cmd", required=True)

    def add(name, fn, help):
        p = sub.add_parser(name, help=help)
        p.set_defaults(fn=fn)
        p.add_argument("--json", action="store_true", help="machine-readable output")
        return p

    p = add("init", cmd_init, "create an empty spec store")
    p.add_argument("--project")
    p.add_argument("--repo", help="the code repository the spec describes (default: parent of the store)")
    p.add_argument("--sha", help="pinned commit (default: HEAD)")
    p.add_argument("--autocommit", action="store_true", help="commit the store after every decision")

    p = add("tree", cmd_tree, "print the containment tree")
    p.add_argument("id", nargs="?")
    p.add_argument("--depth", type=int)
    p.add_argument("--rebuild", action="store_true")

    p = add("show", cmd_show, "show one section")
    p.add_argument("id")

    add("inbox", cmd_inbox, "list open proposals")
    p = add("next", cmd_next, "the next proposal as a question")
    p.add_argument("--kind")

    p = add("propose", cmd_propose, "put a proposal (or a list) in the inbox")
    p.add_argument("file", nargs="?", default="-")

    p = add("decide", cmd_decide, "apply a ruling on a proposal")
    p.add_argument("id")
    p.add_argument("--choose", help="option key (default: the recommended one)")
    p.add_argument("--note")
    p.add_argument("--by", default="user")
    p.add_argument("--commit", action="store_true", default=None)
    p.add_argument("--no-commit", dest="commit", action="store_false")

    p = add("undo", cmd_undo, "append a record reversing the last decision")
    p.add_argument("--note")
    p.add_argument("--commit", action="store_true", default=None)
    p.add_argument("--no-commit", dest="commit", action="store_false")

    p = add("mint", cmd_mint, "mint a fresh section id for a name")
    p.add_argument("name")

    p = add("log", cmd_log, "show the decision log")
    p.add_argument("-n", type=int, default=30)

    add("check", cmd_check, "traceability report")

    p = add("reset", cmd_reset, "drop every decision and start the tree over (evidence is kept)")
    p.add_argument("--yes", action="store_true")

    p = add("checkpoint", cmd_checkpoint, "save, restore or list store checkpoints")
    p.add_argument("action", choices=["save", "restore", "list"])
    p.add_argument("name", nargs="?")

    # pipeline commands live in their own modules
    from . import pipeline_cli

    pipeline_cli.register(add)
    return ap


def main(argv=None) -> int:
    ap = build_parser()
    args = ap.parse_args(argv)
    try:
        args.fn(args)
    except StoreError as e:
        print(f"spec: {e}", file=sys.stderr)
        return 2
    return 0
