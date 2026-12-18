# Notch demo implementation plan

> Source: https://claude.ai/artifact/M3L19KRsgSZvZmsq1tZsfD (Claude Doc, saved 2026-12-18)

2026-12-18 · @Daren

## 1 The demo

The first demo shows one real project, Notch, becoming a navigable spec tree, and then shows that tree absorbing a pull request. It takes about five minutes to watch and has four acts.

1. **Point at the repo.** The viewer opens the Notch repository in Claude Code and runs /jigsaw. The conversation is on the left. A pane opens on the right with an empty puzzle.
2. **The tree comes together.** The agent reads the code and proposes an outline: navigation, then flows, then screens, then components, plus the logic underneath. The viewer approves a handful of decisions and watches the tree and the board fill level by level.
3. **Open a piece.** Selecting a component shows its spec text, the code it came from, and its test: an HTML reproduction, opened as an artefact, to compare with a capture of the real UI. Approving the reproduction confirms the test.
4. **Push a pull request.** A PR lands on Notch. Its walkthrough and the prompts behind it arrive as evidence. The agent turns the change into amendment decisions: new pieces enter at the first gate, changed pieces reopen. The viewer approves, and the tree and board grow.

The point the demo must land is the last act: the spec is not a document written once, and a change to the code has a defined path into it.

### 1.1 Emphasis

The board is a status map, not a game. Pieces appear and settle without flourish. The tree and the piece detail carry the demo; the board gives the at-a-glance view of what is specified, what is drafted and what is new.

## 2 Notch as input

[Notch](https://github.com/darenhua/notch) contains Cue, a native macOS planning app written in SwiftUI. That one fact shapes the plan: the UI is not web code, so HTML reproductions are redrawings, not extractions. The repository was read from a clone on 18 December 2026.

| Fact | Value | Consequence for the demo |
|---|---|---|
| Platform | macOS 14+, SwiftUI and AppKit, Xcode project | Reference captures need a Mac; the code index must parse Swift |
| Size | 61 files; about 9,500 lines of Swift in 39 source files | Small enough to pour completely in minutes |
| UI surface | About 48 view structs in `Cue/Views/` plus the notch panel and menu bar dropdown | A UI tree of roughly 60–80 pieces |
| Navigation | Top-level sections Projects, Day, Week; Settings with four tabs; nine sheet kinds in one `Sheet` enum | Navigation can be read from two enums, a strong anchor to start from |
| Shared components | `Tap`, `Caption`, `Tag`, `Note`, `Rule`, `FormRow`, `Empty`, `CueMark` in `Components.swift` | A ready design-system layer |
| Logic | `Cue/Core/` (domain, planner, planning, timeline, reconciliation, reflection, projects) and `Cue/Services/` (sync, OAuth, calendar, Linear, Todoist, storage, assistant) | Behaviour pieces sit under the UI pieces that call them |
| Existing intent | `spec.md` (product spec), `spec-chat.md` (assistant contract), `Specs/Projects/` (two documents, about 1,460 lines), and a detailed README | These stand in for the rant chat |
| History | 4 commits, all dated 13 December 2026 | Blame gives almost no line-to-prompt signal |
| Build sessions | None in the repository | Intent for existing code comes from the spec documents only |
| Checks | `Scripts/check.sh` builds and runs the app with `--check` against a mock host | A real behavioural check exists to reuse later |

Two inputs the full spec assumes are missing here: the rant chat and the Claude Code sessions. If local session files from building Cue exist on the author’s machine, they can be added as evidence; the demo must not depend on them.

## 3 Scope

The demo implements a thin vertical slice of the *Spec jigsaw specification* and amends it in one place: UI is now inside the spec. Clause references below are to that document.

### 3.1 Amendment to the spec

Clause 1.4 lists screens as outside the spec. For this demo, and likely for good, UI gets its own branch of the tree with its own kind of test (section 4 of this plan). What stays outside is the rendering technology: the spec says what a screen contains and does, not that it is SwiftUI. This should be recorded as a Charter change in the spec once the demo confirms the model works.

### 3.2 In, reduced, out

| Spec area | Demo treatment |
|---|---|
| Spec store, IDs, decision log (1.5, 2.1, 9.6) | In, complete. Everything else depends on it |
| Chunking with full line coverage (4.1) | In, for Swift |
| Claims per chunk, span check (4.3, 4.4) | In. Sampled judge left out |
| Two scores (4.5) | Reduced: one generative call per claim returns both; no separate scoring service |
| Line-to-prompt join (4.2) | Out for existing code (4 commits, no sessions). In for the pull request in act 4 |
| Rant pass (4.6) | Reduced: run over `spec.md`, `spec-chat.md` and `Specs/Projects/` |
| Reduce to pieces (5.1) | Reduced: UI pieces come from view structs directly; logic pieces from one clustering pass |
| Trays (6.3) | In. The top levels are fixed by the UI model |
| Charter and day-one docs (6.1, 6.2) | Reduced: Charter drafted from `spec.md` in one decision |
| Six gates (7.2) | Reduced to three visible states: drafted, specified, verified |
| Sky redesign, reviewer pass (7.4, 7.5) | Out |
| Second implementation (gate 6) | Out. The HTML reproduction is the only second artefact |
| Dependency graph (8) | Reduced: view-contains-view and view-calls-logic edges only |
| Inbox (9) | In, as native questions in the Claude Code conversation, with the log. Ranking by tree order only |
| Board (10) | Reduced: treemap regions with three states. No painted image, no tab geometry |
| Memory service, enforcement layer | Out. Evidence is local files |
| Amendment from a pull request | In. This is new work not yet in the spec (section 6) |

### 3.3 Three states in place of six gates

| Demo state | Meaning | Spec gates covered |
|---|---|---|
| Drafted | Piece exists with claims and code anchors | 1–3 |
| Specified | Section text approved | 4 |
| Verified | Its test is confirmed: for UI, the reproduction is approved | 5 |

## 4 UI spec model

A UI spec is a four-level tree, navigation → flows → screens → components, and a UI piece’s test is an HTML reproduction that a person approves by looking at it.

### 4.1 Levels

| Level | What a piece states | Found in Notch from | Example |
|---|---|---|---|
| Navigation | The places a user can be and how they move between them | The section enum, the `Sheet` enum, Settings tabs, notch and menu bar entry points | Projects, Day, Week; Settings › Connections |
| Flow | An ordered path through screens toward one outcome | README “Use Cue” steps and `spec.md` scenarios, matched to the views they pass through | Plan a day: Day → add block → Review → Confirm |
| Screen | One view a user sees: its regions, states and the actions available | Top-level view structs and sheet views | `DayView`, `BlockEditor`, `Welcome` |
| Component | A reusable element: its variants, states and inputs | `Components.swift` and private view structs | `Tap`, `Tag`, `BlockCard` |

A component used by several screens is defined once in a shared design-system tray and linked from each screen, the same rule as the spec’s shared layer.

### 4.2 What a UI piece holds

- **Spec text:** purpose, regions or parts, states (empty, loading, filled, error, disabled), variants, inputs, actions and where each action leads.
- **Code anchors:** the view struct’s line range in the pinned commit.
- **Links:** child components it contains, logic pieces it calls, and for a screen, the flows that pass through it.
- **Test:** one HTML reproduction per state worth showing, plus a reference capture of the real UI where one exists.

### 4.3 Reproduction as test

1. The agent reads the piece’s spec text and its Swift source and produces a self-contained HTML reproduction with realistic sample data.
2. The Spec tab shows the reference capture and a link that opens the reproduction.
3. The viewer rules: **matches**, **spec is wrong** (edit the text and regenerate), or **reproduction is wrong** (regenerate).
4. “Matches” confirms the test and moves the piece to Verified.

The reproduction is written from the spec text first and checked against the source second. If it can only be made faithful by reading the source, the spec text is incomplete, and that gap is the finding.

### 4.4 Claude Design

Reproductions are produced as Claude Design artefacts, and Notch’s shared components become a design system that every screen reproduction draws on.

- **Design system first.** Colours, type, spacing and the eight shared components are extracted from `Components.swift` into one design system. This is the first UI tray to reach Verified.
- **Screens compose it.** Each screen reproduction uses the design system’s components, so approving `Tap` once carries into every screen.
- **Editable by hand.** A viewer can adjust a reproduction directly. A hand edit raises a decision: update the spec text to match, or discard the edit.

Because the demo runs as a mod inside a Claude Code session signed in to claude.ai, the agent can create these artefacts directly: `/design` drafts a canvas, and each reproduction is an artefact with its own link. The Spec tab links to it. If artefacts are unavailable in the session, the agent writes the same HTML to a file in the spec store and the link opens that file.

### 4.5 Reference captures

SwiftUI previews or a scripted run of the app produce one image per screen state. `Cue/Preview.swift` and the `--check` mode are the starting points. For the demo, captures of ten to fifteen screens taken by hand are sufficient.

### 4.6 Limits

A reproduction verifies appearance and structure. It does not verify behaviour such as drag and drop, timing or sync. Those belong to logic pieces and to conventional tests, which are out of scope for this demo.

## 5 Building the tree from Notch

The tree is built in six steps, each ending in one or a few decisions. The order follows the jigsaw sequence from the spec: lay everything out, fix the frame, sort, then assemble from the clearest parts.

1. **Pour.** Chunk every Swift file with full line coverage (spec 4.1). Generate claims per chunk with code anchors and run the span check. Expected volume: about 300–500 chunks.
2. **Read intent.** Extract wanted claims from `spec.md`, `spec-chat.md`, `Specs/Projects/` and the README. Match each to code claims. Unmatched wanted claims become proposal pieces; code claims with no match are marked unclaimed.
3. **Frame.** Draft a Charter from `spec.md` sections 1–4. One decision.
4. **Top trays.** Propose the fixed top level: Navigation, Flows, Screens, Design system, Logic, Services. One decision.
5. **Fill UI trays.** Navigation from the two enums. Screens and components from view structs, one piece each, with containment links from which view instantiates which. Flows from documented scenarios. One decision per tray, with sub-trays where a tray exceeds about seven children.
6. **Fill logic trays.** Cluster the remaining claims from `Core/` and `Services/` into pieces. Link each screen to the logic it calls. One decision per tray.

After step 6 every piece is Drafted. The agent then writes section text tray by tray, design system first, and the viewer approves to reach Specified. Reproductions follow for UI pieces.

### 5.1 Expected tree

| Tray | Approximate pieces | Source of confidence |
|---|---|---|
| Navigation | 4–6 | Enums; high |
| Flows | 6–10 | README and `spec.md`; medium |
| Screens | 20–25 | View structs; high |
| Design system | 10–15 | `Components.swift`; high |
| Logic | 15–25 | Clustering; medium |
| Services | 10–12 | One per file; high |

The total of roughly 65–95 pieces is within the range the spec targets, and three levels deep at most.

### 5.2 Decisions the viewer makes

The demo should need about 15–20 approvals to reach a full Drafted tree, then one per tray for section text, then one per reproduction shown. For a five-minute recording, the tree build is pre-run to a checkpoint and the viewer makes the last few decisions of each kind live.

## 6 Amendment flow

A pull request to Notch becomes a set of amendment decisions, and each approved decision changes the tree through the same states as any other piece. This flow is new: the spec’s re-pour clause (4.7) covers changed chunks but not where the intent behind a change comes from.

### 6.1 Steps

1. **Detect.** The /jigsaw pr command, given a PR number, starts the flow. At session start the mod can list PRs not yet processed.
2. **Fetch the change.** The diff against the pinned commit, the PR title and description.
3. **Fetch the intent.** The PR’s [Whiteboard](https://whiteboard.build/) walkthrough and the agent sessions behind its commits, pulled with `wb trace pull`. Each walkthrough statement about a requirement already links to the prompt it came from. This is the line-to-prompt join the existing code lacks.
4. **Re-chunk.** Chunk the changed files. Match new chunks to old by symbol path and content hash. Each chunk is unchanged, modified or new.
5. **Map to pieces.** A modified chunk points at the piece that owns it. A new chunk with a view struct becomes a new UI piece. Other new chunks are assigned to an existing piece or proposed as a new one.
6. **Draft amendments.** For each affected piece the agent writes the proposed change to its spec text, with the diff range as code anchor and the Whiteboard prompt excerpt as intent anchor.
7. **Queue decisions.** One card per affected piece, most-depended-on first.
8. **Apply.** On approval the tree updates, the board changes, and for UI pieces the reproduction is regenerated and queued for its own approval.

### 6.2 Amendment kinds

| Kind | Trigger | Effect on approval |
|---|---|---|
| New piece | New view struct or new cluster of logic | Enters as Drafted in the proposed tray; a new region appears on the board |
| Changed piece | Modified chunk owned by a Specified or Verified piece | Piece drops to Drafted with the old text kept; its reproduction is marked stale |
| Removed piece | Owning chunks deleted | Piece is retired; its ID stays as an alias |
| Navigation change | Enum case added or removed | Navigation piece amended; affected flows flagged |
| No spec impact | Refactor with unchanged claims | Anchors updated silently; listed in a batch card |

### 6.3 Intended or not

Because the PR carries its prompts, each amendment card can show the request that produced the change. A changed behaviour with no supporting prompt is flagged as unrequested and cannot be batch-approved.

### 6.4 The demo PR

The PR used in the recording should be prepared in advance and touch three things: add one new screen or sheet, change one shared component, and add one navigation entry. That produces one of each of the first four amendment kinds and visibly grows the board. It should be made with Claude Code with Whiteboard’s hooks installed, so the trace exists.

### 6.5 Without Whiteboard

Whiteboard documents a command-line tool and no HTTP interface, and its terms for reusing traces have not been checked. If it cannot be used, the same flow runs on the PR diff, the PR description and local Claude Code session files, with a plainer evidence panel.

## 7 Mod architecture

The demo is a Claude Code mod plus a spec store in a git repository. Claude Code itself is the agent and the chat. The mod adds a pane on the right holding the puzzle and the spec viewer, and decisions are asked as native questions in the conversation. Nothing is built that Claude Code already provides.

| Part | Responsibility | Built with |
|---|---|---|
| Spec store | Pieces, trays, links, tests, `decisions.jsonl`, evidence files, captures, `tree.json` | A git repository of markdown, JSON and HTML files |
| `spec` command-line tool | The only writer: `spec decide`, `spec tree`, `spec show <id>` | A small script in the plugin |
| Pipeline | Chunk, claim, match intent, propose trays, re-chunk a diff | Scripts the agent runs; tree-sitter for Swift |
| Agent and chat | Explains, drafts spec text and reproductions, proposes decisions | The Claude Code session, guided by a skill shipped in the plugin |
| Decisions | One question per decision, with options and evidence | Claude Code’s own question prompt, which a mod can restyle |
| Write guard | Blocks any direct edit under `spec/`; only `spec decide` may write | A tool-call hook in the plugin |
| Pane, Puzzle tab | The whole tree as a puzzle, three states | Mod pane: `Svg` with a `Client` region for pointer input; a `Button` grid as fallback |
| Pane, Spec tab | The selected piece’s or tray’s section | Mod pane: `Markdown`, `Button`, `Link`, `Image` |
| Commands | `/jigsaw` opens the pane; `/jigsaw build` runs the pipeline; `/jigsaw pr <n>` starts an amendment | Mod slash commands |
| Reproductions | The test for each UI piece | Claude Design artefacts, or HTML files in the store |
| Full spec document | The whole spec for reading and commenting | A Claude Doc written through the Claude Docs connector, generated from the store |

### 7.1 Layout

The left side is the Claude Code conversation: chat and decisions together, in the order they happen. The right side is the mod’s pane with two tabs, Puzzle and Spec. A pane docks beside the conversation when the window is at least 800 pixels wide and otherwise draws above the prompt, so the demo is run in a wide window.

This replaces the earlier layout of three tabs on the left and the puzzle alone on the right. A mod cannot add tabs to the conversation side.

### 7.2 Puzzle tab

Trays are regions and pieces are shapes inside them, sized by weight, in one of three states: drafted is an outline, specified is filled, verified is filled with a mark. A piece added by a pull request is highlighted until it is opened.

| Action | Result |
|---|---|
| Hover a piece | A detail line under the puzzle: name, clause number, state, tray name, one-line summary |
| Click a piece | The pane switches to the Spec tab showing that piece |
| Click the tray name in the detail line, or a tray’s label | The Spec tab shows the tray’s section, the higher-level concept |
| Click a tray region’s border | The puzzle zooms to that tray; a back button returns |

Hover depends on the `Client` region reporting pointer movement in the Desktop app, which is spike M1. If it does not, the detail line follows the selected piece and a second press opens it.

The fallback drawing, which also serves the terminal, is a grid of buttons grouped under tray headings and coloured by state.

### 7.3 Spec tab

The Spec tab shows one section at a time, not one long scrolling document, because scrolling a pane to an anchor is not a documented capability.

- A breadcrumb of buttons from the root to the current section. Pressing one shows that tray.
- The section’s text, rendered as markdown.
- For a tray: its children as buttons with their states.
- For a UI piece: the reference capture, and a link that opens its reproduction.
- Previous and next buttons in clause order.
- A link to the full spec as a Claude Doc.

When the agent asks a question about a piece, the mod selects that piece in the pane, so the viewer sees what the decision is about.

### 7.4 Decisions and the write rule

1. The agent proposes a change by asking a question: the prompt, the options with the recommended one first, and the evidence.
2. The viewer answers in the conversation with one keypress.
3. The agent runs `spec decide` with the decision and the answer.
4. The tool appends to `decisions.jsonl`, updates the store, rewrites `tree.json` and commits.
5. The mod sees `tree.json` change and redraws the pane.

The write guard makes step 3 the only path. If the agent tries to edit a file under `spec/` directly, the hook refuses the tool call. The spec’s authority rule (1.5) is then enforced by the plugin, not by instruction.

### 7.5 State

The store holds everything durable. The mod keeps only view state between sessions: the selected piece, the open tab, and which pull requests have been processed.

### 7.6 Where it runs

| Surface | Puzzle | Spec tab | Decisions | Artefacts and Claude Docs |
|---|---|---|---|---|
| Desktop app, Code tab | Drawn puzzle with pointer input | Yes | Yes | Yes, when signed in to claude.ai |
| Terminal | Button grid | Yes | Yes | Yes, when signed in; links open in the browser |
| VS Code extension | Drawn puzzle without `Client`; buttons have no hotkeys | Yes | Yes | Yes, when signed in |

The demo targets the Desktop app. A session using an API key works for everything except artefacts and Claude Docs.

### 7.7 Swift parsing

The spec binds the code index to kit, whose Swift support was not checked in the research. The demo uses tree-sitter’s Swift grammar directly for symbol spans, which is all the chunker needs. View containment is found by matching view struct names inside other views’ bodies.

## 8 Build order

Each step ends with something that can be shown. Steps 1–4 produce a real tree for Notch with no interface. Steps 5–7 are the mod. Steps 8–9 add reproductions and the pull request. The mod is written inside Claude Code, where it can be loaded and tried, by asking Claude Code for it.

1. **Spec store and `spec` tool.** File layout, record schemas, ID minting, `decisions.jsonl`, `tree.json`, and the `decide`, `tree` and `show` commands. *Exit:* a hand-written decision applied with `spec decide` changes the store and prints in the tree.
2. **Swift chunker.** tree-sitter spans, nesting, gap filling, coverage assertion. *Exit:* all 39 Swift files chunk with every line covered exactly once.
3. **Claims and intent.** Claims per chunk with span check; wanted claims from the four intent documents; matching. *Exit:* a file of claims, each with a code anchor, and a list of unclaimed and unbuilt items.
4. **Tree proposal.** Navigation from enums, screens and components from view structs, flows from scenarios, logic by clustering, containment and call links. *Exit:* a Drafted tree of 65–95 pieces in `tree.json`, reviewed by hand for sense.
5. **Mod skeleton.** Plugin manifest, `/jigsaw`, a pane with Puzzle and Spec tabs, the button-grid puzzle read from `tree.json`, the Spec tab showing one section with breadcrumb. *Exit:* loaded with `claude --plugin-dir`, pressing a piece shows its section and pressing its tray shows the tray.
6. **Decision loop.** The skill that tells the agent how to propose and apply decisions; the write guard hook; redraw on `tree.json` change; the pane selecting the piece a question concerns. *Exit:* answering a tray question in the conversation changes the store and the pane, and a direct edit under `spec/` is refused.
7. **Drawn puzzle.** Weighted layout as `Svg`, three states, `Client` region for hover and click, zoom into a tray, highlight for new pieces. *Exit:* in the Desktop app the full Notch tree is legible and hover shows the detail line.
8. **Section text and reproductions.** Draft text per tray; extract the design system; create reproductions as artefacts; reference captures as images; the three rulings; the full spec as a Claude Doc. *Exit:* the design system tray and five screens are Verified, each with a working link.
9. **Amendment flow.** `/jigsaw pr`, re-chunk, piece mapping, amendment questions, trace fetch. *Exit:* the prepared PR produces four questions, and answering them adds a highlighted region to the puzzle.
10. **Rehearsal.** Checkpoint the store before act 2’s last decisions and before act 4. Record.

The existing clickable *Spec jigsaw demo* remains a visual reference for the puzzle states. None of its code carries over, because a mod draws with its own elements, not HTML.

### 8.1 Order of risk

Spikes M1, M4 and D2 in section 9 can each change the plan. They should be run right after step 1, with a hand-written `tree.json` of ten pieces and one hand-picked screen.

## 9 Risks, spikes and open questions

### 9.1 Spikes for this demo

| # | Question | Pass if | If it fails |
|---|---|---|---|
| M1 | In a Desktop pane, does a `Client` region report pointer movement and clicks precisely enough to tell which piece is under the pointer? | Hover and click resolve to the right piece on a 20-piece drawing | Button grid for selection; detail line follows the selected piece |
| M2 | Is a 65–95 piece puzzle legible in a docked pane? | Tray names readable at full view; piece names readable after zooming into a tray | Show one tray level at a time |
| M3 | Does a pane’s `Markdown` handle a long section, a table and an image acceptably? | A screen section with a capture reads well | Shorten sections in the pane and link to the Claude Doc for the full text |
| M4 | Can a decision be asked as a native question with options, evidence and a recommended default, answered in one keypress, and can the mod react to the answer? | A grouping decision and a three-option redesign both work; the pane selects the piece | The mod draws its own decision cards in a third pane tab |
| M5 | From the same signed-in session, can the agent create a Claude Design reproduction and a Claude Doc of the spec, and does a pane `Link` open them? | Both are created without manual steps and open from the pane | HTML and markdown files in the store, opened in the browser |
| D2 | Is an HTML reproduction of a SwiftUI screen close enough that a person can rule “matches” by eye? | Three screens of differing complexity (`Welcome`, `DayView`, the notch) pass a side-by-side look | Restrict Verified to components and simple screens |
| D3 | Does tree-sitter’s Swift grammar give clean spans for SwiftUI code, including computed `some View` properties? | Coverage assertion holds on all files; private views are found | Regex on `struct …: View` and brace matching |
| D4 | Can Whiteboard traces be pulled for a PR on this repository and read by the agent? | `wb trace pull` returns prompts linked to the PR’s commits | Use PR description and local session files (section 6.5) |
| D5 | Can reference captures be produced without hand work? | A script yields one image per listed screen state | Capture by hand for the demo |

The seven spikes in the spec’s Annex A remain open. Of those, only spike 2 (pour on a real prototype) is exercised here, and for Swift instead of TypeScript.

### 9.2 Risks

- **The existing spec documents make Notch an easy case.** Most projects will have chat logs in place of a tidy `spec.md`. The demo proves the tree and amendment flow, not intent recovery from raw conversation.
- **Flows are the weakest level.** Navigation, screens and components map to code structures. Flows are inferred from prose and may need hand correction.
- **Reproductions can drift into redesign.** A reproduction that looks better than the app is wrong. The side-by-side reference is what prevents this, so captures matter more than they appear to.
- **The notch itself is unusual UI.** A panel at the top edge of the display with pointer-tracked effects and a Metal shader (`Aura.msl`) will not reproduce well in HTML. It should be specified in text and shown with a capture only.
- **Four commits.** The amendment flow is the only place the demo shows intent linked to code. If D4 fails, that link is thinner.
- **Mods are a new surface.** Several elements used here carry minimum Claude Code versions, and the `Client` and `Svg` elements differ by app. The button-grid fallback keeps the demo possible on any of them.

### 9.3 Open questions

| Question | Default |
|---|---|
| Which surface is the demo recorded on? | Desktop app, Code tab |
| Where does the spec store live: inside the Notch repository or beside it? | A `spec/` folder on a branch of Notch, so the mod finds it in the working directory |
| Should decisions stay in the conversation or get their own pane tab? | In the conversation, unless spike M4 fails |
| Who prepares the demo PR and with which agent? | The Notch author, using Claude Code with Whiteboard hooks |
| Should logic pieces get section text in this demo, or stay Drafted? | Drafted, except those a shown screen links to |
| Should approving a reproduction be per state or per piece? | Per piece, with all states shown together |
| Are pieces drawn with jigsaw outlines or as plain regions? | Plain regions first; outlines if step 7 leaves time |
| Is the UI amendment in section 3.1 permanent? | Decide after the demo |
