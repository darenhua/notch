"""Pour (spec clause 4): chunks, claims with span check, and intent.

Claims are written by a generative model. In a Claude Code session that model
is the agent itself: `spec claims batches` writes one prompt file per batch of
chunks, the agent (or its subagents) answer each with JSON lines, and
`spec claims ingest` validates every claim (span check, spec 4.4) before it
enters the evidence.
"""

from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path

from .store import Store, StoreError, now
from . import swift_index as sx

CLAIM_TYPES = ("validation", "calculation", "workflow", "authorization", "flow", "side-effect", "data-shape", "ui", "incidental")


def repo_of(store: Store) -> Path:
    meta = store.meta()
    return (store.path.parent / meta.get("repo", "..")).resolve() if meta.get("repo") not in (None, ".") else store.path.parent.resolve()


def ev(store: Store) -> Path:
    p = store.path / "evidence"
    p.mkdir(exist_ok=True)
    return p


def read_jsonl(p: Path) -> list[dict]:
    if not p.exists():
        return []
    return [json.loads(l) for l in p.read_text().splitlines() if l.strip()]


def write_jsonl(p: Path, rows: list[dict]):
    p.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows))


# --------------------------------------------------------------------------
# chunks
# --------------------------------------------------------------------------


def pour(store: Store, sha: str | None = None) -> dict:
    meta = store.meta()
    sha = sha or meta["sha"]
    repo = repo_of(store)
    chunks, idx = sx.chunk_repo(repo, sha)
    symbols = sx.symbol_index(idx)
    write_jsonl(ev(store) / "chunks.jsonl", chunks)
    (ev(store) / "symbols.json").write_text(json.dumps(symbols, indent=1) + "\n")
    files = sorted({c["path"] for c in chunks})
    total = sum(c["lines"] for c in chunks)
    cov = {"at": now(), "sha": sha, "files": len(files), "chunks": len(chunks), "lines": total, "invariant": "every line in exactly one chunk"}
    (ev(store) / "coverage.json").write_text(json.dumps(cov, indent=2) + "\n")
    return cov


def chunks(store: Store) -> list[dict]:
    return read_jsonl(ev(store) / "chunks.jsonl")


def chunk_source(store: Store, c: dict) -> list[str]:
    src = sx.read_at(repo_of(store), c["sha"], c["path"]).decode("utf-8", "replace").split("\n")
    return src[c["start"] - 1 : c["end"]]


# --------------------------------------------------------------------------
# claims
# --------------------------------------------------------------------------

CLAIM_PROMPT = """You are writing claims for Spec jigsaw (spec clauses 4.3–4.5).
For each chunk below, write zero or more claims. A claim is ONE statement of
behaviour the code has: what it shows, validates, calculates, decides, stores,
sends or how it flows. Skip guards (nil checks, early returns) unless they
encode a product rule. Skip pure boilerplate (imports, CodingKeys, previews).

Answer with JSON lines only, one claim per line, no prose, no code fences:
{"chunk": "<chunk id>", "text": "<one sentence, present tense>", "type": "<type>", "start": <line>, "end": <line>, "importance": <1-5>, "intended": <0.0-1.0>}

- type is one of: validation, calculation, workflow, authorization, flow, side-effect, data-shape, ui, incidental
- start/end are the absolute file line numbers shown in the left margin, and MUST lie inside that chunk's range
- importance: 5 = the product depends on it, 1 = cosmetic or incidental
- intended: your probability that a person asked for this behaviour (versus an accident of implementation)
- Aim for 1–4 claims for a typical chunk; a large view body may need more.
"""


def claim_batches(store: Store, size_lines: int = 900, only_missing: bool = True) -> list[Path]:
    cs = chunks(store)
    have = {c["chunk"] for c in read_jsonl(ev(store) / "claims.jsonl")}
    done_empty = set(json.loads((ev(store) / "claims-empty.json").read_text())) if (ev(store) / "claims-empty.json").exists() else set()
    todo = [c for c in cs if not (only_missing and (c["id"] in have or c["id"] in done_empty))]
    out_dir = store.path.parent / ".jigsaw" / "batches"
    out_dir.mkdir(parents=True, exist_ok=True)
    for old in out_dir.glob("batch-*"):
        old.unlink()
    batches: list[list[dict]] = []
    cur: list[dict] = []
    n = 0
    for c in todo:
        if cur and (n + c["lines"] > size_lines or cur[-1]["path"].split("/")[1:2] != c["path"].split("/")[1:2] and n > size_lines / 2):
            batches.append(cur)
            cur, n = [], 0
        cur.append(c)
        n += c["lines"]
    if cur:
        batches.append(cur)
    paths = []
    for i, b in enumerate(batches, 1):
        parts = [CLAIM_PROMPT, f"\nBatch {i} of {len(batches)}. Write your answer to: .jigsaw/batches/batch-{i:02d}.out.jsonl\n"]
        for c in b:
            src = chunk_source(store, c)
            parts.append(f"\n=== chunk {c['id']}  {c['path']}:{c['start']}-{c['end']}  ({c['kind']} {c['symbolPath']})")
            for k, line in enumerate(src):
                parts.append(f"{c['start'] + k:>5}| {line}")
        p = out_dir / f"batch-{i:02d}.md"
        p.write_text("\n".join(parts) + "\n")
        paths.append(p)
    return paths


def _claim_id(chunk_id: str, text: str) -> str:
    return "clm_" + hashlib.sha1(f"{chunk_id}|{text.strip().lower()}".encode()).hexdigest()[:12]


def ingest_claims(store: Store, files: list[str]) -> dict:
    cs = {c["id"]: c for c in chunks(store)}
    path = ev(store) / "claims.jsonl"
    existing = read_jsonl(path)
    ids = {c["id"] for c in existing}
    added, rejected, seen_chunks = 0, [], set()
    for f in files:
        for ln, line in enumerate(Path(f).read_text().splitlines(), 1):
            line = line.strip().strip(",")
            if not line or line.startswith("```"):
                continue
            try:
                row = json.loads(line)
            except json.JSONDecodeError:
                rejected.append(f"{f}:{ln}: not JSON")
                continue
            ch = cs.get(row.get("chunk"))
            if not ch:
                rejected.append(f"{f}:{ln}: unknown chunk {row.get('chunk')}")
                continue
            seen_chunks.add(ch["id"])
            if row.get("empty"):
                continue
            st, en = int(row.get("start", 0)), int(row.get("end", 0))
            # span check (spec 4.4 step 1): cited range must lie inside the chunk
            if not (ch["start"] <= st <= en <= ch["end"]):
                # clamp an off-by-a-few range rather than lose the claim, and say so
                if st <= ch["end"] and en >= ch["start"]:
                    st, en = max(st, ch["start"]), min(en, ch["end"])
                    row["spanClamped"] = True
                else:
                    rejected.append(f"{f}:{ln}: span {row.get('start')}-{row.get('end')} outside {ch['path']}:{ch['start']}-{ch['end']}")
                    continue
            typ = row.get("type", "incidental")
            if typ not in CLAIM_TYPES:
                typ = "incidental"
            text = str(row.get("text", "")).strip()
            if not text:
                rejected.append(f"{f}:{ln}: empty text")
                continue
            cid = _claim_id(ch["id"], text)
            if cid in ids:
                continue
            ids.add(cid)
            imp = int(row.get("importance", 3))
            intended = float(row.get("intended", 0.5))
            existing.append(
                {
                    "id": cid,
                    "chunk": ch["id"],
                    "text": text,
                    "type": typ,
                    "origin": "code",
                    "anchor": f"[{ch['sha'][:10]}:{ch['path']}:{st}-{en}#{ch['id']}]",
                    "path": ch["path"],
                    "start": st,
                    "end": en,
                    "symbolPath": ch["symbolPath"],
                    "importance": max(1, min(5, imp)),
                    "intended": max(0.0, min(1.0, intended)),
                    "spanClamped": row.get("spanClamped", False),
                    "intent": [],
                }
            )
            added += 1
    write_jsonl(path, existing)
    # chunks a batch answered with no claim are recorded so they are not asked again
    with_claims = {c["chunk"] for c in existing}
    empty_path = ev(store) / "claims-empty.json"
    empty = set(json.loads(empty_path.read_text())) if empty_path.exists() else set()
    empty |= {c for c in seen_chunks if c not in with_claims}
    empty_path.write_text(json.dumps(sorted(empty)) + "\n")
    if rejected:
        (ev(store) / "claims-rejected.txt").write_text("\n".join(rejected) + "\n")
    return {"added": added, "rejected": len(rejected), "total": len(existing), "rejectedLines": rejected[:20]}


def claims(store: Store) -> list[dict]:
    return read_jsonl(ev(store) / "claims.jsonl")


def claim_status(store: Store) -> dict:
    cs = chunks(store)
    cl = claims(store)
    empty_path = ev(store) / "claims-empty.json"
    empty = set(json.loads(empty_path.read_text())) if empty_path.exists() else set()
    with_claims = {c["chunk"] for c in cl}
    missing = [c for c in cs if c["id"] not in with_claims and c["id"] not in empty]
    return {
        "chunks": len(cs),
        "claims": len(cl),
        "chunksWithClaims": len(with_claims),
        "chunksAnsweredEmpty": len(empty),
        "chunksMissing": len(missing),
        "unclaimed": sum(1 for c in cl if not c.get("intent")),
    }


# --------------------------------------------------------------------------
# intent: wanted claims from the documents (spec 4.6, reduced)
# --------------------------------------------------------------------------

INTENT_PROMPT = """You are reading intent documents for Spec jigsaw's rant pass (spec 4.6).
Extract WANTED claims: each is one statement of behaviour or quality the author
wants the product to have. Keep the author's meaning; one requirement per line.
Skip history, marketing, setup steps for developers and anything not about the product.

Answer with JSON lines only, no prose, no code fences:
{"doc": "<doc path>", "start": <line>, "end": <line>, "text": "<one sentence>", "kind": "<feature|rule|quality|non-goal|charter>", "symbols": ["<Swift type names or screens this most likely concerns, if any>"]}

- start/end are the document line numbers shown in the left margin
- kind "charter" is for who the product is for, the pain it removes, ranked goals, what is out of scope
- kind "non-goal" is for things the author says the product must not do
"""

DOCS = ["spec.md", "spec-chat.md", "README.md", "Specs/Projects/01-functional-core.md", "Specs/Projects/02-projects-experience.md"]


def intent_batches(store: Store, docs: list[str] | None = None, size_lines: int = 700) -> list[Path]:
    repo = repo_of(store)
    out_dir = store.path.parent / ".jigsaw" / "intent"
    out_dir.mkdir(parents=True, exist_ok=True)
    for old in out_dir.glob("intent-*"):
        old.unlink()
    paths = []
    i = 0
    for d in docs or DOCS:
        if not (repo / d).exists():
            continue
        lines = (repo / d).read_text().split("\n")
        for s in range(0, len(lines), size_lines):
            i += 1
            body = [f"{s + k + 1:>5}| {l}" for k, l in enumerate(lines[s : s + size_lines])]
            p = out_dir / f"intent-{i:02d}.md"
            p.write_text(INTENT_PROMPT + f"\nWrite your answer to: .jigsaw/intent/intent-{i:02d}.out.jsonl\n\n=== doc {d} lines {s + 1}-{min(len(lines), s + size_lines)}\n" + "\n".join(body) + "\n")
            paths.append(p)
    return paths


def ingest_intent(store: Store, files: list[str]) -> dict:
    repo = repo_of(store)
    path = ev(store) / "intent.jsonl"
    rows = read_jsonl(path)
    ids = {r["id"] for r in rows}
    added, rejected = 0, []
    for f in files:
        for ln, line in enumerate(Path(f).read_text().splitlines(), 1):
            line = line.strip().strip(",")
            if not line or line.startswith("```"):
                continue
            try:
                r = json.loads(line)
            except json.JSONDecodeError:
                rejected.append(f"{f}:{ln}: not JSON")
                continue
            doc = r.get("doc")
            if not doc or not (repo / doc).exists():
                rejected.append(f"{f}:{ln}: unknown doc {doc}")
                continue
            dl = (repo / doc).read_text().split("\n")
            st, en = int(r.get("start", 1)), int(r.get("end", r.get("start", 1)))
            if not (1 <= st <= en <= len(dl)):
                rejected.append(f"{f}:{ln}: lines {st}-{en} outside {doc}")
                continue
            text = str(r.get("text", "")).strip()
            iid = f"doc:{doc}:{st}-{en}"
            wid = "want_" + hashlib.sha1(f"{iid}|{text.lower()}".encode()).hexdigest()[:12]
            if wid in ids or not text:
                continue
            ids.add(wid)
            rows.append(
                {
                    "id": wid,
                    "evidence": iid,
                    "doc": doc,
                    "start": st,
                    "end": en,
                    "excerpt": "\n".join(dl[st - 1 : en])[:600],
                    "text": text,
                    "kind": r.get("kind", "feature"),
                    "symbols": [s for s in r.get("symbols", []) if isinstance(s, str)],
                    "origin": "rant",
                    "matches": [],
                }
            )
            added += 1
    write_jsonl(path, rows)
    return {"added": added, "rejected": len(rejected), "total": len(rows), "rejectedLines": rejected[:20]}


_WORD = re.compile(r"[a-z][a-z0-9]+")
_STOP = set(
    "the a an and or of to in on for with is are be it its this that as by at from into when while than then not no can cue user users each one any all only so do does has have".split()
)


def _tokens(s: str) -> set[str]:
    words = [w for w in _WORD.findall(re.sub(r"([a-z])([A-Z])", r"\1 \2", s).lower()) if w not in _STOP and len(w) > 2]
    return {w[:-1] if w.endswith("s") and len(w) > 4 else w for w in words}


def match_intent(store: Store, threshold: float = 0.22) -> dict:
    """Match wanted claims to code claims (spec 4.6). Scorer reduced to token overlap,
    restricted to the symbols the reader named when it named any."""
    wanted = read_jsonl(ev(store) / "intent.jsonl")
    cl = claims(store)
    toks = {c["id"]: _tokens(c["text"] + " " + c["symbolPath"]) for c in cl}
    by_symbol: dict[str, list[str]] = {}
    for c in cl:
        top = c["symbolPath"].split(".")[0].split("#")[0].split("+")[0]
        by_symbol.setdefault(top, []).append(c["id"])
    for c in cl:
        c["intent"] = []
    cmap = {c["id"]: c for c in cl}
    matched = 0
    for w in wanted:
        if w["kind"] in ("charter", "non-goal"):
            w["matches"] = []
            continue
        wt = _tokens(w["text"] + " " + " ".join(w.get("symbols", [])))
        pool = [cid for s in w.get("symbols", []) for cid in by_symbol.get(s, [])] or list(toks)
        scored = []
        for cid in pool:
            inter = len(wt & toks[cid])
            if not inter:
                continue
            score = inter / (len(wt | toks[cid]) ** 0.5 * max(1, len(wt)) ** 0.5)
            if w.get("symbols") and cid in pool:
                score += 0.1
            scored.append((score, cid))
        scored.sort(reverse=True)
        w["matches"] = [cid for s, cid in scored[:5] if s >= threshold]
        if w["matches"]:
            matched += 1
        for cid in w["matches"]:
            cmap[cid]["intent"].append(w["evidence"])
    write_jsonl(ev(store) / "intent.jsonl", wanted)
    write_jsonl(ev(store) / "claims.jsonl", cl)
    features = [w for w in wanted if w["kind"] not in ("charter", "non-goal")]
    write_jsonl(ev(store) / "unbuilt.jsonl", [w for w in features if not w["matches"]])
    return {
        "wanted": len(wanted),
        "featureLike": len(features),
        "matched": matched,
        "unbuilt": sum(1 for w in features if not w["matches"]),
        "codeClaims": len(cl),
        "unclaimed": sum(1 for c in cl if not c["intent"]),
    }
