"""CodeIndex binding for Swift (spec 11.1), on tree-sitter's Swift grammar.

Provides symbol spans, a type index (views, enums and their cases, what each
type references) and the chunker with the coverage invariant (spec 4.1).
"""

from __future__ import annotations

import hashlib
import re
import subprocess
from dataclasses import dataclass, field
from pathlib import Path

try:
    import tree_sitter as _ts
    import tree_sitter_swift as _tss

    _LANG = _ts.Language(_tss.language())
    _PARSER = _ts.Parser(_LANG)
except Exception:  # pragma: no cover - fallback path
    _PARSER = None

TYPE_NODES = {"class_declaration", "protocol_declaration"}
MEMBER_NODES = {"function_declaration", "property_declaration", "init_declaration", "subscript_declaration", "class_declaration", "protocol_declaration", "typealias_declaration"}
TOP_NODES = TYPE_NODES | {"function_declaration", "property_declaration", "typealias_declaration"}

# chunk sizing (spec 4.1 step 5)
WINDOW_CAP = 90  # a chunk longer than this is split
MERGE_UNDER = 30  # adjacent chunks shorter than this merge when they share a parent
MEMBER_MIN = 8  # members shorter than this stay inside their type's header chunk


@dataclass
class Symbol:
    name: str
    kind: str  # struct, class, enum, extension, protocol, actor, func, var, init
    path: str
    start: int  # 1-indexed inclusive
    end: int
    symbolPath: str
    parent: str | None = None
    inherits: list[str] = field(default_factory=list)
    cases: list[str] = field(default_factory=list)
    refs: list[str] = field(default_factory=list)
    calls: list[str] = field(default_factory=list)
    members: list["Symbol"] = field(default_factory=list)

    @property
    def isView(self) -> bool:
        return self.kind in ("struct", "class") and any(i in ("View", "NSViewRepresentable", "App") for i in self.inherits)


def _text(n, src: bytes) -> str:
    return src[n.start_byte : n.end_byte].decode("utf-8", "replace")


def _decl_kind(n, src) -> str:
    for c in n.children:
        if c.type in ("struct", "class", "enum", "extension", "actor", "protocol"):
            return c.type
    if n.type == "protocol_declaration":
        return "protocol"
    return n.type.replace("_declaration", "")


def _decl_name(n, src) -> str:
    nm = n.child_by_field_name("name")
    if nm is not None:
        return _text(nm, src)
    # extensions name a type through user_type
    for c in n.named_children:
        if c.type in ("user_type", "type_identifier", "simple_identifier", "pattern"):
            return _text(c, src)
    return "?"


def _inherits(n, src) -> list[str]:
    out = []
    for c in n.named_children:
        if c.type == "inheritance_specifier":
            out.append(re.sub(r"<.*", "", _text(c, src)).strip())
    return out


def _enum_cases(body, src) -> list[str]:
    cases = []
    for c in body.named_children:
        if c.type == "enum_entry":
            for cc in c.named_children:
                if cc.type == "simple_identifier":
                    cases.append(_text(cc, src))
    return cases


_IDENT_RE = re.compile(r"\b([A-Z][A-Za-z0-9_]+)\b")
_CALL_RE = re.compile(r"\b([a-z][A-Za-z0-9_]*)\s*\(")


def _refs(n, src) -> tuple[list[str], list[str]]:
    txt = _text(n, src)
    txt = re.sub(r'"(?:\\.|[^"\\])*"', '""', txt)  # drop string literals
    txt = re.sub(r"//[^\n]*", "", txt)
    refs = sorted(set(_IDENT_RE.findall(txt)))
    calls = sorted(set(_CALL_RE.findall(txt)))
    return refs, calls


def _body(n):
    for c in n.named_children:
        if c.type in ("class_body", "enum_class_body", "protocol_body"):
            return c
    return None


def parse_file(path: str, src: bytes) -> list[Symbol]:
    if _PARSER is None:
        return _regex_symbols(path, src)
    tree = _PARSER.parse(src)

    def make(n, parent_path: str | None, parent_name: str | None) -> Symbol:
        kind = _decl_kind(n, src)
        name = _decl_name(n, src)
        sp = f"{parent_path}.{name}" if parent_path else name
        sym = Symbol(name=name, kind=kind, path=path, start=n.start_point.row + 1, end=n.end_point.row + 1, symbolPath=sp, parent=parent_name)
        if n.type in TYPE_NODES:
            sym.inherits = _inherits(n, src)
            body = _body(n)
            if body is not None:
                if kind == "enum":
                    sym.cases = _enum_cases(body, src)
                for c in body.named_children:
                    if c.type in MEMBER_NODES:
                        sym.members.append(make(c, sp, name))
        sym.refs, sym.calls = _refs(n, src)
        return sym

    out = []
    for c in tree.root_node.named_children:
        if c.type in TOP_NODES:
            out.append(make(c, None, None))
    # extensions of the same type in one file get distinct symbol paths
    seen: dict[str, int] = {}
    for s in out:
        if s.kind == "extension":
            k = s.symbolPath
            seen[k] = seen.get(k, 0) + 1
            if seen[k] > 1:
                s.symbolPath = f"{k}+ext{seen[k]}"
    return out


def _regex_symbols(path, src) -> list[Symbol]:
    """Fallback when tree-sitter is unavailable: `struct X: View {` with brace matching."""
    text = src.decode("utf-8", "replace")
    lines = text.split("\n")
    out = []
    pat = re.compile(r"^(?:\s*(?:public|private|fileprivate|internal|final)\s+)*(struct|class|enum|extension|protocol|actor)\s+([A-Za-z0-9_.]+)([^{]*)\{")
    i = 0
    while i < len(lines):
        m = pat.match(lines[i])
        if m:
            depth, j = 0, i
            while j < len(lines):
                depth += lines[j].count("{") - lines[j].count("}")
                if depth <= 0 and j >= i:
                    break
                j += 1
            inh = [x.strip() for x in m.group(3).lstrip(":").split(",") if x.strip()]
            out.append(Symbol(name=m.group(2), kind=m.group(1), path=path, start=i + 1, end=j + 1, symbolPath=m.group(2), inherits=inh))
            i = j + 1
        else:
            i += 1
    return out


# --------------------------------------------------------------------------
# Repository listing
# --------------------------------------------------------------------------


def list_files(repo: Path, sha: str | None, suffix: str = ".swift") -> list[str]:
    try:
        ref = sha if sha and sha != "unknown" else "HEAD"
        out = subprocess.run(["git", "ls-tree", "-r", "--name-only", ref], cwd=repo, capture_output=True, text=True, check=True).stdout
        files = [f for f in out.splitlines() if f.endswith(suffix)]
    except Exception:
        files = [str(p.relative_to(repo)) for p in repo.rglob(f"*{suffix}")]
    return sorted(files)


def read_at(repo: Path, sha: str | None, path: str) -> bytes:
    if sha and sha != "unknown":
        try:
            return subprocess.run(["git", "show", f"{sha}:{path}"], cwd=repo, capture_output=True, check=True).stdout
        except Exception:
            pass
    return (repo / path).read_bytes()


def index_repo(repo: Path, sha: str | None, files: list[str] | None = None) -> dict[str, tuple[bytes, list[Symbol]]]:
    out = {}
    for f in files or list_files(repo, sha):
        src = read_at(repo, sha, f)
        out[f] = (src, parse_file(f, src))
    return out


# --------------------------------------------------------------------------
# Chunker (spec 4.1)
# --------------------------------------------------------------------------


def _hash(lines: list[str]) -> str:
    norm = "\n".join(l.strip() for l in lines if l.strip())
    return hashlib.sha1(norm.encode()).hexdigest()[:16]


class CoverageError(Exception):
    pass


def chunk_file(path: str, src: bytes, symbols: list[Symbol], sha: str) -> list[dict]:
    text = src.decode("utf-8", "replace")
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines = lines[:-1]
    n_lines = len(lines)
    if n_lines == 0:
        return []

    # 1. spans: types, and members of big types (innermost symbol owns its lines)
    spans: list[dict] = []

    def add_symbol(sym: Symbol, parent_sp: str | None):
        size = sym.end - sym.start + 1
        big_members = [m for m in sym.members if (m.end - m.start + 1) >= MEMBER_MIN]
        if size > WINDOW_CAP and big_members:
            for m in big_members:
                add_symbol(m, sym.symbolPath)
            # what remains of the type becomes class-header chunks
            owned = set()
            for m in big_members:
                owned.update(range(m.start, m.end + 1))
            seg_start = None
            for ln in range(sym.start, sym.end + 2):
                inside = ln <= sym.end and ln not in owned
                if inside and seg_start is None:
                    seg_start = ln
                elif not inside and seg_start is not None:
                    spans.append({"start": seg_start, "end": ln - 1, "kind": "class-header", "symbolPath": sym.symbolPath, "parent": parent_sp or sym.symbolPath})
                    seg_start = None
        else:
            kind = "symbol"
            spans.append({"start": sym.start, "end": sym.end, "kind": kind, "symbolPath": sym.symbolPath, "parent": parent_sp or sym.symbolPath})

    for s in symbols:
        add_symbol(s, None)
    spans.sort(key=lambda s: s["start"])

    # 2. resolve any overlap: later (inner) span wins its lines
    cleaned: list[dict] = []
    for s in spans:
        while cleaned and cleaned[-1]["end"] >= s["start"]:
            prev = cleaned.pop()
            if prev["start"] < s["start"]:
                cleaned.append({**prev, "end": s["start"] - 1})
            if prev["end"] > s["end"]:
                # previous span continues after this one
                cleaned.append(s)
                s = {**prev, "start": s["end"] + 1}
                break
        cleaned.append(s)
    cleaned.sort(key=lambda s: s["start"])

    # 3. fill gaps
    filled: list[dict] = []
    cur = 1
    for s in cleaned:
        if s["start"] > cur:
            kind = "module-prelude" if not filled else "toplevel"
            filled.append({"start": cur, "end": s["start"] - 1, "kind": kind, "symbolPath": f"{Path(path).stem}:{kind}", "parent": None})
        filled.append(s)
        cur = s["end"] + 1
    if cur <= n_lines:
        filled.append({"start": cur, "end": n_lines, "kind": "toplevel", "symbolPath": f"{Path(path).stem}:toplevel", "parent": None})

    # blank-only gap chunks attach to their neighbour instead of standing alone
    merged_blank: list[dict] = []
    for s in filled:
        body = lines[s["start"] - 1 : s["end"]]
        if s["kind"] in ("toplevel", "class-header") and all(not l.strip() for l in body) and merged_blank:
            merged_blank[-1]["end"] = s["end"]
            continue
        merged_blank.append(s)
    if merged_blank and merged_blank[0]["kind"] == "module-prelude" and len(merged_blank) > 1:
        body = lines[merged_blank[0]["start"] - 1 : merged_blank[0]["end"]]
        if all(not l.strip() for l in body):
            merged_blank[1]["start"] = 1
            merged_blank.pop(0)

    # 4. split long chunks into windows
    split: list[dict] = []
    for s in merged_blank:
        size = s["end"] - s["start"] + 1
        if size <= WINDOW_CAP:
            split.append(s)
            continue
        k = 0
        st = s["start"]
        parts = -(-size // WINDOW_CAP)
        step = -(-size // parts)
        while st <= s["end"]:
            en = min(s["end"], st + step - 1)
            split.append({**s, "start": st, "end": en, "kind": "window" if s["kind"] != "symbol" else "symbol", "symbolPath": f"{s['symbolPath']}#{k}"})
            st = en + 1
            k += 1

    # 5. merge adjacent small chunks sharing a parent
    merged: list[dict] = []
    for s in split:
        if merged:
            p = merged[-1]
            small = (p["end"] - p["start"] + 1) < MERGE_UNDER and (s["end"] - s["start"] + 1) < MERGE_UNDER
            same_parent = p.get("parent") and p.get("parent") == s.get("parent")
            if small and same_parent and (s["end"] - p["start"] + 1) <= WINDOW_CAP:
                p["end"] = s["end"]
                if p["symbolPath"] != s["symbolPath"]:
                    p.setdefault("merged", [p["symbolPath"]]).append(s["symbolPath"])
                continue
        merged.append(dict(s))

    # 6. coverage invariant (spec 4.1 step 7)
    covered = [0] * (n_lines + 1)
    for s in merged:
        for ln in range(s["start"], s["end"] + 1):
            covered[ln] += 1
    bad = [ln for ln in range(1, n_lines + 1) if covered[ln] != 1]
    if bad:
        raise CoverageError(f"{path}: lines covered {['%d×%d' % (ln, covered[ln]) for ln in bad[:10]]}")

    out = []
    counts: dict[str, int] = {}
    for s in merged:
        body = lines[s["start"] - 1 : s["end"]]
        key = f"{path}|{s['symbolPath']}"
        counts[key] = counts.get(key, 0) + 1
        cid = "chk_" + hashlib.sha1(f"{key}|{counts[key]}".encode()).hexdigest()[:10]
        out.append(
            {
                "id": cid,
                "sha": sha,
                "path": path,
                "start": s["start"],
                "end": s["end"],
                "kind": s["kind"],
                "symbolPath": s["symbolPath"],
                "parent": s.get("parent"),
                "merged": s.get("merged"),
                "contentHash": _hash(body),
                "lines": s["end"] - s["start"] + 1,
            }
        )
    return out


def chunk_repo(repo: Path, sha: str, files: list[str] | None = None) -> tuple[list[dict], dict]:
    idx = index_repo(repo, sha, files)
    chunks = []
    for f, (src, syms) in idx.items():
        chunks.extend(chunk_file(f, src, syms, sha))
    return chunks, idx


def symbol_index(idx: dict) -> list[dict]:
    """Flatten types for the tree proposal: one record per type-level symbol."""
    out = []

    def rec(s: Symbol, depth: int):
        out.append(
            {
                "name": s.name,
                "kind": s.kind,
                "path": s.path,
                "start": s.start,
                "end": s.end,
                "symbolPath": s.symbolPath,
                "parent": s.parent,
                "inherits": s.inherits,
                "isView": s.isView,
                "cases": s.cases,
                "refs": s.refs,
                "calls": s.calls,
                "depth": depth,
                "members": [m.name for m in s.members],
            }
        )
        for m in s.members:
            if m.kind in ("struct", "class", "enum", "extension", "protocol", "actor"):
                rec(m, depth + 1)

    for f, (src, syms) in idx.items():
        for s in syms:
            rec(s, 0)
    return out
