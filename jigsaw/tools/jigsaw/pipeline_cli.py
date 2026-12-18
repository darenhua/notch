"""Pipeline subcommands of `spec`: pour, claims, intent, propose-tree, pr, repro."""

from __future__ import annotations

import json

from .store import Store, StoreError, find_store


def _s(args) -> Store:
    s = Store(args.store or find_store())
    if not s.exists():
        raise StoreError(f"no spec store at {s.path}; run `spec init` first")
    return s


def _print(args, obj, text):
    print(json.dumps(obj, indent=2, ensure_ascii=False) if getattr(args, "json", False) else text)


def cmd_pour(args):
    from . import pour

    cov = pour.pour(_s(args), args.sha)
    _print(args, cov, f"poured {cov['files']} files into {cov['chunks']} chunks covering {cov['lines']} lines; every line in exactly one chunk")


def cmd_claims(args):
    from . import pour

    s = _s(args)
    if args.action == "batches":
        paths = pour.claim_batches(s, args.size, only_missing=not args.all)
        _print(args, [str(p) for p in paths], f"{len(paths)} batch prompts written:\n" + "\n".join(str(p) for p in paths))
    elif args.action == "ingest":
        if not args.files:
            raise StoreError("give the answer files to ingest")
        r = pour.ingest_claims(s, args.files)
        _print(args, r, f"ingested {r['added']} claims ({r['rejected']} rejected); {r['total']} in total" + ("".join("\n  " + l for l in r["rejectedLines"])))
    else:
        r = pour.claim_status(s)
        _print(args, r, f"{r['claims']} claims over {r['chunksWithClaims']} of {r['chunks']} chunks; {r['chunksAnsweredEmpty']} chunks hold no claim; {r['chunksMissing']} chunks not yet read")


def cmd_intent(args):
    from . import pour

    s = _s(args)
    if args.action == "batches":
        paths = pour.intent_batches(s, args.docs or None)
        _print(args, [str(p) for p in paths], f"{len(paths)} intent prompts written:\n" + "\n".join(str(p) for p in paths))
    elif args.action == "ingest":
        r = pour.ingest_intent(s, args.files)
        _print(args, r, f"ingested {r['added']} wanted claims ({r['rejected']} rejected); {r['total']} in total" + ("".join("\n  " + l for l in r["rejectedLines"])))
    else:
        r = pour.match_intent(s)
        _print(
            args,
            r,
            f"{r['matched']} of {r['featureLike']} wanted claims matched to code; {r['unbuilt']} unbuilt (proposal pieces); "
            f"{r['unclaimed']} of {r['codeClaims']} code claims unclaimed",
        )


def cmd_propose_tree(args):
    from . import tree_proposal

    r = tree_proposal.propose(_s(args), args.step)
    _print(args, r, r.get("text", json.dumps(r)))


def cmd_pr(args):
    from . import amend

    r = amend.run(_s(args), pr=args.number, ref=args.ref, base=args.base, patch=args.patch, trace=args.trace, dry=args.dry_run)
    _print(args, r, r.get("text", json.dumps(r, indent=2)))


def cmd_repro(args):
    from . import repro

    r = repro.run(_s(args), args.action, args.id, args.file, args.capture, args.state_name)
    _print(args, r, r.get("text", json.dumps(r, indent=2)))


def cmd_export(args):
    from . import export

    r = export.run(_s(args), args.out)
    _print(args, r, r.get("text", json.dumps(r)))


def register(add):
    p = add("pour", cmd_pour, "chunk every Swift file at the pinned commit (spec 4.1)")
    p.add_argument("--sha")

    p = add("claims", cmd_claims, "claims per chunk: batches | ingest FILES | status")
    p.add_argument("action", choices=["batches", "ingest", "status"])
    p.add_argument("files", nargs="*")
    p.add_argument("--size", type=int, default=900, help="source lines per batch")
    p.add_argument("--all", action="store_true", help="batch every chunk, not only unread ones")

    p = add("intent", cmd_intent, "wanted claims from intent documents: batches | ingest FILES | match")
    p.add_argument("action", choices=["batches", "ingest", "match"])
    p.add_argument("files", nargs="*")
    p.add_argument("--docs", nargs="*")

    p = add("propose-tree", cmd_propose_tree, "propose the tree, one step at a time (plan section 5)")
    p.add_argument("step", choices=["charter", "trays", "navigation", "screens", "components", "flows", "logic", "services", "links", "next", "all"])

    p = add("pr", cmd_pr, "turn a pull request into amendment proposals (plan section 6)")
    p.add_argument("number", nargs="?", type=int)
    p.add_argument("--ref", help="a git ref holding the change, in place of a PR number")
    p.add_argument("--base", help="base ref (default: the store's pinned commit)")
    p.add_argument("--patch", help="a patch file holding the change")
    p.add_argument("--trace", help="a trace file (Whiteboard export or local session JSONL) with the prompts behind the change")
    p.add_argument("--dry-run", action="store_true")

    p = add("repro", cmd_repro, "reproductions as tests: stage ID FILE | propose ID | list")
    p.add_argument("action", choices=["stage", "propose", "list", "prompt"])
    p.add_argument("id", nargs="?")
    p.add_argument("file", nargs="?")
    p.add_argument("--capture", help="a reference capture of the real UI (PNG)")
    p.add_argument("--state-name", default="default")

    p = add("export", cmd_export, "write the whole spec as one markdown document")
    p.add_argument("--out")
