"""Tree proposal (plan section 5): frame, top trays, then fill each tray.

Each step turns evidence into ONE proposal in the inbox. Steps run in order:
the next is proposed once the previous is ruled on, because every option must
apply cleanly to the store as it stands.

Steps that need judgment the code cannot supply (flows, sub-tray names) read
an answer file the agent writes under .jigsaw/; when it is missing the step
writes a prompt explaining what to produce and stops.
"""

from __future__ import annotations

import json
import re
from collections import defaultdict
from pathlib import Path

from .store import Store, StoreError, slugify
from . import pour as pr

STEPS = ["charter", "trays", "navigation", "screens", "components", "flows", "logic", "services", "links"]

TOP_TRAYS = [
    ("sec-navigation", "Navigation", "navigation", "The places a user can be and how they move between them."),
    ("sec-flows", "Flows", "flow", "Ordered paths through screens toward one outcome."),
    ("sec-screens", "Screens", "screen", "Each view a user sees: its regions, states and actions."),
    ("sec-design-system", "Design system", "component", "Reusable elements and the foundations every screen draws on."),
    ("sec-logic", "Logic", "logic", "The behaviour underneath the screens: domain, planning, timeline, reconciliation."),
    ("sec-services", "Services", "service", "Hosts the spec calls out to: calendars, issue trackers, storage, the assistant."),
]
TRAY_LIMIT = 7


# --------------------------------------------------------------------------
# helpers
# --------------------------------------------------------------------------


class Ctx:
    def __init__(self, store: Store):
        self.store = store
        self.m = store.replay()
        self.repo = pr.repo_of(store)
        self.jig = store.path.parent / ".jigsaw"
        self.jig.mkdir(exist_ok=True)
        evp = store.path / "evidence"
        self.symbols = json.loads((evp / "symbols.json").read_text()) if (evp / "symbols.json").exists() else []
        self.chunks = pr.chunks(store)
        self.claims = pr.claims(store)
        self.intent = pr.read_jsonl(evp / "intent.jsonl")
        self.reserved = set()
        for p in store.proposals():
            for o in p["options"]:
                for op in o.get("ops", []):
                    if op.get("op") in ("tray.add", "piece.add"):
                        self.reserved.add(op["id"])
        self.sha = store.meta()["sha"]

    def mint(self, name: str) -> str:
        base = "sec-" + slugify(name)
        nid, i = base, 2
        while self.m.taken(nid) or nid in self.reserved:
            nid = f"{base}-{i}"
            i += 1
        self.reserved.add(nid)
        return nid

    def sym(self, name: str, kind: str | None = None) -> dict | None:
        for s in self.symbols:
            if s["name"] == name and (kind is None or s["kind"] == kind) and s["kind"] != "extension":
                return s
        return None

    def views(self) -> list[dict]:
        return [s for s in self.symbols if s["isView"]]

    def source(self, path: str) -> list[str]:
        return (self.repo / path).read_text().split("\n")

    def anchor(self, path: str, start: int, end: int) -> str:
        return f"{path}:{start}-{end}"

    def claims_in(self, path: str, start: int, end: int) -> list[dict]:
        return [c for c in self.claims if c["path"] == path and start <= c["start"] and c["end"] <= end]

    def intent_for(self, claim_ids: list[str]) -> list[str]:
        ids = set(claim_ids)
        out = []
        for c in self.claims:
            if c["id"] in ids:
                for e in c.get("intent", []):
                    if e not in out:
                        out.append(e)
        return out[:12]

    def status_of(self, cl: list[dict]) -> str:
        if not cl:
            return "clear"
        unclaimed = sum(1 for c in cl if not c.get("intent"))
        mean_int = sum(c.get("intended", 0.5) for c in cl) / len(cl)
        return "sky" if (unclaimed / len(cl) > 0.8 and mean_int < 0.5) else "clear"

    def piece(self, nid, name, tray, kind, summary, anchors: list[tuple[str, int, int]], extra=None) -> dict:
        cl = []
        for a in anchors:
            cl.extend(self.claims_in(*a))
        seen, uniq = set(), []
        for c in cl:
            if c["id"] not in seen:
                seen.add(c["id"])
                uniq.append(c)
        lines = sum(e - s + 1 for _, s, e in anchors)
        op = {
            "op": "piece.add",
            "id": nid,
            "name": name,
            "trayId": tray,
            "kind": kind,
            "summary": summary,
            "claims": [c["id"] for c in uniq],
            "anchors": [self.anchor(*a) for a in anchors],
            "intent": self.intent_for([c["id"] for c in uniq]),
            "weight": max(1, len(uniq) if uniq else round(lines / 20)),
            "status": self.status_of(uniq),
        }
        if extra:
            op.update(extra)
        return op

    def done(self, nid: str) -> bool:
        return self.m.exists(nid)

    def open_step(self, step: str) -> bool:
        return any((p.get("source") or {}).get("step") == step for p in self.store.proposals())


def human(name: str) -> str:
    """DayView -> Day, ReviewView -> Review, BlockEditor -> Block editor."""
    base = name[:-4] if name.endswith("View") and len(name) > 4 else name
    words = re.sub(r"([a-z])([A-Z])", r"\1 \2", base).split(" ")
    return " ".join([words[0]] + [w.lower() for w in words[1:]])


def _proposal(step: str, section: str, prompt: str, ops: list[dict], shows: str, why: str, stakes: str = "Low: any grouping can be moved later; ids stay.", evidence=None, kind="grouping") -> dict:
    return {
        "kind": kind,
        "sectionId": section,
        "prompt": prompt,
        "shows": shows,
        "why": why,
        "stakes": stakes,
        "evidence": evidence or [],
        "source": {"step": step, "by": "propose-tree"},
        "options": [
            {"key": "approve", "label": "Approve", "ops": ops},
            {"key": "send-back", "label": "Send back for another grouping", "ops": []},
        ],
        "recommended": "approve",
    }


def _summary_ops(ops):
    pieces = [o for o in ops if o["op"] == "piece.add"]
    trays = [o for o in ops if o["op"] == "tray.add"]
    return pieces, trays


def _split(ctx: Ctx, parent: str, groups: list[tuple[str, str, list[dict]]]) -> list[dict]:
    """Create one sub-tray per group under `parent`, re-parenting its pieces."""
    ops = []
    for name, summary, pieces in groups:
        if not pieces:
            continue
        tid = ctx.mint(f"{parent.removeprefix('sec-')} {name}")
        ops.append({"op": "tray.add", "id": tid, "name": name, "parentId": parent, "kind": "subtray", "summary": summary})
        for p in pieces:
            p["trayId"] = tid
            ops.append(p)
    return ops


# --------------------------------------------------------------------------
# steps
# --------------------------------------------------------------------------


def step_charter(ctx: Ctx) -> dict:
    wanted = [w for w in ctx.intent if w["kind"] in ("charter", "non-goal")]
    for_who = [w for w in wanted if w["kind"] == "charter"]
    non = [w for w in wanted if w["kind"] == "non-goal"]
    lines = ["# Charter", "", f"Spec of **{ctx.store.meta().get('project')}**, drafted from the intent documents. Every line cites where it came from.", ""]
    lines += ["## Who it is for and what it does", ""]
    lines += [f"- {w['text']} ({w['evidence']})" for w in for_who[:14]] or ["- (no charter statements found in the intent documents)"]
    lines += ["", "## Outside the spec", ""]
    lines += [f"- {w['text']} ({w['evidence']})" for w in non[:10]]
    lines += [
        "- The rendering technology. The spec says what a screen contains and does, not that it is SwiftUI.",
        "",
        "## Amendment: UI is inside the spec",
        "",
        "Clause 1.4 of the Spec jigsaw specification lists screens as hosts. For this project UI gets its own branch of the tree: "
        "navigation, flows, screens and components, each tested by an HTML reproduction a person approves by eye.",
        "",
        "## Sign-off",
        "",
        "- Drafted: the agent proposes, the owner approves the grouping.",
        "- Specified: the owner approves the section text.",
        "- Verified: the owner rules that the reproduction matches the real UI.",
    ]
    text = "\n".join(lines) + "\n"
    ops = [{"op": "charter.set", "text": text}]
    p = _proposal(
        "charter",
        "root",
        "Adopt this Charter as the frame of the spec?",
        ops,
        shows=f"{len(for_who)} statements of purpose and {len(non)} non-goals from the intent documents, plus the UI amendment.",
        why="The Charter fixes the board's frame; everything else is placed inside it.",
        stakes="Medium: widening the frame later is its own decision (charter-change).",
        evidence=[w["evidence"] for w in wanted[:12]],
        kind="charter",
    )
    p["preview"] = text
    return p


def step_trays(ctx: Ctx) -> dict:
    ops = []
    for i, (tid, name, kind, summary) in enumerate(TOP_TRAYS):
        if not ctx.m.exists(tid):
            ops.append({"op": "tray.add", "id": tid, "name": name, "parentId": "root", "kind": kind, "summary": summary, "position": i})
    return _proposal(
        "trays",
        "root",
        "Use these six top-level trays: " + ", ".join(n for _, n, _, _ in TOP_TRAYS) + "?",
        ops,
        shows="The fixed top level of a UI spec (navigation → flows → screens → components) plus the logic and services underneath.",
        why="Plan 3.2: the top levels are fixed by the UI model, so this is one decision.",
    )


# ---- navigation ------------------------------------------------------------


def _routes(ctx: Ctx) -> dict:
    """Read routing switches: `case .x: ViewName(` inside views that switch on a page or sheet."""
    routes = {}
    for v in ctx.views():
        src = ctx.source(v["path"])[v["start"] - 1 : v["end"]]
        body = "\n".join(src)
        found = re.findall(r"case\s+\.(\w+)[^:\n]*:\s*([A-Z]\w+)\(", body)
        if len(found) >= 3:
            routes[v["name"]] = {"view": v, "cases": found}
    return routes


def _settings_tabs(ctx: Ctx) -> list[dict]:
    v = ctx.sym("SettingsView")
    if not v:
        return []
    src = ctx.source(v["path"])
    body = src[v["start"] - 1 : v["end"]]
    tabs = re.findall(r'Text\("([^"]+)"\)\.tag\((\d+)\)', "\n".join(body))
    cases = dict(re.findall(r"case\s+(\d+):\s*(\w+)", "\n".join(body)))
    default = re.search(r"default:\s*(\w+)", "\n".join(body))
    out = []
    for label, num in tabs:
        target = cases.get(num) or (default.group(1) if default else None)
        rng = None
        if target and target[0].islower():
            # a computed property of SettingsView: find its span
            for i, line in enumerate(src[v["start"] - 1 : v["end"]], v["start"]):
                if re.search(rf"\bvar {target}\b", line):
                    depth, j = 0, i
                    for j in range(i, v["end"] + 1):
                        depth += src[j - 1].count("{") - src[j - 1].count("}")
                        if depth <= 0 and j > i:
                            break
                    rng = (i, j)
                    break
        out.append({"label": label, "tag": int(num), "target": target, "range": rng})
    return out


def step_navigation(ctx: Ctx) -> dict:
    tray = "sec-navigation"
    ops = []
    page = ctx.sym("Page", "enum")
    sheet = ctx.sym("Sheet", "enum")
    routes = _routes(ctx)
    if page:
        anchors = [(page["path"], page["start"], page["end"])]
        for name, r in routes.items():
            if any(c in page["cases"] for c, _ in r["cases"]):
                anchors.append((r["view"]["path"], r["view"]["start"], r["view"]["end"]))
        ops.append(
            ctx.piece(
                ctx.mint("Sections"),
                "Sections",
                tray,
                "navigation",
                f"Top-level sections of the main window: {', '.join(c.title() for c in page['cases'])}.",
                anchors,
                {"flags": {"cases": page["cases"]}},
            )
        )
    if sheet:
        anchors = [(sheet["path"], sheet["start"], sheet["end"])]
        sv = ctx.sym("SheetView")
        if sv:
            anchors.append((sv["path"], sv["start"], sv["end"]))
        ops.append(
            ctx.piece(
                ctx.mint("Sheets"),
                "Sheets",
                tray,
                "navigation",
                f"Modal sheets over the main window: {', '.join(sheet['cases'])}.",
                anchors,
                {"flags": {"cases": sheet["cases"]}},
            )
        )
    tabs = _settings_tabs(ctx)
    if tabs:
        sv = ctx.sym("SettingsView")
        ops.append(
            ctx.piece(
                ctx.mint("Settings tabs"),
                "Settings tabs",
                tray,
                "navigation",
                "Settings is divided into tabs: " + ", ".join(t["label"] for t in tabs) + ".",
                [(sv["path"], sv["start"], min(sv["end"], sv["start"] + 25))],
                {"flags": {"cases": [t["label"] for t in tabs]}},
            )
        )
    na = ctx.sym("NotchAction", "enum")
    if na:
        ops.append(
            ctx.piece(
                ctx.mint("Notch entry points"),
                "Notch entry points",
                tray,
                "navigation",
                "From the notch a user can: " + ", ".join(na["cases"]) + ".",
                [(na["path"], na["start"], na["end"])],
                {"flags": {"cases": na["cases"]}},
            )
        )
    # the menu bar item: AppDelegate's status menu
    ad = ctx.sym("AppDelegate")
    if ad:
        src = ctx.source(ad["path"])
        st = next((i for i, l in enumerate(src, 1) if "statusItem(withLength" in l), None)
        if st:
            en = min(len(src), st + 40)
            ops.append(
                ctx.piece(
                    ctx.mint("Menu bar menu"),
                    "Menu bar menu",
                    tray,
                    "navigation",
                    "The menu bar item reopens the planner, pauses reminders or quits.",
                    [(ad["path"], st, en)],
                )
            )
    return _proposal(
        "navigation",
        tray,
        f"Fill Navigation with {len(ops)} pieces read from the routing enums and entry points?",
        ops,
        shows=", ".join(o["name"] for o in ops),
        why="Navigation can be read from two enums and the settings picker, the strongest anchors in the code.",
    )


# ---- screens -----------------------------------------------------------------


def _screen_set(ctx: Ctx) -> dict:
    routes = _routes(ctx)
    page_views, sheet_views = [], []
    page = ctx.sym("Page", "enum")
    for name, r in routes.items():
        for case, view in r["cases"]:
            if page and case in page["cases"]:
                if view not in page_views:
                    page_views.append(view)
            else:
                if view not in sheet_views:
                    sheet_views.append(view)
    # roots: views hosted directly by AppKit code
    roots = []
    for s in ctx.symbols:
        if s["isView"]:
            continue
        for v in ctx.views():
            if v["name"] in s["refs"] and v["name"] not in roots and v["name"] in ("WorkspaceView", "Notch"):
                roots.append(v["name"])
    return {"pages": page_views, "sheets": sheet_views, "roots": roots, "routers": list(routes)}


def step_screens(ctx: Ctx) -> dict:
    tray = "sec-screens"
    ss = _screen_set(ctx)
    ops: list[dict] = []
    groups = []

    def vpiece(name, label=None, summary=""):
        v = ctx.sym(name)
        if not v:
            return None
        label = label or human(name)
        return ctx.piece(ctx.mint(label), label, tray, "screen", summary, [(v["path"], v["start"], v["end"])], {"flags": {"view": name}})

    main = []
    if "WorkspaceView" in ss["roots"]:
        p = vpiece("WorkspaceView", "Planner window", "The planner window: sidebar of sections, header, the current section, and the footer on Day and Week.")
        if p:
            main.append(p)
    for v in ss["pages"]:
        if v == "SettingsView":
            continue
        p = vpiece(v)
        if p:
            main.append(p)
    groups.append(("Main window", "The planner window and the section it shows.", main))

    settings = []
    sv = ctx.sym("SettingsView")
    if sv:
        settings.append(vpiece("SettingsView", "Settings frame", "Settings with its tab picker."))
        for t in _settings_tabs(ctx):
            if t["target"] and t["target"][0].isupper():
                p = vpiece(t["target"], f"Settings › {t['label']}")
            elif t["range"]:
                p = ctx.piece(ctx.mint(f"Settings {t['label']}"), f"Settings › {t['label']}", tray, "screen", f"The {t['label']} tab of Settings.", [(sv["path"], *t["range"])])
            else:
                p = None
            if p:
                settings.append(p)
    groups.append(("Settings", "Settings and its tabs.", [p for p in settings if p]))

    sheets = []
    for v in ss["sheets"]:
        p = vpiece(v)
        if p:
            sheets.append(p)
    groups.append(("Sheets", "Modal sheets over the main window.", sheets))

    notch = []
    if "Notch" in ss["roots"]:
        notch.append(vpiece("Notch", "Notch panel", "The panel at the top edge of the display: current block, hover detail and quick actions."))
    # glow at the edges: Aura
    aura = ctx.sym("AuraView") or ctx.sym("Aura")
    if aura:
        notch.append(ctx.piece(ctx.mint("Edge glow"), "Edge glow", tray, "screen", "The coloured band and wisps along the display edges that track the current block's deadline.", [(aura["path"], aura["start"], aura["end"])]))
    groups.append(("Notch", "What the user sees outside the planner window.", [p for p in notch if p]))

    total = sum(len(g[2]) for g in groups)
    if total > TRAY_LIMIT:
        ops = _split(ctx, tray, groups)
    else:
        ops = [p for g in groups for p in g[2]]
    pieces, trays = _summary_ops(ops)
    return _proposal(
        "screens",
        tray,
        f"Fill Screens with {len(pieces)} screens in {len(trays)} sub-trays ({', '.join(t['name'] for t in trays)})?",
        ops,
        shows="; ".join(f"{t['name']}: " + ", ".join(p["name"] for p in pieces if p["trayId"] == t["id"]) for t in trays),
        why="Screens are the views the routing switches and AppKit hosts show; each is one piece.",
    )


# ---- components ---------------------------------------------------------------


def step_components(ctx: Ctx) -> dict:
    tray = "sec-design-system"
    screen_views = set(_screen_set(ctx)["pages"]) | set(_screen_set(ctx)["sheets"]) | {"WorkspaceView", "Notch", "SettingsView", "SheetView"}
    # views already placed as screens
    for n in ctx.m.nodes.values():
        v = (n.get("flags") or {}).get("view")
        if v:
            screen_views.add(v)
    comps_file = [s for s in ctx.symbols if s["path"].endswith("Components.swift") and s["depth"] == 0]
    found = []
    foundations = []
    for s in comps_file:
        if s["isView"]:
            found.append(ctx.piece(ctx.mint(s["name"]), s["name"], tray, "component", "", [(s["path"], s["start"], s["end"])], {"flags": {"view": s["name"]}}))
        elif s["kind"] == "extension" and s["name"] == "Color":
            foundations.append(ctx.piece(ctx.mint("Colours"), "Colours", tray, "component", "The palette: background, rails, ink, accents and state colours.", [(s["path"], s["start"], s["end"])]))
        elif s["kind"] == "extension" and s["name"] == "View" and any(f["name"] == "Surface" for f in foundations):
            f = next(f for f in foundations if f["name"] == "Surface")
            f["anchors"].append(ctx.anchor(s["path"], s["start"], s["end"]))
            more = ctx.claims_in(s["path"], s["start"], s["end"])
            f["claims"] += [c["id"] for c in more]
            f["weight"] = max(1, len(f["claims"]))
        elif s["kind"] == "extension" and s["name"] == "View":
            foundations.append(ctx.piece(ctx.mint("Surface"), "Surface", tray, "component", "The shared surface modifier: inset, fill and corner radius.", [(s["path"], s["start"], s["end"])]))
        elif s["kind"] == "extension":
            foundations.append(ctx.piece(ctx.mint(f"{s['name']} tints"), f"{s['name']} tints", tray, "component", f"Colours that mark each {s['name']}.", [(s["path"], s["start"], s["end"])]))
        elif s["name"].endswith("Style"):
            foundations.append(ctx.piece(ctx.mint(s["name"]), s["name"], tray, "component", "Button styles: primary, soft, quiet, destructive.", [(s["path"], s["start"], s["end"])]))
        elif s["kind"] == "enum" and s["name"] == "DropZone":
            foundations.append(ctx.piece(ctx.mint("Drop zones"), "Drop zones", tray, "component", "Where a dragged card can land: any time, a day, an hour, the viewport.", [(s["path"], s["start"], s["end"])]))
    # private parts: views that are not screens and not in Components.swift, grouped by file
    by_file = defaultdict(list)
    for v in ctx.views():
        if v["name"] in screen_views or v["path"].endswith("Components.swift") or v["name"] in ("SheetView",):
            continue
        by_file[v["path"]].append(v)
    parts_groups = []
    for path, vs in sorted(by_file.items()):
        stem = Path(path).stem.replace("View", "").replace("Settings", " settings")
        name = {"DayView": "Day parts", "WeekView": "Week parts"}.get(Path(path).stem, f"{stem.strip()} parts")
        ps = [ctx.piece(ctx.mint(v["name"]), v["name"], tray, "component", "", [(v["path"], v["start"], v["end"])], {"flags": {"view": v["name"]}}) for v in vs]
        parts_groups.append((name, f"Components private to {Path(path).name}.", ps))
    groups = [("Foundations", "Colours, surfaces, button styles and drop zones.", foundations), ("Controls", "Shared controls every screen uses.", found)]
    # merge small part groups into one tray if they would leave tiny trays
    small = [g for g in parts_groups if len(g[2]) < 2]
    big = [g for g in parts_groups if len(g[2]) >= 2]
    if small:
        big.append(("Other parts", "Single components private to one screen.", [p for g in small for p in g[2]]))
    ops = _split(ctx, tray, groups)
    parts_tray = ctx.mint("design-system screen parts")
    ops.append({"op": "tray.add", "id": parts_tray, "name": "Screen parts", "parentId": tray, "kind": "subtray", "summary": "Components private to one screen, grouped by the screen's file."})
    ops += _split(ctx, parts_tray, big)
    pieces, trays = _summary_ops(ops)
    return _proposal(
        "components",
        tray,
        f"Fill Design system with {len(pieces)} components: foundations, {len(found)} shared controls, and screen parts in {len(big)} groups?",
        ops,
        shows="; ".join(f"{t['name']}: " + ", ".join(p["name"] for p in pieces if p["trayId"] == t["id"]) for t in trays if any(p["trayId"] == t["id"] for p in pieces)),
        why="Components.swift is a ready design-system layer; every other view struct is a part of the screen that contains it.",
    )


# ---- flows --------------------------------------------------------------------

FLOWS_PROMPT = """Write the flows of this product as JSON to .jigsaw/flows.json.

A flow is an ordered path through screens toward one outcome. Read the README's
usage section and the acceptance scenarios in the intent documents, and match
each step to the screen it happens on. Use only these screen ids:

{screens}

Answer shape (a JSON list, 6–10 flows):
[{{"name": "Plan a day", "summary": "one sentence", "steps": [{{"screen": "<screen id>", "action": "what the user does"}}], "evidence": ["doc:README.md:5-12"]}}]
"""


def step_flows(ctx: Ctx) -> dict:
    tray = "sec-flows"
    answer = ctx.jig / "flows.json"
    screens = {nid: n for nid, n in ctx.m.nodes.items() if n.get("kind") == "screen" and n["type"] == "piece"}
    if not answer.exists():
        prompt = ctx.jig / "flows-prompt.md"
        prompt.write_text(FLOWS_PROMPT.format(screens="\n".join(f"- {nid}: {n['name']}" for nid, n in screens.items())))
        return {"needsAnswer": str(answer), "prompt": str(prompt), "text": f"Flows need judgment: read {prompt} and write {answer}, then run this step again."}
    flows = json.loads(answer.read_text())
    ops = []
    for f in flows:
        steps = [s for s in f.get("steps", []) if ctx.m.exists(s.get("screen", ""))]
        anchors = []
        for s in steps:
            n = ctx.m.get(s["screen"])
            for a in n.get("anchors", [])[:1]:
                path, rng = a.rsplit(":", 1)
                st, en = rng.split("-")
                anchors.append((path, int(st), int(en)))
        nid = ctx.mint(f["name"])
        text_steps = "\n".join(f"{i}. **{ctx.m.get(s['screen'])['name']}**: {s['action']}" for i, s in enumerate(steps, 1))
        ops.append(
            {
                "op": "piece.add",
                "id": nid,
                "name": f["name"],
                "trayId": tray,
                "kind": "flow",
                "summary": f.get("summary", ""),
                "claims": [],
                "anchors": [],
                "intent": f.get("evidence", []),
                "weight": max(2, len(steps)),
                "status": "clear" if f.get("evidence") else "sky",
                "flags": {"steps": steps, "stepsText": text_steps},
            }
        )
        for s in steps:
            ops.append({"op": "link.add", "from": nid, "to": ctx.m.resolve(s["screen"]), "kind": "passes-through"})
    # de-duplicate links
    seen, uniq = set(), []
    for o in ops:
        k = json.dumps(o, sort_keys=True)
        if k not in seen:
            seen.add(k)
            uniq.append(o)
    pieces = [o for o in uniq if o["op"] == "piece.add"]
    return _proposal(
        "flows",
        tray,
        f"Fill Flows with {len(pieces)} flows matched to the screens they pass through?",
        uniq,
        shows=", ".join(p["name"] for p in pieces),
        why="Flows come from the README's usage steps and the acceptance scenarios; they are the weakest level and worth a look.",
        stakes="Medium: flows are inferred from prose and may need correction.",
        evidence=[e for p in pieces for e in p["intent"]][:10],
    )


# ---- logic and services ------------------------------------------------------------


def _type_pieces(ctx: Ctx, files: list[str], tray: str, kind: str, min_lines: int = 40) -> list[tuple[str, list[dict]]]:
    """One piece per sizeable top-level type; small types of a file share one piece.
    An extension joins the piece of the type it extends, wherever that type is defined."""
    groups = []
    defined = {s["name"] for s in ctx.symbols if s["depth"] == 0 and s["kind"] != "extension" and s["path"] in files}
    ext_of = defaultdict(list)
    home = {s["name"]: s["path"] for s in ctx.symbols if s["depth"] == 0 and s["kind"] != "extension"}
    for s in ctx.symbols:
        if s["depth"] == 0 and s["kind"] == "extension" and s["name"] in defined and s["path"] in files:
            # a large extension in another file is behaviour of its own: it stays a piece
            if home.get(s["name"]) != s["path"] and (s["end"] - s["start"] + 1) >= min_lines:
                s["_own"] = True
                continue
            ext_of[s["name"]].append(s)
    for path in files:
        syms = [s for s in ctx.symbols if s["path"] == path and s["depth"] == 0 and (s.get("_own") or not (s["kind"] == "extension" and s["name"] in defined))]
        big = [s for s in syms if (s["end"] - s["start"] + 1) >= min_lines]
        small = [s for s in syms if s not in big]
        ps = []
        # extensions of a big type join it
        names = {s["name"] for s in big if s["kind"] != "extension"}
        for s in big:
            if s["kind"] == "extension" and s["name"] in names and not s.get("_own"):
                continue
            anchors = [(s["path"], s["start"], s["end"])]
            anchors += [(e["path"], e["start"], e["end"]) for e in ext_of.get(s["name"], [])]
            label = s["name"] if s["kind"] != "extension" else f"{Path(s['path']).stem} ({s['name']})"
            fl = {"type": s["name"]} if s["kind"] != "extension" else {"extends": s["name"]}
            ps.append(ctx.piece(ctx.mint(label), label, tray, kind, "", anchors, {"flags": fl}))
        rest = [s for s in small if not (s["kind"] == "extension" and s["name"] in names)]
        if rest:
            stem = Path(path).stem
            label = f"{stem} types" if big else stem
            ps.append(ctx.piece(ctx.mint(label), label, tray, kind, "Smaller types: " + ", ".join(sorted({s["name"] for s in rest}))[:200] + ".", [(s["path"], s["start"], s["end"]) for s in rest], {"flags": {"types": sorted({s["name"] for s in rest})}}))
        groups.append((path, ps))
    return groups


def _groupings(ctx: Ctx, key: str) -> dict | None:
    p = ctx.jig / "groupings.json"
    if p.exists():
        return json.loads(p.read_text()).get(key)
    return None


def _apply_groupings(ctx, tray, file_groups, key, default_names):
    g = _groupings(ctx, key)
    pieces_by_file = {f: ps for f, ps in file_groups}
    groups = []
    if g:
        used = set()
        for name, spec in g.items():
            ps = [p for f in spec.get("files", []) for p in pieces_by_file.get(f, [])]
            used.update(spec.get("files", []))
            groups.append((name, spec.get("summary", ""), ps))
        rest = [p for f, ps in file_groups if f not in used for p in ps]
        if rest:
            groups.append(("Other", "", rest))
    else:
        for f, ps in file_groups:
            groups.append((default_names.get(f, f), "", ps))
    return groups


def step_logic(ctx: Ctx) -> dict:
    tray = "sec-logic"
    core = sorted({s["path"] for s in ctx.symbols if "/Core/" in s["path"]})
    shell = sorted({s["path"] for s in ctx.symbols if s["path"].count("/") == 1 and s["path"].startswith("Cue/")} | {s["path"] for s in ctx.symbols if s["path"].startswith("Scripts/")})
    # the notch panel's drawing (Aura) was placed as a screen already; skip anything placed
    placed = set()
    for n in ctx.m.nodes.values():
        for a in n.get("anchors", []):
            placed.add(a.rsplit(":", 1)[0] + ":" + a.rsplit(":", 1)[1])
    scripts = [f for f in shell if f.startswith("Scripts/")]
    shell = [f for f in shell if f not in scripts]
    fg = _type_pieces(ctx, core, tray, "logic", 60)
    sg = _type_pieces(ctx, shell, tray, "logic", 60)
    if scripts:
        lines = {f: len(ctx.source(f)) for f in scripts}
        sg.append(("scripts", [ctx.piece(ctx.mint("Build scripts"), "Build scripts", tray, "logic", "Scripts that build the app icon and package the app.", [(f, 1, n) for f, n in lines.items()])]))
    fg = [(f, [p for p in ps if not set(p["anchors"]) <= placed]) for f, ps in fg]
    sg = [(f, [p for p in ps if not set(p["anchors"]) <= placed]) for f, ps in sg]
    groups = _apply_groupings(ctx, tray, [(f, ps) for f, ps in fg], "logic", {})
    shell_pieces = [p for f, ps in sg for p in ps]
    if shell_pieces:
        groups.append(("App shell", "Process entry, windows, panels, menu bar and self-checks.", shell_pieces))
    groups = [(n, s, ps) for n, s, ps in groups if ps]
    ops = _split(ctx, tray, groups)
    pieces, trays = _summary_ops(ops)
    return _proposal(
        "logic",
        tray,
        f"Fill Logic with {len(pieces)} pieces in {len(trays)} sub-trays ({', '.join(t['name'] for t in trays)})?",
        ops,
        shows="; ".join(f"{t['name']}: " + ", ".join(p["name"] for p in pieces if p["trayId"] == t["id"]) for t in trays),
        why="Logic pieces are the sizeable types under Core and the app shell, clustered by file.",
        stakes="Medium: clustering is the least certain grouping after flows.",
    )


def step_services(ctx: Ctx) -> dict:
    tray = "sec-services"
    files = sorted({s["path"] for s in ctx.symbols if "/Services/" in s["path"]})
    file_groups = []
    for f in files:
        syms = [s for s in ctx.symbols if s["path"] == f and s["depth"] == 0]
        if not syms:
            continue
        stem = Path(f).stem
        label = re.sub(r"([a-z])([A-Z])", r"\1 \2", stem).replace("A P I", "API")
        p = ctx.piece(ctx.mint(label), label, tray, "service", "Types: " + ", ".join(sorted({s["name"] for s in syms}))[:200] + ".", [(f, 1, len(ctx.source(f)))], {"flags": {"file": f}})
        file_groups.append((f, [p]))
    groups = _apply_groupings(ctx, tray, file_groups, "services", {})
    if len(file_groups) > TRAY_LIMIT and not _groupings(ctx, "services"):
        # no names from the agent: one flat tray, flagged for a split
        ops = [p for _, ps in file_groups for p in ps]
    else:
        ops = _split(ctx, tray, groups)
    pieces, trays = _summary_ops(ops)
    return _proposal(
        "services",
        tray,
        f"Fill Services with {len(pieces)} services" + (f" in {len(trays)} sub-trays ({', '.join(t['name'] for t in trays)})?" if trays else "?"),
        ops,
        shows=", ".join(p["name"] for p in pieces),
        why="One service per file under Services; each is a host the spec calls out to.",
    )


# ---- links -------------------------------------------------------------------------


def step_links(ctx: Ctx) -> dict:
    """Containment and call links (plan 3.2: view-contains-view and view-calls-logic only)."""
    view_piece = {}
    type_piece = {}
    for nid, n in ctx.m.nodes.items():
        fl = n.get("flags") or {}
        if fl.get("view"):
            view_piece[fl["view"]] = nid
        if fl.get("type"):
            type_piece[fl["type"]] = nid
        for t in fl.get("types", []) or []:
            type_piece.setdefault(t, nid)
    # services: map their type names
    for nid, n in ctx.m.nodes.items():
        if n.get("kind") == "service":
            for a in n.get("anchors", []):
                path = a.rsplit(":", 1)[0]
                for s in ctx.symbols:
                    if s["path"] == path and s["depth"] == 0:
                        type_piece.setdefault(s["name"], nid)
    ops = []
    vs = {v["name"]: v for v in ctx.views()}
    for vname, nid in view_piece.items():
        v = vs.get(vname)
        if not v:
            continue
        for ref in v["refs"]:
            if ref in view_piece and view_piece[ref] != nid:
                ops.append({"op": "link.add", "from": nid, "to": view_piece[ref], "kind": "contains"})
            elif ref in type_piece and type_piece[ref] != nid:
                ops.append({"op": "link.add", "from": nid, "to": type_piece[ref], "kind": "calls"})
    # navigation pieces route to the screens their cases name
    for nid, n in ctx.m.nodes.items():
        if n.get("kind") != "navigation":
            continue
        for a in n.get("anchors", []):
            path, rng = a.rsplit(":", 1)
            st, en = map(int, rng.split("-"))
            body = "\n".join(ctx.source(path)[st - 1 : en])
            for view in re.findall(r"case\s+[^:\n]+:\s*([A-Z]\w+)\(", body):
                if view in view_piece:
                    ops.append({"op": "link.add", "from": nid, "to": view_piece[view], "kind": "navigates-to"})
    # logic calls logic
    for s in ctx.symbols:
        if s["depth"] != 0 or s["name"] not in type_piece or s["isView"]:
            continue
        src_piece = type_piece[s["name"]]
        for ref in s["refs"]:
            if ref in type_piece and type_piece[ref] != src_piece and ctx.m.get(type_piece[ref]).get("kind") in ("logic", "service"):
                ops.append({"op": "link.add", "from": src_piece, "to": type_piece[ref], "kind": "calls"})
    seen, uniq = set(), []
    for o in ops:
        k = (o.get("from"), o.get("to"), o.get("kind"), o.get("id"))
        if k not in seen:
            seen.add(k)
            uniq.append(o)
    # claims no piece owns go to the piece whose anchor in the same file is nearest
    owned = {cid for n in ctx.m.nodes.values() for cid in n.get("claims", [])}
    spans = []
    for nid, n in ctx.m.nodes.items():
        for a in n.get("anchors", []):
            path, rng = a.rsplit(":", 1)
            st, en = map(int, rng.split("-"))
            spans.append((path, st, en, nid))
    extra = defaultdict(list)
    for c in ctx.claims:
        if c["id"] in owned:
            continue
        cands = [(min(abs(c["start"] - en), abs(st - c["end"])) if not (st <= c["start"] <= en) else 0, nid) for path, st, en, nid in spans if path == c["path"]]
        if cands:
            extra[min(cands)[1]].append(c["id"])
    for nid, cids in extra.items():
        n = ctx.m.get(nid)
        allc = list(n.get("claims", [])) + cids
        uniq.append({"op": "node.update", "id": nid, "claims": allc, "weight": max(1, len(allc))})
    existing = {(l["from"], l["to"], l["kind"]) for l in ctx.m.links}
    uniq = [o for o in uniq if o["op"] != "link.add" or (o["from"], o["to"], o["kind"]) not in existing]
    kinds = defaultdict(int)
    for o in uniq:
        kinds[o.get("kind", "claim sweeps")] += 1
    return _proposal(
        "links",
        "root",
        "Add links: " + ", ".join(f"{v} {k}" for k, v in kinds.items()) + "?",
        uniq,
        shows="Which view contains which, which screen calls which logic, and where each navigation case leads.",
        why="Links are computed from the code, never maintained by hand; they drive the shared-layer check and impact lists.",
        kind="links",
    )


# --------------------------------------------------------------------------
# claim assignment: which claims belong to no piece
# --------------------------------------------------------------------------


def unsorted_claims(store: Store) -> list[dict]:
    m = store.replay()
    owned = set()
    for n in m.nodes.values():
        owned.update(n.get("claims", []))
    return [c for c in pr.claims(store) if c["id"] not in owned]


# --------------------------------------------------------------------------
# entry
# --------------------------------------------------------------------------

STEP_FNS = {
    "charter": step_charter,
    "trays": step_trays,
    "navigation": step_navigation,
    "screens": step_screens,
    "components": step_components,
    "flows": step_flows,
    "logic": step_logic,
    "services": step_services,
    "links": step_links,
}

DONE_CHECK = {
    "charter": lambda c: bool(c.m.charter),
    "trays": lambda c: all(c.m.exists(t[0]) for t in TOP_TRAYS),
    "navigation": lambda c: c.m.exists("sec-navigation") and bool(c.m.get("sec-navigation")["children"]),
    "screens": lambda c: c.m.exists("sec-screens") and bool(c.m.get("sec-screens")["children"]),
    "components": lambda c: c.m.exists("sec-design-system") and bool(c.m.get("sec-design-system")["children"]),
    "flows": lambda c: c.m.exists("sec-flows") and bool(c.m.get("sec-flows")["children"]),
    "logic": lambda c: c.m.exists("sec-logic") and bool(c.m.get("sec-logic")["children"]),
    "services": lambda c: c.m.exists("sec-services") and bool(c.m.get("sec-services")["children"]),
    "links": lambda c: any(l["kind"] in ("contains", "calls") for l in c.m.links),
}


def propose(store: Store, step: str) -> dict:
    ctx = Ctx(store)
    if step in ("next", "all"):
        for st in STEPS:
            if DONE_CHECK[st](ctx):
                continue
            if ctx.open_step(st):
                return {"step": st, "text": f"step {st} is waiting for a ruling in the inbox"}
            step = st
            break
        else:
            return {"step": None, "text": "every tree step is done"}
    if ctx.open_step(step):
        raise StoreError(f"step {step} already has an open proposal")
    prop = STEP_FNS[step](ctx)
    if prop.get("needsAnswer"):
        return {"step": step, **prop}
    if not any(o["ops"] for o in prop["options"]):
        return {"step": step, "text": f"step {step}: nothing to propose"}
    p = store.propose(prop)
    store.materialize()
    n_ops = len(p["options"][0]["ops"])
    return {"step": step, "id": p["id"], "ops": n_ops, "text": f"proposed {p['id']} ({step}, {n_ops} ops): {p['prompt']}"}
