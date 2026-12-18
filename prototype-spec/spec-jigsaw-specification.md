# Spec jigsaw specification

> Source: https://claude.ai/artifact/KXz3dQvoqPezdia8TAApH3 (Claude Doc, saved 2026-12-18)

2026-12-18 · @Daren

## 1 Scope and charter `sec-scope`

Spec jigsaw turns a throwaway prototype and the conversations around it into a hierarchical spec that grows with every approved decision. An agent proposes; the user rules; rulings accumulate. Code is disposable, and the spec tree, its tests and the decision log are the product.

### 1.1 Inputs `sec-inputs`

1. **Prototype repo.** Vibe-coded, roughly 70% working. Treated as reference code and as implementation 1, never as the design.
2. **Rant chat.** The long conversation about what the user wants and why.
3. **Build sessions.** The Claude Code sessions that produced the prototype, including tool calls and diffs.

### 1.2 Outputs `sec-outputs`

- A **containment tree** of nested, individually addressable sections (6.1 → 6.1.6 → 6.1.6.1), modeled on ECMA-262.
- A **dependency graph** computed from links between sections. It is never maintained by hand.
- A **verification graph**: conformance tests whose frontmatter points at section IDs, in the style of Test262.
- A **decision log** and a **rejected-ideas list**.
- A **second implementation** per piece, written from spec and tests only.

### 1.3 Ranked goals `sec-goals`

1. Every requirement traces to evidence the user can open: a line range, a chat excerpt, or a decision.
2. The user’s time goes to rulings, not drafting. One keypress per decision is the target.
3. The tree can be reorganized cheaply at any time without breaking tests or links.
4. Any helper service can be removed and the spec survives intact.

### 1.4 Non-goals `sec-non-goals`

- Specifying how screens look. Front ends, CLIs and public pages are **hosts**, as browsers are hosts to ECMA-262. They get interface contracts only.
- Extracting the prototype’s code into the final product. The prototype is evidence.
- Fully automatic spec generation. Nothing becomes a requirement without a ruling.

### 1.5 Authority rule `sec-authority`

The **spec store** is the only source of truth. It is a git repository holding the section tree, permanent IDs, tests, decision log, rejected-ideas list and evidence registry. Everything else falls into one of two lower tiers.

| Tier | Contents | If it disagrees with tier 1 |
|---|---|---|
| 1 Spec store | Tree, IDs, links, tests, decision log, rejected ideas, evidence registry | — |
| 2 Derived | Code index, claim scores, memory service contents, board layout, painted image | Rebuilt from tier 1; the disagreement becomes an inbox item |
| 3 Presentation | Chat, inbox, nav tree, board | Redrawn |

The reasoning and source evidence for this rule are in the dependency research report, *Spec jigsaw dependency research*. The process model (six gates, design-doc template, test traceability) comes from the earlier report, *ECMAScript alternative build loop*.

## 2 Conventions `sec-conventions`

### 2.1 Section IDs and numbers `sec-ids`

Every section has a permanent ID of the form `sec-<slug>`, minted once and never reused. Clause numbers such as 6.1.6 are derived from position and exist for reading only. Links, tests and decisions refer to IDs, never to numbers. When a section is renamed, merged or moved, its old ID is kept as an alias (`oldids`), the convention [ECMA-262 uses](https://raw.githubusercontent.com/tc39/ecma262/main/spec.html).

### 2.2 Citation grammar `sec-citations`

A claim carries two anchors, and both are mandatory unless stated otherwise.

- **Code anchor:** `[<sha>:<path>:<start>-<end>#<chunk-id>]`. Lines are 1-indexed and inclusive. The format extends the `[path:START-END]` grammar from [dds](https://github.com/lucasacoutinho/dds/blob/main/prompts/fidelity-judge.md).
- **Intent anchor:** an evidence ID from the evidence registry, a stored excerpt, and the time the statement was made. A claim with no intent anchor is legal and is marked **unclaimed**: the code does it and nobody asked for it.

The pairing follows [Whiteboard’s](https://whiteboard.build/) rule that every statement about a requirement links to its source.

### 2.3 Terms `sec-terms`

| Term | Meaning |
|---|---|
| Chunk | A contiguous line range of one file. Every line belongs to exactly one chunk |
| Claim | One statement of behaviour: “the code does X” or “the user wants X” |
| Piece | A cluster of claims that becomes one spec section with its tests and implementations |
| Tray | A group of pieces or sub-trays. Trays nest and form the containment tree |
| Host | Anything outside the spec that calls into it or that it calls: UI, CLI, external services |
| Gate | One of six evidence checkpoints a piece passes (clause 7) |
| Ruling | A user decision recorded in the decision log |
| Sky | Pieces with no clear picture: unclaimed or contradictory behaviour |

### 2.4 Normative language `sec-normative`

“Must” marks a requirement with a conformance test. “Should” marks a default that a ruling can change. Items tagged **[spike n]** depend on an experiment in Annex A and are provisional until it passes. Items tagged **[open]** are listed in Annex B.

## 3 Data model `sec-data-model`

Every stage reads and writes one chain: **line → chunk → claim → piece → section → test**. All records live in the spec store as plain files.

| Record | Key fields | Invariant |
|---|---|---|
| Chunk `sec-chunk` | `id`, `sha`, `path`, `start`, `end`, `kind` (symbol, class-header, module-prelude, toplevel, window), `symbolPath`, `contentHash` | The chunks of a file are disjoint and their union is every line |
| Claim `sec-claim` | `id`, `text`, `type`, code anchor, intent anchor, `importance` (probabilities over 5 levels), `intended` (probability), `origin` (code or rant), `pieceId` | A code claim’s cited range lies inside its chunk |
| Evidence `sec-evidence` | `id` (`rant:<chat>.<n>`, `cc:<session>:<sitting>`, `decision:<id>`, `rejection:<id>`), `occurredAt`, `excerpt`, file and offsets | IDs are never reused; excerpts are stored locally |
| Piece `sec-piece` | `id` (`sec-<slug>`), `name`, `trayId`, `claims[]`, `gate` (0–6), `weight`, `status` (clear, sky, proposal), `oldids[]` | A piece belongs to exactly one tray |
| Tray `sec-tray` | `id`, `name`, `parentId`, `children[]`, `order` | Trays form a tree with one root |
| Link `sec-link` | `from`, `to`, `kind` (calls, uses-type, constrains) | Both ends are section IDs; links are extracted from spec text |
| Test `sec-test` | frontmatter: `esid`, `description`, `features`, `negative`, `status` (tentative, confirmed, dropped); body | `esid` names an existing section ID or alias |
| Decision `sec-decision` | `id` (`dec_<ulid>`), `seq`, `at`, `kind`, `sectionId`, `options[]`, `chosen`, `evidence[]`, `supersedes` | Append-only; the last record per ID wins |
| Rejection `sec-rejection` | `id`, `fingerprint`, `text`, `reason`, `decisionId` | A candidate matching a fingerprint never reaches the inbox |

### 3.1 Claim types `sec-claim-types`

Validation, calculation, workflow, authorization, flow, side effect, data shape, incidental. The first four are the V/C/W/A rule types from [dds](https://github.com/lucasacoutinho/dds/blob/main/agents/business-rule-extractor.md). Guards such as null checks are discarded unless they encode a business rule.

### 3.2 Two scores, kept apart `sec-claim-axes`

**Importance** answers “how much does the product depend on this?” **Intended** answers “did the user ask for this?” They must be stored separately. A claim with high importance and low intended probability is the most valuable thing to put in front of the user, because it is behaviour the product relies on that nobody chose.

### 3.3 Piece weight `sec-piece-weight`

`weight` drives the piece’s area on the board (clause 10). It should be the number of attached claims, with the covered line count as a tiebreaker. A tray’s weight is the sum of its children.

### 3.4 Test frontmatter `sec-test-frontmatter`

```
/*---
esid: sec-image-pipeline
description: Uploads over 25 MB are rejected with an error
features: [image-pipeline]
status: tentative        # tentative | confirmed | dropped
source: claim clm_01J... # the claim this test was born from
negative: {phase: runtime, type: UploadTooLarge}
---*/
```

The shape follows [Test262’s frontmatter](https://github.com/tc39/test262/blob/main/CONTRIBUTING.md), with `status` and `source` added. The set of test files is the traceability matrix: a script must report every section with zero tests and every test whose `esid` resolves to nothing.

## 4 Pour `sec-pour`

Pour turns the three inputs into scored claims. Its guarantee is coverage: nothing the prototype does is silently dropped, and nothing the user asked for is lost because it was never built. Jigsaw parallel: empty the box and get every piece onto the table.

### 4.1 Chunk(repo) `sec-pour-chunk`

1. List tracked files at a pinned commit, honouring `.gitignore`.
2. For each code file, get symbol spans from `CodeIndex` (clause 11.1) and convert them to 1-indexed inclusive ranges.
3. Resolve nesting: the innermost symbol owns its lines. What remains of a class becomes a `class-header` chunk.
4. Fill every gap with a `module-prelude` or `toplevel` chunk.
5. Split any chunk longer than the window cap; merge adjacent chunks under about 30 lines when they share a parent.
6. Chunk non-code files (config, styles, markdown) by fixed line windows. Their claims default to type `incidental`.
7. Assert that the chunks of each file are disjoint and cover every line. A failure stops the pour.

Step 7 is the coverage invariant. It has to be built: kit’s symbol chunks [overlap and leave gaps](https://github.com/cased/kit/blob/main/src/kit/context_extractor.py), and dds measures coverage only by sampling. **[spike 2]**

### 4.2 Join(chunk) `sec-pour-join`

For each chunk, collect the prompts that produced its lines: line → `git blame` commit → session → user prompt. Where commits are too coarse, match the session’s edit tool calls to line ranges directly. Sessions that made no commits are ingested as well, since they often hold the most intent. The pattern is taken from [Whiteboard’s traces](https://docs.whiteboard.build/traces). **[spike 4]**

### 4.3 Map: claims per chunk `sec-pour-map`

One generative call per chunk returns zero or more claims, each with a type and a code anchor inside the chunk. Calls run in parallel through a worker pool with backoff, a spend cap and a resume point. Output is one JSON line per claim, so a stopped run restarts where it ended.

### 4.4 Verify `sec-pour-verify`

1. **Span check (deterministic, every claim):** the cited range must lie inside the claim’s chunk.
2. **Judge (sampled):** 10% of claims, minimum 5 and maximum 50 per module, rules weighted double. Verdicts are EXACT, APPROXIMATE, WRONG_LINES, WRONG_FILE, HALLUCINATION or UNCITED. Any HALLUCINATION fails the module, which is retried up to 3 times. The rubric is [dds’s fidelity judge](https://github.com/lucasacoutinho/dds/blob/main/prompts/fidelity-judge.md).
3. **Evidence check:** `Scorer` is asked whether each intent anchor supports its claim.

### 4.5 Score `sec-pour-score`

For each claim, one `Scorer` request carries the claim, its chunk and its joined prompts, and asks: importance (5 ordered levels), intended (yes or no), and type (choice). Raw probabilities are stored so thresholds can be retuned later. **[spike 3]**

### 4.6 RantPass `sec-pour-rant`

Coverage only finds what the code does. A separate pass over the rant chat generates **wanted** claims, each with an intent anchor. `Scorer` then checks each wanted claim against candidate code claims. A wanted claim with no match becomes a `proposal` piece: it has no code behind it and enters at gate 1.

### 4.7 Re-pour `sec-pour-repour`

When the prototype changes, new chunks are matched to old ones by `symbolPath` and `contentHash`. Matched chunks keep their IDs and their claims. Unmatched chunks become inbox items. IDs are never silently regenerated. **[open]**

## 5 Flip `sec-flip`

Flip reduces thousands of claims to 100–200 pieces and attaches evidence to each. Jigsaw parallel: turn every piece face-up so its picture shows.

### 5.1 Reduce(claims, n) `sec-flip-reduce`

1. Embed all claims and cluster them. The clusters propose piece titles, with `n` between 100 and 200.
2. A generative call names each proposed piece and writes a one-line description.
3. `Scorer` assigns every claim to one piece with a single choice question. The option limit of 255 covers the piece list.
4. Near-duplicate claims inside a piece are merged, checked pairwise only among embedding neighbours.
5. Claims that fit no piece go to an `unsorted` list and surface as an inbox item.

The cap is on pieces, not on claims. Merged claims stay attached to their piece. No source covers hierarchical clustering of claims, so this algorithm is this spec’s own design. **[open]**

### 5.2 Attached claims become tests `sec-flip-tests`

Each attached claim yields one test stub with `status: tentative` and an `esid` pointing at its piece. A stub is confirmed or dropped only by an “intended or accident?” ruling (clause 9.5). Tests extracted from the prototype describe what it does, bugs included, so none of them counts as a requirement before that ruling.

### 5.3 Enrich(piece) `sec-flip-enrich`

For each piece, one recall against `EvidenceStore` gathers the excerpts that mention it, within the recall token budget. The piece records its code anchors, its intent anchors, and any contradiction between statements made at different times.

### 5.4 Classify `sec-flip-classify`

| Status | Rule | Board appearance |
|---|---|---|
| clear | Code, build session and rant agree; mean intended probability above the threshold | Region painted with detail |
| sky | Mostly unclaimed claims, or statements that contradict each other | Low-detail region |
| proposal | Wanted in the rant, no code behind it | Outline only |

### 5.5 Contradictions `sec-flip-conflicts`

When two statements conflict, the later one is proposed as current and the earlier one is proposed for the rejected-ideas list. Both go to the inbox as one decision. Nothing is superseded without a ruling. The memory service’s own supersession signal is treated as a hint only. **[spike 1]**

## 6 Border and trays `sec-border-trays`

Border and trays are one-time setup. They give the tree its root, its outer limit and its first levels. Jigsaw parallel: build the frame, then sort pieces into piles without fitting any.

### 6.1 Border: the Charter `sec-border`

During Flip, statements about what the product is and is not are set aside as edge pieces. The agent drafts a Charter from them and the user rules on each part:

1. Who the product is for and the pain it removes.
2. Ranked goals.
3. What is outside the spec. Screens and styling are hosts by default.
4. The compatibility promise once a piece passes gate 6.
5. Who signs off at each gate.

The Charter fixes the board’s frame. Widening it later is a decision of kind `charter-change`.

### 6.2 Day-one documents `sec-day-one-docs`

Approving the Charter creates seven documents in the spec store. All but the Charter start empty.

| Document | Form in the spec store |
|---|---|
| Charter | `charter.md` |
| Spec | One file per section under `spec/`, named by section ID |
| Proposals | One folder per piece below gate 6, holding its design doc |
| Decision log | `decisions.jsonl`, append-only |
| Tracking board | Derived view: gate per piece |
| Conformance tests | `tests/<section-id>/*.test` with frontmatter |
| Implementations | `impl/prototype` (reference only), `impl/second`, and one expectations file each |

### 6.3 SplitTray(tray) `sec-splittray`

1. A tray holding more than about 7 children is split. Depth is never fixed in advance.
2. Candidate groupings come from the import graph and from claim clusters.
3. The agent names the sub-trays and proposes the split as one decision.
4. On approval, children move, clause numbers are recomputed, and every ID stays the same.
5. Repeat on each sub-tray until none exceeds the limit.

The result is an outline such as 6.1 → 6.1.6 → 6.1.6.1 before any section text exists. Filling 6.1.2, 6.1.3 and 6.1.4 is then routine work the agent can do in sequence.

### 6.4 Unclear tray `sec-unclear-tray`

A piece goes in a module tray only if its evidence names that module. Sky pieces whose module is uncertain wait in an `unclear` tray until the pieces around them fix their place (clause 7.4).

### 6.5 Shared layer `sec-shared-layer`

Any piece linked from three or more top-level trays is proposed for the shared layer, a tray at the bottom of the tree. Each such concept is defined once there and linked from everywhere else.

## 7 The loop and the six gates `sec-loop`

After setup, one loop runs for as long as the project lives: finish the clearest piece, connect it, and let that connection reveal the shape of the next one. Anchors, join and sky are steps of this loop, not phases passed through once.

### 7.1 NextPiece() `sec-next-piece`

1. Candidates are pieces below gate 6 whose dependencies are all at gate 3 or higher.
2. Rank by clarity first (clear before sky), then by how many other pieces link to the candidate.
3. A sky piece becomes a candidate once at least two of its neighbours have passed gate 3, because their interfaces now constrain it.

### 7.2 Gates `sec-gates`

Each gate adds one kind of evidence. The model is TC39’s stages 0, 1, 2, 2.7, 3 and 4 as set out in the [process document](https://tc39.es/process-document/).

| Gate | Evidence added | Where it comes from for a clear piece | Exit check |
|---|---|---|---|
| 1 Idea | One line saying the piece should exist | Rant excerpt | Ruling |
| 2 Problem | Problem statement with use cases | Rant excerpts | Ruling |
| 3 Design | Chosen design, alternatives considered, interfaces to neighbours | Build sessions and code | Ruling; links to neighbours resolve |
| 4 Reviewed spec | Complete section text with algorithm steps | Drafted by the agent | A reviewer agent that did not write it signs off; no open gaps |
| 5 Tests | Conformance tests written from the spec | Tentative stubs plus new tests | Every step and every interface has a test; every tentative stub is ruled on |
| 6 Two implementations | Second implementation passes all tests | Written blind from spec and tests | Suite green; prototype failures recorded in its expectations file |

The ordering rule is fixed: the spec is frozen and reviewed before the test suite is finished, and tests exist before the second implementation starts. After gate 4, a design change needs a new decision.

### 7.3 Anchors and join `sec-anchors-join`

A clear piece usually enters at gate 3, since idea, problem and design already exist in the inputs. When it passes gate 3 its interfaces are fixed, and `DeriveLinks` (clause 8.1) connects it to its neighbours. Each connection either confirms the tree or raises a decision: a piece called from several trays moves to the shared layer; a lower piece calling a higher one is flagged.

### 7.4 Sky: design fresh `sec-sky`

For a sky piece the prototype is evidence of a problem and never the design.

1. Collect what each neighbour requires of the piece: the inputs they pass and the results they expect.
2. Write the problem statement from those requirements.
3. Generate at least two alternative designs, each with costs and benefits.
4. Present them as one decision. The prototype’s behaviour may appear as an option, labelled as such.
5. The chosen design enters at gate 3. Tests extracted from the prototype for this piece are dropped unless they match the new design.

### 7.5 Reviewer pass `sec-reviewer`

After each tray’s pieces reach gate 3, a reviewer agent examines the tray twice: once on its own, and once against the whole tree. It flags duplicated concepts, contradictions between siblings, pieces at the wrong level, and designs that are poor in context. Each flag is filed as a new problem-stage proposal with the original code linked as prior art.

### 7.6 Leaf rule `sec-leaf-rule`

Modules and features pass all six gates. A leaf operation may skip gates 1 and 2 and needs only spec text and tests. This keeps the number of rulings proportional to the decisions that matter.

### 7.7 Agent roles `sec-agent-roles`

| Role | Does | Never does |
|---|---|---|
| Coworker | Talks through phases, explains proposals, queues decisions | Changes the spec store without a ruling |
| Drafter | Writes claims, section text, tests, design alternatives | Reviews its own text |
| Reviewer | Checks one piece; then checks the tray against the tree | Edits the text it reviews |
| Second implementer | Builds from spec and tests | Reads the prototype |

## 8 Graphs `sec-graphs`

The model is one tree plus two kinds of link. The tree says where a thing lives. Piece-to-piece links say what it relies on. Test-to-piece links say how it is verified. Both link sets are computed from files in the spec store and neither is ever edited directly.

### 8.1 DeriveLinks(sections) `sec-derivelinks`

1. In section text, every mention of another piece must be written as a link to its ID.
2. A linter rejects a section that names another piece without linking it.
3. The dependency graph is the set of all such links, rebuilt on every change.

### 8.2 Seed graph `sec-seed-graph`

Before section text exists, a draft graph comes from the prototype. Module-level edges come from the import graph. Call edges come from tree-sitter call-expression queries resolved against the symbol table. Calls that cannot be resolved statically, such as dynamic dispatch, are listed as open questions on the piece. kit provides the import graph only and has [no call graph](https://github.com/cased/kit/blob/main/src/kit/repository.py), so call edges are built in-house. The seed graph is replaced by derived links piece by piece as sections reach gate 4. **[open]**

### 8.3 Uses of the dependency graph `sec-graph-uses`

| Use | Operation |
|---|---|
| Impact of a change | Before a redesign is approved, list every piece that links to it. Those are the specs and tests to recheck |
| Build order | `NextPiece` only offers pieces whose dependencies have a design |
| Shared layer | A piece linked from three or more top-level trays is proposed for it |
| Tangles | A cycle, or a link from a lower layer to a higher one, raises a reviewer flag |
| Inbox ranking | Pieces with more dependants rank higher (clause 9.3) |

### 8.4 Verification graph `sec-verification-graph`

A test links to a piece through `esid`. A test that exercises an interface between two pieces lists both. The coverage report must show, per piece: tests confirmed, tests tentative, algorithm steps with no test, and interfaces with no test. That report is the exit check for gate 5.

### 8.5 Expectations files `sec-expectations`

Each implementation has a checked-in list of tests it is known to fail, each with a reason. The prototype’s list records where the spec deliberately departed from it. Continuous checks fail only on regressions, the practice engines follow with [Test262](https://github.com/v8/v8/blob/main/test/test262/test262.status).

## 9 Decision inbox and agent chat `sec-decisions`

The inbox is the only way anything enters the spec store. The chat sits above it and is where decisions are generated and explained. The layout is: chat top left, inbox bottom left, board and nav tree on the right.

### 9.1 Decision kinds `sec-decision-kinds`

| Kind | Asks | Options |
|---|---|---|
| seed | Ingest these sources? | Approve |
| conflict | Two statements disagree; which stands? | Later wins, earlier wins |
| charter, charter-change | Accept this part of the Charter? | Approve, edit |
| grouping | Accept this tray split or move? | Approve, send back |
| intent-ruling | Intended or accident? | Intended (confirm test), accident (drop test, optionally reject idea) |
| gate | Advance this piece to gate n? | Advance, send back |
| redesign | Which alternative? | One option per design, each with costs and benefits |
| batch | Apply one ruling to many low-risk items? | Approve all, review one by one |
| repour | A chunk changed and matches nothing; what is it? | Assign, new piece, ignore |

### 9.2 Card format `sec-card-format`

Cards use the `:::question` block grammar from [Plannotator](https://github.com/backnotprop/plannotator/blob/main/packages/core/question-block.ts): a prompt, choices, a `Recommended:` line, and the contract lines `Shows:`, `Why:`, `Assumes:` and `Stakes:`. Redesign cards add `Pros:` and `Cons:` per option. This spec adds two lines, `Spec:` with the section ID and `Evidence:` with evidence IDs. The parser treats unknown lines as plain text, so the additions are compatible.

### 9.3 Ranking `sec-ranking`

Each open decision gets a score: dependants of its piece × (1 − confidence in the recommendation) × closeness to the next gate. The inbox shows three lanes in that order: **Needs you**, **Worth seeing**, **Sorted for later**. The weighting is this spec’s own design and should be tuned on real use. **[open]**

### 9.4 Interaction `sec-inbox-interaction`

- One card is expanded at a time. One key approves the recommended option; number keys pick another.
- Each keypress commits to the log at once. Undo appends a reversing record.
- A low-confidence ruling cannot be batched. `Scorer` probabilities set the cut-off between auto-routed, batched and individual cards. **[spike 3]**
- “Don’t ask again” turns a ruling into a standing rule, which the agent applies to later matching cases and reports in batches.

Plannotator does not accept new keyboard shortcuts upstream and has no queue across threads, so this shell is built here.

### 9.5 Intended or accident? `sec-intent-ruling`

Every tentative test whose claim is unclaimed, or whose intended probability is below the threshold, needs this ruling before gate 5 closes. “Intended” confirms the test and records the user’s statement as the claim’s intent anchor. “Accident” drops the test; if the behaviour should never return, its fingerprint joins the rejected-ideas list.

### 9.6 Log `sec-decision-log`

`decisions.jsonl` is append-only. Each line is a full snapshot `{v, seq, at, kind, id, record}`, and the last line per ID wins. One global `seq` is the cursor every agent reads from. Open, answered and superseded states are computed on read and never stored. The pattern is [Plannotator’s inbox store](https://github.com/backnotprop/plannotator/blob/main/docs/agent-guides/inbox-foundation.md).

### 9.7 Takes-back check `sec-takes-back`

Before any write to the spec store, the change is compared with approved decisions. If it would undo one, the write is blocked and a decision is raised instead.

### 9.8 Write order `sec-write-order`

A ruling is applied in this order: append to the log; update the spec store; send a dated, explicitly worded record to `EvidenceStore` (“DECISION: X, replacing Y said on <date>”); wait until it reports settled. A failure after step 2 does not undo the ruling.

### 9.9 Agent chat `sec-chat`

The coworker agent explains what phase the project is in, answers questions from evidence, and queues decisions. It cites evidence IDs for every factual statement about the user’s past words. It must check the rejected-ideas list before proposing anything, and it must not write to the spec store directly.

## 10 Board `sec-board`

The board shows the whole spec as one picture cut into pieces. Each piece is one spec section together with its tests and implementations. The board is a derived view: it is computed from the tree and never the reverse.

### 10.1 Layout(tree) `sec-board-layout`

1. The frame is the Charter’s boundary.
2. The root’s area is divided among top-level trays in proportion to weight, using a squarified treemap with the golden ratio as the target aspect for each box.
3. Each tray’s box is divided among its children the same way, recursively. Deeper pieces are therefore physically smaller.
4. Layout is stable: when weights change, boxes keep their relative order so the picture does not jump.
5. Hosts occupy a band along the top edge; the shared layer occupies a band along the bottom.

### 10.2 Zoom `sec-board-zoom`

At any zoom level a tray is drawn as one large piece until opened. Opening a tray on the board and selecting it in the nav tree are the same action. Each view therefore shows a handful of pieces, however large the spec becomes.

### 10.3 Edges `sec-board-edges`

The seam between two adjacent boxes is cut as a tab and blank once both pieces have a design. A tab means “exposes”; a blank means “consumes”. Links between pieces that are not adjacent are drawn as overlay lines, shown on selection.

### 10.4 Gates on the piece `sec-board-gates`

There are no progress bars. A piece’s gate is read from how far it has come together.

| Gate | Appearance |
|---|---|
| 0 | Not on the board, or face down in the pile |
| 1 Idea | Loose on the table, face down |
| 2 Problem | In its region as a dashed outline |
| 3 Design | Edges cut into tabs and blanks |
| 4 Reviewed spec | Its part of the picture shown in full colour |
| 5 Tests | Its edges lock to neighbours; an edge with no interface test stays visibly open |
| 6 Two implementations | Sealed, with a stamp |

A gap is a missing piece, a dashed piece has no design, and an open seam is an untested interface.

### 10.5 Painted image `sec-board-image`

1. After the first tray breakdown is approved, the layout is rendered as a labelled sketch.
2. An image model paints one coherent scene following the sketch, with each region depicting its module. Clear regions get rich detail; sky regions get low detail.
3. The image is cut along the layout, so each piece’s picture belongs to its own module.
4. Below gate 4 a piece shows its region in greyscale; from gate 4 in colour.
5. When the tree changes, only the affected region is repainted with a masked edit. When the Charter widens, the canvas is extended at that edge.
6. Each image is stored with the layout version it was painted for.

The image is decoration. A slow or failed image call must never block a decision; the board falls back to flat module colours. The choice of image model is open; the requirement is image-conditioned generation and masked editing. **[open]**

### 10.6 Agent-driven moves `sec-board-moves`

Approved decisions drive the board: pieces animate from pile to tray to place. Dragging by the user is cosmetic, with one exception: dropping a piece onto a different tray raises a `grouping` decision.

### 10.7 Rendering `sec-board-rendering`

Tab outlines and snap logic come from [headbreaker](https://github.com/flbulgarelli/headbreaker), used without its drawing code. headbreaker’s own model assumes four-sided pieces on a uniform grid with one neighbour per side, so it cannot represent treemap pieces directly. The default is a custom renderer that borrows its outline geometry; headbreaker’s full model may still serve a leaf tray whose pieces are uniform. **[spike 5]**

### 10.8 Nav tree `sec-nav-tree`

The nav tree lists the same nodes as an outline with clause numbers, names and gate state. It is the accessible, text-first view of the board and must be sufficient on its own, including on small screens.

## 11 Host interfaces `sec-host-interfaces`

Every dependency sits behind a named interface and holds no truth. Each can be replaced without touching the spec store. Versions must be pinned exactly.

| Interface | First binding | Used in | Mode |
|---|---|---|---|
| `CodeIndex` | [cased/kit](https://github.com/cased/kit) | 4.1, 8.2 | In-process Python library |
| `ClaimGenerator`, `ClaimJudge` | Prompts ported from [dds](https://github.com/lucasacoutinho/dds) | 4.3, 4.4 | Reference only; no runtime dependency |
| `Scorer` | [Jev](https://typesafe.ai/blog/introducing-system-one-models-and-jev) (provisional) | 4.4, 4.5, 4.6, 5.1, 9.4 | HTTP API with an in-house worker pool |
| `EvidenceStore` | [past.dev](https://past.dev/) | 5.3, 9.8, 9.9 | SDK behind an adapter |
| `TraceSource` | Local Claude Code session files; [Whiteboard](https://docs.whiteboard.build/traces) as optional importer | 4.2 | In-house parser |
| `DecisionSurface` | [Plannotator](https://github.com/backnotprop/plannotator) card grammar | 9 | Grammar-compatible; parser vendored if it works standalone |
| `BoardRenderer` | [headbreaker](https://github.com/flbulgarelli/headbreaker) outline geometry | 10 | Vendored; custom renderer |
| `ImagePainter` | An image model with image-conditioned generation and masked edits | 10.5 | HTTP API |

### 11.1 CodeIndex `sec-host-codeindex`

- **Operations:** `files(sha)`, `symbols(path)` returning spans, `importGraph()`, `callEdges()`.
- **From kit:** tree-sitter symbol extraction for about 18 languages and an import graph with cycle detection.
- **Built here:** gap filling, nesting resolution, 0-to-1 index conversion, the coverage assertion, and call edges.
- **Risk:** a fresh install of `cased-kit` 3.5.1 failed until `tree-sitter-language-pack` was pinned to 0.13.0. Fallback: call tree-sitter directly.

### 11.2 ClaimGenerator and ClaimJudge `sec-host-claims`

- **Operations:** `claims(chunk, prompts)`, `wantedClaims(chat)`, `judge(sample)`.
- **From dds:** the citation grammar, the verdict taxonomy and weighted rubric, the guard-versus-rule filter, typed rule IDs, and its drift table and open-questions list as inbox feeds.
- **Not taken:** its flat Arc42 output, its positional IDs, and its threat-style prompt wording.

### 11.3 Scorer `sec-host-scorer`

- **Operations:** `yesNo(state, question)`, `choose(state, options ≤ 255)`, `level(state, scale)`. Each returns probabilities.
- **Jev fit:** it answers these three question types cheaply and cannot generate text, so claim wording stays with a generative model.
- **Built here:** worker pool, backoff, spend cap with resume, pinned model version, raw probability storage.
- **Provisional:** the user has not confirmed that “jev” means TypeSafe’s Jev. Fallback: a generative model used as judge behind the same interface.

### 11.4 EvidenceStore `sec-host-evidencestore`

- **Operations:** `ingest(text, sourceId, timestamp, metadata)`, `recall(query, asOf, filters)`, `settled()`.
- **Kept locally regardless:** the evidence registry, stored excerpts, and the rejected-ideas list. Citations use the local evidence ID, never the service’s derived memory IDs.
- **Built here:** a session ingester that keeps condensed tool-call and diff summaries, which the official plugin omits; a rant splitter cutting at message boundaries under 16,000 characters.
- **Limits:** no answer endpoint; recall capped at 8,000 tokens below the Enterprise plan; supersession is inferred by the service and cannot be set. Code is never ingested. Fallback: a local vector store.

### 11.5 TraceSource `sec-host-tracesource`

- **Operations:** `sessions()`, `promptsFor(path, range, sha)`.
- **Invariant:** every session is available, including those that produced no commit. Secrets are redacted before anything leaves the machine.

### 11.6 DecisionSurface `sec-host-decisionsurface`

- **Operations:** `render(card)`, `onAnswer(decisionId, choice, note)`.
- **Kept locally regardless:** decision IDs, the mapping from decision to section, the log, ranking and gate state.
- **Risk:** Plannotator changes daily and keys questions by a hash of their prompt. Depending on its grammar only avoids both problems.

### 11.7 BoardRenderer and ImagePainter `sec-host-board`

- **Operations:** `draw(layout, pieces, gates)`, `animate(move)`; `paint(sketch)`, `repaint(image, mask, prompt)`.
- **Risk:** headbreaker has had no release since July 2023 and pins an old Konva. Its roughly 4,000 lines are vendored.
- **Degraded mode:** flat colours without `ImagePainter`; the nav tree alone without `BoardRenderer`.

## 12 Failure modes `sec-failure-modes`

No helper failure may lose a ruling or block one. Each failure has a defined fallback.

| Failure | Behaviour |
|---|---|
| Coverage assertion fails | Pour stops and reports the uncovered or doubly covered lines |
| Judge finds a hallucinated claim | Module retried up to 3 times, then raised as an inbox item |
| `Scorer` unavailable or over budget | Run pauses at a resume point; a generative judge may take over behind the same interface |
| `EvidenceStore` unavailable | Recall falls back to local excerpts; pending ingests queue; rulings still commit |
| `EvidenceStore` reports a fact the spec store contradicts | Spec store wins; the difference is logged |
| Extracted test encodes a prototype bug | Caught by the intent ruling; the test stays tentative until then |
| Agent re-proposes a rejected idea | Blocked by fingerprint before reaching the inbox |
| A spec edit would undo an approved decision | Write blocked; a decision is raised |
| Second implementation and prototype disagree | Spec and test are suspected as often as the code; raised as a decision |
| Re-pour finds a chunk with no match | Inbox item; no ID is reassigned |
| Image call fails or is slow | Flat colours; nothing waits on it |
| User approves faster than they read | Low-confidence items cannot be batched; standing rules are reported back in digest form |

## 13 Build plan `sec-build-plan`

The prototype is built in the order the data flows, so each milestone produces something the next one consumes. The three parts no dependency provides come first: the coverage invariant, the ID matcher, and the line-to-prompt join.

1. **M0 Spec store.** Repository layout, record schemas, ID minting with aliases, `decisions.jsonl` with `seq`, the traceability report. Exit: records round-trip and the report runs on an empty store.
2. **M1 Pour.** `CodeIndex` binding, chunker with the coverage assertion, claim map step with resume, span check. Exit: spike 2 passes on the real prototype.
3. **M2 Evidence.** Session parser, line-to-prompt join, rant splitter, `EvidenceStore` adapter, evidence registry. Exit: spikes 1 and 4 have results, and a chunk shows its originating prompts.
4. **M3 Score and Flip.** `Scorer` binding and pool, the two scores, rant pass, reduce to pieces, tentative test stubs. Exit: spike 3 has a threshold; 100–200 pieces exist with attached claims.
5. **M4 Inbox.** Card grammar, ranking, one-key shell with undo, takes-back check, write order. Exit: a seed, a conflict and an intent ruling each change the spec store correctly.
6. **M5 Border and trays.** Charter flow, day-one docs, `SplitTray`, nav tree. Exit: an approved outline at least three levels deep.
7. **M6 Loop.** `NextPiece`, gate state, drafter and reviewer agents, sky redesign cards, link linter and derived graph. Exit: one clear piece and one sky piece reach gate 4.
8. **M7 Tests and second implementation.** Test runner over frontmatter, expectations files, blind second implementer. Exit: one piece at gate 6.
9. **M8 Board.** Treemap layout, piece outlines, gate appearances, zoom tied to the nav tree, agent-driven moves. Exit: spike 5 decided; the board reflects the store after every ruling.
10. **M9 Painted image.** Sketch render, paint, cut, greyscale-to-colour reveal, masked repaint. Exit: a tray split repaints only its region.
11. **M10 Compounding.** Re-pour with ID matching, new ideas entering at gate 1, Charter changes, standing rules. Exit: a second rant adds pieces without disturbing existing IDs or tests.

M4 can start in parallel with M1, using hand-written cards. The existing clickable demo, *Spec jigsaw demo*, is the reference for the chat, inbox and tree layout; its board is superseded by clause 10.

### 13.1 Self-application `sec-self-application`

This specification is written in the format Spec jigsaw produces: nested sections, permanent IDs, operations as numbered steps. It should be the first input the finished tool is run on, alongside its own prototype.

## Annex A Spikes `sec-annex-spikes`

These experiments are carried over from the dependency research. Each answers a question that cannot be settled on paper, and each clause that depends on one is tagged with its number.

| # | Spike | Question | Pass if | If it fails | Affects |
|---|---|---|---|---|---|
| 1 | past.dev supersession | After ingesting a real rant and then a contradicting “DECISION…” record, does recall return the decision and mark the old statement superseded? Are memory IDs stable when data is replaced? | It works in most of about 20 seeded cases | past.dev is used for excerpt search only; all “current” logic stays in the spec store | 5.5, 9.8, 11.4 |
| 2 | Pour on the real prototype | Does kit plus the gap filler reach disjoint, complete coverage on the actual repository? | The assertion holds; chunk sizes are sensible; TSX symbols and path aliases resolve | Call tree-sitter directly | 4.1, 11.1 |
| 3 | Scorer calibration | On about 100 hand-labelled claims, do the probabilities separate the user’s own labels? | A usable threshold exists; results compared with a generative judge | Use the generative judge as `Scorer` | 4.5, 9.4, 11.3 |
| 4 | Session-to-line join | What share of prototype lines get at least one originating prompt through blame and tool-call diffs? | Most lines are joined | Score against per-file or per-session prompts instead | 4.2, 11.5 |
| 5 | Board renderer | Can headbreaker’s geometry draw non-uniform treemap pieces with dynamic add and remove, at about 100 px per piece? Does `headbreaker-ts` on Konva 10 help? | Legible pieces; add and remove work | Write outlines from scratch on a general canvas library | 10.7, 11.7 |
| 6 | Plannotator standalone | Do the question parser and one card component import outside their monorepo? | Both import cleanly | Reimplement the grammar; keep compatibility at the text level | 9.2, 11.6 |
| 7 | Image painting | Does an image model follow a labelled layout sketch closely enough to cut along, and repaint one masked region without disturbing the rest? | Region boundaries align; repaint is local | Paint each region separately, or use procedural fills | 10.5 |

Spike 7 is new in this spec; the dependency research predates the painted board. Spike 5’s question was widened for the same reason.

## Annex B Open questions `sec-annex-open`

Each question is tagged with the point by which it must be settled.

| Question | Default until settled | Settle by |
|---|---|---|
| Is “jev” TypeSafe’s Jev? | Treated as such; `Scorer` is swappable | Before M3 |
| Chunk matching across re-pours when both symbol path and content change | Raise as an inbox item | M10 |
| Clustering algorithm for Reduce and the exact value of `n` | Embedding clusters, `n` chosen so the median piece holds 10–30 claims | M3 |
| Tray limit of about 7 | 7; tune on the real outline | M5 |
| Ranking weights | Equal weights | After two weeks of use |
| Thresholds for clear versus sky and for batchable rulings | From spike 3 | M3 |
| Call-edge precision per language | TypeScript first; unresolved calls listed per piece | M6 |
| Which image model | Any with image-conditioned generation and masked edit | M9 |
| Treemap stability when a tray is split | Keep relative order; accept local movement | M8 |
| past.dev plan | Pay as you go | After spike 1 |
| Redaction rules for sessions | Strip secrets and environment values before ingest | M2 |
| Whether user drags on the board ever count as decisions beyond tray moves | No | M8 |
| Mobile support | Nav tree and inbox only | Out of scope for the prototype |

## Sources

Research reports this spec builds on: *ECMAScript alternative build loop* and *Spec jigsaw dependency research*, both produced earlier in this project. External sources opened during that research:

- [TC39 process document](https://tc39.es/process-document/)
- [ECMA-262 source](https://raw.githubusercontent.com/tc39/ecma262/main/spec.html)
- [Test262 CONTRIBUTING](https://github.com/tc39/test262/blob/main/CONTRIBUTING.md)
- [cased/kit](https://github.com/cased/kit)
- [lucasacoutinho/dds](https://github.com/lucasacoutinho/dds)
- [past.dev API reference](https://past.dev/docs/memory-api/api-reference/llms.txt)
- [backnotprop/plannotator](https://github.com/backnotprop/plannotator)
- [flbulgarelli/headbreaker](https://github.com/flbulgarelli/headbreaker)
- [Whiteboard launch thread](https://news.ycombinator.com/item?id=50941287) and [traces docs](https://docs.whiteboard.build/traces)
- [TypeSafe: introducing Jev](https://typesafe.ai/blog/introducing-system-one-models-and-jev)
