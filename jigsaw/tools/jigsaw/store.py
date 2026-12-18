"""Spec store: the only source of truth (spec clause 1.5).

The decision log (`decisions.jsonl`) is append-only. Every other file in the
store is materialized by replaying the log onto an empty store, so the files
and the log can never disagree. Evidence files (chunks, claims, intent) are
written by the pipeline and are not replayed.
"""

from __future__ import annotations

import datetime as _dt
import hashlib
import json
import os
import re
import shutil
import subprocess
import time
from pathlib import Path

STATES = ("drafted", "specified", "verified")
KINDS = (
    "navigation",
    "flow",
    "screen",
    "component",
    "logic",
    "service",
    "charter",
    "proposal",
)
LINK_KINDS = ("contains", "calls", "uses-type", "constrains", "passes-through", "navigates-to")

_ULID_ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"


def ulid() -> str:
    """A sortable unique id (time + randomness), Crockford base32."""
    t = int(time.time() * 1000)
    r = int.from_bytes(os.urandom(10), "big")
    n = (t << 80) | r
    out = []
    for _ in range(26):
        out.append(_ULID_ALPHABET[n & 31])
        n >>= 5
    return "".join(reversed(out))


def now() -> str:
    return _dt.datetime.now(_dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def slugify(name: str) -> str:
    s = re.sub(r"([a-z0-9])([A-Z])", r"\1-\2", name)
    s = re.sub(r"[^A-Za-z0-9]+", "-", s).strip("-").lower()
    return s or "x"


class StoreError(Exception):
    pass


def find_store(start: str | None = None) -> Path:
    env = os.environ.get("SPEC_STORE")
    if env:
        return Path(env).resolve()
    p = Path(start or os.getcwd()).resolve()
    for d in [p, *p.parents]:
        if (d / "spec" / "store.json").exists():
            return d / "spec"
    # default: spec/ at the git root, or cwd
    try:
        root = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"], cwd=p, capture_output=True, text=True, check=True
        ).stdout.strip()
        return Path(root) / "spec"
    except Exception:
        return p / "spec"


# --------------------------------------------------------------------------
# In-memory model built by replay
# --------------------------------------------------------------------------


class Model:
    def __init__(self, meta: dict):
        self.meta = meta
        self.nodes: dict[str, dict] = {}
        self.aliases: dict[str, str] = {}
        self.links: list[dict] = []
        self.charter: str = ""
        self.retired: dict[str, dict] = {}
        self.root = "root"
        self.nodes["root"] = {
            "id": "root",
            "type": "tray",
            "name": meta.get("project", "Spec"),
            "parentId": None,
            "children": [],
            "kind": "root",
        }

    # -- lookup -------------------------------------------------------------
    def resolve(self, ident: str) -> str:
        seen = set()
        while ident in self.aliases and ident not in seen:
            seen.add(ident)
            ident = self.aliases[ident]
        return ident

    def get(self, ident: str) -> dict:
        rid = self.resolve(ident)
        if rid not in self.nodes:
            raise StoreError(f"unknown section id: {ident}")
        return self.nodes[rid]

    def exists(self, ident: str) -> bool:
        return self.resolve(ident) in self.nodes

    def taken(self, ident: str) -> bool:
        return ident in self.nodes or ident in self.aliases or ident in self.retired

    # -- ops ----------------------------------------------------------------
    def _attach(self, nid: str, parent: str, position: int | None):
        par = self.get(parent)
        if par["type"] != "tray":
            raise StoreError(f"{parent} is a piece; only trays hold children")
        kids = par["children"]
        if nid in kids:
            kids.remove(nid)
        if position is None or position >= len(kids):
            kids.append(nid)
        else:
            kids.insert(max(0, position), nid)
        self.nodes[nid]["parentId"] = par["id"]

    def _detach(self, nid: str):
        pid = self.nodes[nid].get("parentId")
        if pid and pid in self.nodes:
            kids = self.nodes[pid]["children"]
            if nid in kids:
                kids.remove(nid)

    def apply(self, op: dict, ctx: dict):
        t = op.get("op")
        fn = getattr(self, "op_" + t.replace(".", "_").replace("-", "_"), None) if t else None
        if not fn:
            raise StoreError(f"unknown op: {t}")
        fn(op, ctx)

    def op_tray_add(self, op, ctx):
        nid = op["id"]
        if self.taken(nid):
            raise StoreError(f"id already used: {nid}")
        self.nodes[nid] = {
            "id": nid,
            "type": "tray",
            "name": op["name"],
            "kind": op.get("kind", "tray"),
            "summary": op.get("summary", ""),
            "children": [],
            "parentId": None,
            "state": "drafted",
            "oldids": [],
            "flags": {},
            "createdBy": ctx.get("decision"),
        }
        self._attach(nid, op.get("parentId", "root"), op.get("position"))

    def op_piece_add(self, op, ctx):
        nid = op["id"]
        if self.taken(nid):
            raise StoreError(f"id already used: {nid}")
        kind = op.get("kind", "logic")
        if kind not in KINDS:
            raise StoreError(f"unknown piece kind: {kind}")
        self.nodes[nid] = {
            "id": nid,
            "type": "piece",
            "name": op["name"],
            "kind": kind,
            "summary": op.get("summary", ""),
            "claims": list(op.get("claims", [])),
            "anchors": list(op.get("anchors", [])),
            "intent": list(op.get("intent", [])),
            "weight": op.get("weight", max(1, len(op.get("claims", [])))),
            "status": op.get("status", "clear"),
            "state": "drafted",
            "parentId": None,
            "oldids": [],
            "flags": dict(op.get("flags", {})),
            "test": None,
            "createdBy": ctx.get("decision"),
        }
        self._attach(nid, op["trayId"], op.get("position"))

    def op_node_update(self, op, ctx):
        n = self.get(op["id"])
        for k in ("name", "summary", "claims", "anchors", "intent", "weight", "status", "kind"):
            if k in op:
                n[k] = op[k]

    def op_node_move(self, op, ctx):
        n = self.get(op["id"])
        self._detach(n["id"])
        self._attach(n["id"], op["parentId"], op.get("position"))

    def op_node_rename(self, op, ctx):
        """Give a section a new permanent id; the old id stays as an alias."""
        n = self.get(op["id"])
        new = op["newId"]
        if self.taken(new):
            raise StoreError(f"id already used: {new}")
        old = n["id"]
        n["id"] = new
        n.setdefault("oldids", []).append(old)
        self.nodes[new] = self.nodes.pop(old)
        self.aliases[old] = new
        if n.get("parentId"):
            kids = self.nodes[n["parentId"]]["children"]
            kids[kids.index(old)] = new
        for c in n.get("children", []):
            self.nodes[c]["parentId"] = new
        for l in self.links:
            if l["from"] == old:
                l["from"] = new
            if l["to"] == old:
                l["to"] = new
        if "name" in op:
            n["name"] = op["name"]

    def op_node_retire(self, op, ctx):
        n = self.get(op["id"])
        if n["type"] == "tray" and n["children"]:
            raise StoreError(f"tray {n['id']} still has children")
        self._detach(n["id"])
        n["retiredBy"] = ctx.get("decision")
        self.retired[n["id"]] = self.nodes.pop(n["id"])
        self.links = [l for l in self.links if l["from"] != n["id"] and l["to"] != n["id"]]

    def op_text_set(self, op, ctx):
        n = self.get(op["id"])
        prev = n.get("text")
        if prev is not None and prev != op["text"]:
            n["previousText"] = prev
        n["text"] = op["text"]

    def op_state_set(self, op, ctx):
        st = op["state"]
        if st not in STATES:
            raise StoreError(f"unknown state: {st}")
        n = self.get(op["id"])
        if st in ("specified", "verified") and not n.get("text") and n["type"] == "piece":
            raise StoreError(f"{n['id']} has no section text; it cannot be {st}")
        if st == "verified" and n["type"] == "piece" and not (n.get("test") or {}).get("status") == "confirmed":
            raise StoreError(f"{n['id']} has no confirmed test; it cannot be verified")
        n["state"] = st

    def op_flag_set(self, op, ctx):
        n = self.get(op["id"])
        if op.get("value") in (None, False):
            n.setdefault("flags", {}).pop(op["flag"], None)
        else:
            n.setdefault("flags", {})[op["flag"]] = op.get("value", True)

    def op_link_add(self, op, ctx):
        f, t = self.resolve(op["from"]), self.resolve(op["to"])
        if f not in self.nodes or t not in self.nodes:
            raise StoreError(f"link end missing: {op['from']} -> {op['to']}")
        kind = op.get("kind", "calls")
        if kind not in LINK_KINDS:
            raise StoreError(f"unknown link kind: {kind}")
        if not any(l["from"] == f and l["to"] == t and l["kind"] == kind for l in self.links):
            self.links.append({"from": f, "to": t, "kind": kind})

    def op_link_remove(self, op, ctx):
        f, t = self.resolve(op["from"]), self.resolve(op["to"])
        self.links = [
            l for l in self.links if not (l["from"] == f and l["to"] == t and l["kind"] == op.get("kind", l["kind"]))
        ]

    def op_test_set(self, op, ctx):
        n = self.get(op["id"])
        test = dict(n.get("test") or {})
        for k in ("kind", "files", "capture", "status", "note"):
            if k in op:
                test[k] = op[k]
        if test.get("status") not in ("tentative", "confirmed", "dropped", "stale"):
            raise StoreError(f"bad test status: {test.get('status')}")
        n["test"] = test
        if test["status"] != "confirmed" and n.get("state") == "verified":
            n["state"] = "specified" if n.get("text") else "drafted"

    def op_charter_set(self, op, ctx):
        self.charter = op["text"]

    def op_meta_set(self, op, ctx):
        for k, v in op.items():
            if k != "op":
                self.meta[k] = v

    # -- derived ------------------------------------------------------------
    def numbering(self) -> dict[str, str]:
        nums: dict[str, str] = {}

        def walk(nid, prefix):
            for i, c in enumerate(self.nodes[nid].get("children", []), 1):
                num = f"{prefix}.{i}" if prefix else str(i)
                nums[c] = num
                walk(c, num)

        walk("root", "")
        return nums

    def order(self) -> list[str]:
        out = []

        def walk(nid):
            for c in self.nodes[nid].get("children", []):
                out.append(c)
                walk(c)

        walk("root")
        return out

    def weight(self, nid: str) -> int:
        n = self.nodes[nid]
        if n["type"] == "piece":
            return max(1, int(n.get("weight") or 1))
        return max(1, sum(self.weight(c) for c in n.get("children", [])))

    def tray_state(self, nid: str) -> str:
        """A tray is as far along as its least-advanced piece."""
        n = self.nodes[nid]
        if n["type"] == "piece":
            return n["state"]
        kids = n.get("children", [])
        if not kids:
            return "drafted"
        rank = min(STATES.index(self.tray_state(c)) for c in kids)
        # a tray with its own text counts as specified only once that text exists
        if rank >= 1 and not n.get("text"):
            rank = 0
        return STATES[rank]


# --------------------------------------------------------------------------
# Store on disk
# --------------------------------------------------------------------------


class Store:
    def __init__(self, path: Path | str):
        self.path = Path(path)

    # files
    @property
    def log_path(self):
        return self.path / "decisions.jsonl"

    @property
    def inbox(self):
        return self.path / "inbox"

    def exists(self):
        return (self.path / "store.json").exists()

    def meta(self) -> dict:
        return json.loads((self.path / "store.json").read_text())

    def init(self, project: str, repo: str, sha: str):
        if self.exists():
            raise StoreError(f"store already exists at {self.path}")
        for d in ("inbox", "sections", "pieces", "trays", "tests", "evidence", "captures"):
            (self.path / d).mkdir(parents=True, exist_ok=True)
        meta = {"v": 1, "project": project, "repo": repo, "sha": sha, "created": now()}
        (self.path / "store.json").write_text(json.dumps(meta, indent=2) + "\n")
        self.log_path.write_text("")
        (self.path / "rejections.jsonl").write_text("")
        (self.path / "README.md").write_text(
            "# Spec store\n\n"
            "Generated by Spec jigsaw. Do not edit by hand: every change goes through "
            "`spec decide`, which appends to `decisions.jsonl` and rebuilds the rest.\n\n"
            "- `decisions.jsonl`: the decision log, the source of truth\n"
            "- `tree.json`: the tree the pane draws (derived)\n"
            "- `sections/`: section text per id (derived)\n"
            "- `pieces/`, `trays/`: one record per section (derived)\n"
            "- `inbox/`: proposed decisions waiting for a ruling\n"
            "- `evidence/`: chunks, claims and intent from the pipeline\n"
            "- `tests/`: reproductions and other tests per section\n"
            "- `captures/`: reference captures of the real UI\n"
        )
        self.materialize()

    # log
    def records(self) -> list[dict]:
        if not self.log_path.exists():
            return []
        out = []
        for line in self.log_path.read_text().splitlines():
            line = line.strip()
            if line:
                out.append(json.loads(line))
        return out

    def next_seq(self) -> int:
        recs = self.records()
        return (recs[-1]["seq"] + 1) if recs else 1

    def append(self, kind: str, record: dict, ident: str | None = None) -> dict:
        line = {"v": 1, "seq": self.next_seq(), "at": now(), "kind": kind, "id": ident or f"dec_{ulid()}", "record": record}
        with self.log_path.open("a") as f:
            f.write(json.dumps(line, ensure_ascii=False) + "\n")
        return line

    def effective(self) -> list[dict]:
        """Records that still apply: last record per id wins; undone ones drop out."""
        recs = self.records()
        last: dict[str, dict] = {}
        order: list[str] = []
        undone = set()
        for r in recs:
            if r["kind"] == "undo":
                undone.add(r["record"]["target"])
                continue
            if r["kind"] == "redo":
                undone.discard(r["record"]["target"])
                continue
            if r["id"] not in last:
                order.append(r["id"])
            last[r["id"]] = r
        return [last[i] for i in order if i not in undone]

    def replay(self, upto_seq: int | None = None) -> Model:
        m = Model(self.meta())
        for r in self.effective():
            if upto_seq is not None and r["seq"] > upto_seq:
                break
            for op in r["record"].get("ops", []):
                m.apply(op, {"decision": r["id"]})
        return m

    def dry_run(self, ops: list[dict]) -> Model:
        m = self.replay()
        for op in ops:
            m.apply(op, {"decision": "dry-run"})
        return m

    # inbox
    def proposals(self) -> list[dict]:
        if not self.inbox.exists():
            return []
        out = []
        for p in sorted(self.inbox.glob("*.json")):
            out.append(json.loads(p.read_text()))
        return out

    def proposal(self, pid: str) -> dict:
        p = self.inbox / f"{pid}.json"
        if not p.exists():
            raise StoreError(f"no open proposal {pid}")
        return json.loads(p.read_text())

    def rejected(self) -> list[dict]:
        p = self.path / "rejections.jsonl"
        if not p.exists():
            return []
        return [json.loads(l) for l in p.read_text().splitlines() if l.strip()]

    @staticmethod
    def fingerprint(prop: dict) -> str:
        basis = json.dumps(
            {"kind": prop.get("kind"), "sectionId": prop.get("sectionId"), "prompt": prop.get("prompt")}, sort_keys=True
        )
        return hashlib.sha1(basis.encode()).hexdigest()[:16]

    def propose(self, prop: dict) -> dict:
        """Validate a proposal and put it in the inbox."""
        prop = dict(prop)
        prop.setdefault("id", f"dec_{ulid()}")
        prop.setdefault("at", now())
        prop.setdefault("kind", "grouping")
        if not prop.get("prompt"):
            raise StoreError("a proposal needs a prompt")
        opts = prop.get("options") or []
        if not opts:
            raise StoreError("a proposal needs at least one option")
        keys = set()
        for o in opts:
            if not o.get("key") or o["key"] in keys:
                raise StoreError("each option needs a unique key")
            keys.add(o["key"])
            o.setdefault("ops", [])
            # every option must apply cleanly to the store as it stands
            self.dry_run(o["ops"])
        prop.setdefault("recommended", opts[0]["key"])
        if prop["recommended"] not in keys:
            raise StoreError("recommended option is not among the options")
        fp = self.fingerprint(prop)
        prop["fingerprint"] = fp
        if any(r.get("fingerprint") == fp for r in self.rejected()):
            raise StoreError(f"rejected idea: a proposal with fingerprint {fp} was rejected before")
        self.inbox.mkdir(exist_ok=True)
        (self.inbox / f"{prop['id']}.json").write_text(json.dumps(prop, indent=2, ensure_ascii=False) + "\n")
        return prop

    def takes_back(self, ops: list[dict]) -> list[str]:
        """Spec 9.7: would these ops undo an approved decision? Returns reasons."""
        m = self.replay()
        reasons = []
        for op in ops:
            if op.get("op") == "state.set":
                try:
                    n = m.get(op["id"])
                except StoreError:
                    continue
                if STATES.index(op["state"]) < STATES.index(n.get("state", "drafted")) and not op.get("reopen"):
                    reasons.append(f"{n['id']} would drop from {n['state']} to {op['state']} without reopen")
        return reasons

    def decide(self, pid: str, choose: str | None = None, note: str | None = None, by: str = "user") -> dict:
        prop = self.proposal(pid)
        choose = choose or prop["recommended"]
        opt = next((o for o in prop["options"] if o["key"] == choose), None)
        if not opt:
            raise StoreError(f"{pid} has no option {choose}; options: {[o['key'] for o in prop['options']]}")
        ops = opt.get("ops", [])
        problems = self.takes_back(ops)
        if problems and not prop.get("allowTakeBack"):
            raise StoreError("takes back an approved decision: " + "; ".join(problems))
        self.dry_run(ops)  # raises before anything is written
        record = {
            "sectionId": prop.get("sectionId"),
            "prompt": prop["prompt"],
            "options": [{"key": o["key"], "label": o.get("label", o["key"])} for o in prop["options"]],
            "recommended": prop["recommended"],
            "chosen": choose,
            "note": note,
            "by": by,
            "evidence": prop.get("evidence", []),
            "ops": ops,
            "source": prop.get("source"),
        }
        line = self.append(prop.get("kind", "grouping"), record, ident=prop["id"])
        if opt.get("reject"):
            with (self.path / "rejections.jsonl").open("a") as f:
                f.write(
                    json.dumps(
                        {
                            "id": f"rej_{ulid()}",
                            "fingerprint": prop["fingerprint"],
                            "text": prop["prompt"],
                            "reason": note or opt.get("label"),
                            "decisionId": prop["id"],
                        }
                    )
                    + "\n"
                )
        (self.inbox / f"{pid}.json").unlink()
        self.materialize()
        return line

    def apply_direct(self, kind: str, ops: list[dict], prompt: str, section: str | None = None, by: str = "pipeline"):
        """Record ops that need no ruling (e.g. anchor updates with no spec impact)."""
        self.dry_run(ops)
        line = self.append(kind, {"sectionId": section, "prompt": prompt, "chosen": "auto", "by": by, "ops": ops})
        self.materialize()
        return line

    def undo(self, note: str | None = None) -> dict:
        eff = self.effective()
        if not eff:
            raise StoreError("nothing to undo")
        target = eff[-1]
        line = self.append("undo", {"target": target["id"], "note": note})
        self.materialize()
        return line

    # materialize -----------------------------------------------------------
    def materialize(self) -> dict:
        m = self.replay()
        nums = m.numbering()
        order = m.order()
        for d in ("sections", "pieces", "trays"):
            p = self.path / d
            if p.exists():
                shutil.rmtree(p)
            p.mkdir(parents=True)
        nodes = {}
        for nid in ["root", *order]:
            n = m.nodes[nid]
            state = m.tray_state(nid) if n["type"] == "tray" else n["state"]
            out = {
                "id": nid,
                "type": n["type"],
                "name": n["name"],
                "kind": n.get("kind"),
                "number": nums.get(nid, ""),
                "parentId": n.get("parentId"),
                "children": list(n.get("children", [])),
                "state": state,
                "weight": m.weight(nid),
                "summary": n.get("summary", ""),
                "flags": n.get("flags", {}),
                "hasText": bool(n.get("text")),
                "oldids": n.get("oldids", []),
            }
            if n["type"] == "piece":
                out["test"] = n.get("test")
                out["status"] = n.get("status")
                out["claimCount"] = len(n.get("claims", []))
                out["anchors"] = n.get("anchors", [])[:6]
            nodes[nid] = out
            if nid == "root":
                continue
            rec = dict(n)
            rec["number"] = nums.get(nid, "")
            rec["links"] = {
                "out": [l for l in m.links if l["from"] == nid],
                "in": [l for l in m.links if l["to"] == nid],
            }
            folder = "pieces" if n["type"] == "piece" else "trays"
            (self.path / folder / f"{nid}.json").write_text(json.dumps(rec, indent=2, ensure_ascii=False) + "\n")
            (self.path / "sections" / f"{nid}.md").write_text(self.section_markdown(m, nid, nums))
        if m.charter:
            (self.path / "charter.md").write_text(m.charter.rstrip() + "\n")
        pieces = [n for n in nodes.values() if n["type"] == "piece"]
        counts = {s: sum(1 for p in pieces if p["state"] == s) for s in STATES}
        recs = self.records()
        tree = {
            "v": 1,
            "project": m.meta.get("project"),
            "sha": m.meta.get("sha"),
            "seq": recs[-1]["seq"] if recs else 0,
            "lastDecision": (
                {"id": recs[-1]["id"], "kind": recs[-1]["kind"], "prompt": recs[-1]["record"].get("prompt"), "at": recs[-1]["at"]}
                if recs
                else None
            ),
            "counts": {**counts, "pieces": len(pieces), "trays": sum(1 for n in nodes.values() if n["type"] == "tray") - 1},
            "hasCharter": bool(m.charter),
            "root": "root",
            "order": order,
            "nodes": nodes,
            "links": m.links,
            "aliases": m.aliases,
            "inbox": [
                {"id": p["id"], "kind": p.get("kind"), "sectionId": p.get("sectionId"), "prompt": p.get("prompt")}
                for p in self.proposals()
            ],
        }
        (self.path / "tree.json").write_text(json.dumps(tree, indent=1, ensure_ascii=False) + "\n")
        return tree

    def section_markdown(self, m: Model, nid: str, nums: dict) -> str:
        n = m.nodes[nid]
        lines = [f"# {nums.get(nid, '')} {n['name']} `{nid}`", ""]
        if n.get("summary"):
            lines += [f"*{n['summary']}*", ""]
        if n.get("text"):
            lines += [n["text"].rstrip(), ""]
        else:
            lines += ["_No section text yet._", ""]
        return "\n".join(lines)

    def tree(self) -> dict:
        p = self.path / "tree.json"
        if not p.exists():
            return self.materialize()
        return json.loads(p.read_text())

    # git -------------------------------------------------------------------
    def commit(self, message: str) -> bool:
        try:
            top = subprocess.run(
                ["git", "rev-parse", "--show-toplevel"], cwd=self.path, capture_output=True, text=True, check=True
            ).stdout.strip()
        except Exception:
            return False
        rel = os.path.relpath(self.path, top)
        subprocess.run(["git", "add", "-A", "--", rel], cwd=top, capture_output=True)
        r = subprocess.run(
            ["git", "commit", "-q", "-m", message, "--", rel],
            cwd=top,
            capture_output=True,
            text=True,
            env={**os.environ, "SPEC_JIGSAW_WRITER": "1"},
        )
        return r.returncode == 0
