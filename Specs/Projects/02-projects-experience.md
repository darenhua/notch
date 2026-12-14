# Cue Projects: Product and Full-Stack Specification

**Product:** Cue for macOS  
**Status:** Target experience · implementation brief · contract v1  
**Purpose:** Make a project’s current understanding visible, let the maker choose a change worth a week, and bring the result back to the exact problem that motivated it.  
**Companion:** [Functional core specification](01-functional-core.md), which adapts the supplied *Recursive Scientific Engineering: Functional Core v0.8*. It owns graph identity, revision rules, experiment semantics and acceptance. This document owns what the maker sees, does and can verify. Every Gleam example below uses synthetic data.

**Implementation path** · Start with the window in §5 and the two paths in §6.4. Build the twelve frames in §9 using the JSON in §7.8. The repository contract in §11 lets the same screens run against the live core.

## 1. Explain it to someone

### One sentence

Open a project, see where the idea, product and people are falling out of step, and choose the experiment most worth your next week.

### One minute

Your team says a coordinator can finish work in chat. The build passes its replay. A coordinator signs in, pauses and goes back to Tasks. Open Gleam. The triangle shows exactly where those stories diverge.

Click **Experience**. Read what happened, open the moment in the recording and inspect the alternatives. Did the system lose the job? Did the person expect it to restart automatically? Could they see which visit to resume?

Choose the change you want to try. Cue shows the other parts of the project it could affect. Commit the bet here. Your spec, Tuesday plan, Linear tickets and Calendar blocks all keep the reason for doing the work.

On Saturday, see what you expected beside what actually happened. Press **Accept** to keep the parts that worked and record what still needs a better explanation. Next week begins with a question the last experiment made possible.

### A concrete example

A coordinator returns from sign-in with two visits open. “Resume” is ambiguous. You predict that naming the visit and binding the action to its approved job will let three of three coordinators continue without help. The new build routes correctly in six cases. Two people continue. One still switches to Tasks.

A useful interface lets you keep the routing change, see precisely which prediction failed and decide whether to observe comprehension or rebuild the recovery screen. The triangle should look different after that decision, even though the project’s root goal is still open.

## 2. Scope and intent

Projects becomes the place where the maker sets the direction of every release. The triangle is its primary surface. Choosing a different project changes the question under inspection. It leaves the person’s shared schedule intact.

The first complete journey is **inspect → choose a bottleneck → commit a directed change → plan and work → reflect → judge → accept → see the revised problem**. Support both weekly and fortnightly commitments. A bet can address multiple related problems and include changes to an edge itself.

Gleam is the only initial commitment, weekly by default. Support up to five active or concluding projects. Staged desires and archived commitments can outnumber those slots. Preserve the single morning planning session, existing Monday–Saturday rhythm, personal calendar, outcome history and three work types.

## 3. The product thesis and its “magic”

**The same triangle should explain both why you chose this week’s work and why you changed your mind afterward.**

1. **Six questions are always in reach.** The three corners describe what you can bring to the work. Each side asks how well a pair works together.
2. **A claim opens into its evidence.** A summary turns into the current solution, then into the precise unanswered question and the artifact where it surfaced.
3. **The cost of a decision is visible before you make it.** Previewing a Product change shows which checks it can invalidate and where one hour of observation could prevent a week of misdirected work.
4. **The result changes the project’s memory.** An accepted review leaves a readable difference between the previous understanding and the current one, including an honest account of failure.

The delightful moment is clicking a line between two corners and finding an actual human encounter that changes what you intend to build.

## 4. Who it serves and what they do

| User moment | Job | First useful result |
| --- | --- | --- |
| Founder opening the Mac | Decide what deserves the next hour. | A concrete suggestion with a source, an alternative and a reason to reconsider. |
| Maker after a prototype | Refine a belief about the intended outcome. | A report and spec revision attached to the question tested. |
| Person directing agents | Separate independent work from integration risk. | A graph of needed results, the people or agents working on them and a remaining decision. |
| Product lead preparing a release | Explain what changed for whom. | A claim traceable to a build, behavior and recipient, with uncertainty left visible. |
| Maker deciding whether to continue | Judge changes across several attempts. | A record of accepted improvements, rejected ideas, costs and unresolved constraints. |

One person owns the release decision in v1. People in the triangle are the intended participants, collaborators or audience relevant to that project. Selecting People does not open account settings.

## 5. The working environment

### 5.1 A Mac window with a single center of attention

Use the standard macOS window toolbar with **Projects · Outcome · Day · Week**. Projects opens the last active project, initially Gleam. Put the five-project switcher in a collapsible sidebar. Give the triangle the largest part of the content area. A trailing inspector changes with selection. Keep the project’s root objective and due date in view.

```text
 Projects    Outcome    Day    Week                         History    As of now
 ──────────────────────────────────────────────────────────────────────────────
 ACTIVE 1/5     GLEAM · Weekly · Due Sat 19                THIS WEEK
 ● Gleam        Finish two visits in chat after sign-in.   What’s in the way?
                Keep each job attached to its visit.
 + Project                                                People lose the next
                              Idea / Mind                  step after sign-in.
                             Clear protocol
                                  ●                       1 of 3 continued
                                /   \                     without assistance.
                  Realization /       \ Communication
                    Tested   /         \ Little evidence  [See the session]
                            /   Gleam   \
                           ●─────────────●                Best next hour
                       Product         People             Watch the first click
                      6 cases          3 observed         after sign-in.
                             Experience
                            1 of 3 unaided                 [Draft this bet]
 Ideas
 Archive        Next block · Mon 11 AM                     [Open day]
```

The illustration labels a pre-commit state. Counts are local to their question. The fixture’s Product *baseline* covers six replay cases for the older build. Later candidate replays are different records. Keep version and cohort visible in detail.

**Proposed geometry at 1280 × 820 points.** Allow about 184 points for the sidebar and 350 for the inspector. Give the triangle a square layout region with room around the sides for horizontal text. At narrower widths collapse the sidebar first, then present details in a sheet that retains selection and Back. Keep the triangle and its labels inside the visible region. Provide a six-row outline with equivalent actions at compact widths and for assistive technology.

### 5.2 Always show three anchors

- **Above the triangle:** project selector, durable intent, current objective and next release. Clicking the center returns to the root.
- **On the triangle:** three corners and three labeled, selectable lines. Each has one short finding, such as “2 of 3 resumed” or “No recent test.”
- **Below or beside it:** the next chosen block and the action appropriate to the bet state. Before commitment this may be **Draft this bet**. During the week it becomes **Open bet**. When evidence is ready, show **Review results**.

A persistent status strip should be short enough to leave the graph visible. The first interaction must work without reading a tooltip.

## 6. How it works

### 6.1 The six places to look

Use these names everywhere. The display label **Idea / Mind** maps to the single role `mind`. The label **Product** includes the implementation.

| Hit target | Question at the top of the inspector | Material beneath it | Example next experiment |
| --- | --- | --- | --- |
| Idea / Mind | Do we understand what “finished” should mean? | Current intent, spec revisions, disputed criteria, decisions and rate of resolved questions | Show a two-visit demo and ask which visit should resume. |
| Product | What can we reliably build and ship? | Working capabilities, implementation branches, deployment receipts, reproducible tests and delivery time | Try explicit visit binding across six routing cases. |
| People | Whose experience can we actually learn from? | Intended audience, reachable participants, prior contact and gaps in representation | Arrange a first-use session with someone outside the team. |
| Realization | Does the implementation do what the spec says? | Intended cases beside observed behavior on a named build, failures and missing coverage | Replay two simultaneous visits after a shared login. |
| Communication | Did the person understand what we meant? | Exact words or visual, recipient retelling and misunderstood terms | Ask what they expect after sign-in before showing the next screen. |
| Experience | What did the person actually manage to do? | Behavior, session clips, completion and abandonment under stated conditions | Observe the first action after sign-in without coaching. |

Edges work in both directions. For Communication, the maker can inspect the message that went out and the need they discovered from the reply. For Experience, the person’s behavior can revise Product. For Realization, an implementation constraint can revise the idea. A bidirectional relationship has a single inspector with both directions available.

### 6.2 Reading the geometry

Keep vertex positions fixed. Place Mind above, Product bottom left and People bottom right. Hit areas stay stable across refreshes and between revisions.

- A vertex’s inner area can show accumulated capacity against **its own** declared reference. Show rate separately, with its window and unit. Cap the glyph radius to preserve the text and hit area. When no comparable baseline exists, use an outlined neutral marker with a factual label.
- An edge’s stroke describes the state of its integration check. Solid means current support, interrupted means a known gap, dotted means insufficient or outdated evidence. A text label carries the finding. A changed dependency adds **Recheck** without erasing the prior result.
- The active bet adds a narrow accent ring to selected targets. A draft uses a distinct preview outline. A watch uses a small hollow marker. A directed animation may travel from a changed endpoint to an affected edge once during preview. It conveys impact, never guaranteed improvement.
- Keep capacity, confidence, urgency and selection visually independent. A node with high confidence can have a serious problem. The notch’s blue-to-red clock stays reserved for time.
- Avoid a composite company score. A click opens the numerator, denominator, cohort, source date and a comparison only if meaningful. **Unknown** is a first-class visual state.

### 6.3 How to navigate a shared tree

Clicking a vertex or side opens its current question in the inspector. The same top area always answers **What do we believe? What changed? How do we know?** Three sections follow.

1. **Current answer.** Read the selected hypothesis, corresponding version, constraints and why it was chosen. Expand alternatives or compare an old answer.
2. **Problems and ideas.** Expand the current answer into its required parts, alternative ideas and evidence. Rows use plain verbs such as **Requires**, **Choose one** and **Learned from**. Expand recursively. The selected node stays visible in the triangle; its deeper path appears above the outline.
3. **Artifacts and trials.** Open an actual excerpt, watch the relevant recording moment, inspect a model’s interpretation, or follow the artifact back to the block, issue and bet that created it.

At every depth the maker can draft a bet against the selected question. Opening **Experience → Product** or **Realization → Product** produces the same Product ID, history and current answer. Breadcrumbs and Back retain the route. Show **Also used by Realization** with a jump to that path. Never duplicate an edit because the same child is visible twice.

**What the tree means.** Use **Requires** for owned parts, **Investigates** for local research, **Uses** for a shared dependency and **Source** for a citation. The two edges using Product do so by reference. Product has one owner, Gleam. A dashed highlight can forecast a consequence. **Recheck** needs an actual expired dependency or suspended proof.

**What stays simple.** Keep view options inside the expanded detail. **Essential** shows only deliberately admitted parts. **All project work** reveals retained designs, local experiments and their controls. **Full history** also includes abandoned trials. The triangle always has six places to explore. Keeping an investigation in project memory never adds an extra corner or promotes it to a required part.

### 6.4 One outcome, two ways to follow it

An engineer wants to follow the work down to Friday’s hour. The maker wants to follow a failed prediction down to the participant who contradicted it. Both paths start on the same weekly outcome. They answer different questions.

```text
Projects › Gleam › Experience › Resume › Week ending Dec 19
│
├─ Plan     What did we commit to doing?
│  └─ Friday milestone · Report the first action of three coordinators
│     ├─ Linear G-16 · Integrate and observe recovery
│     └─ Friday in Day · Observe return flow · 2–3 PM
│        └─ Attempt · 55 min · Three first actions recorded
│
└─ Status   What changed our understanding?
   └─ Prediction · 3 of 3 resume unaided
      └─ Trial · Named visit on build 12
         └─ Observation · 2 resumed / 1 opened Tasks
            └─ Source · Same Friday attempt
```

A second week at Resume is another attempt to improve the answer. A milestone is a smaller bet within a week. A scheduled block is a smaller bet about what the maker can get done in a particular hour. Each can be revised or tried again at its own level. A later week can reuse Friday’s evidence without inheriting last Friday’s schedule.

In the expanded node detail, use **Status** and **Plan** as two views of one selected outcome. Keep the node, week selector and breadcrumb in the same place. A plain-language link such as **Collected Friday, 2 PM** jumps between them. Back restores the exact source, selected disclosure and scroll position. Never make the person navigate to another tab and search for the same title.

## 7. Capability specification

### 7.1 Projects opens on the next decision

With no active bet, show the most consequential unresolved question and **Why now?** Cite the observation that changed the assessment. Below it show one recommended action with estimated time, the observation that could reverse it and two alternatives. Let the person choose a different problem directly on the triangle.

With an active bet, show its original prediction, next block, remaining work and outstanding checks. Separate the advisor’s newest suggestion from the committed direction. Late evidence can challenge a bet without silently replacing it. A collapsed list of changes since the last accepted review is reachable from the header.

For an unobserved new project, show its original desire and six answerable questions. Offer the cheapest useful question or observation. A disconnected analytics source reads **No recent data** with the last successful update, never a zero score.

### 7.2 Inspect an integrated problem

**Example path.** Select Experience → Resume after sign-in → Current approach → Interview excerpt. Show the clip starting at the referenced timestamp, what the participant did, what the assistant inferred and the competing interpretation. Show the artifact’s source revision, date, actor and applicable build. Make links openable by keyboard.

At the parent edge, lay out **Expected**, **Observed** and **Still unknown** in reading order. A small sample or an engineer-only demo must carry that qualification. The maker can correct a factual interpretation, link another source or mark a disagreement. The assistant’s prior interpretation remains visible in history.

Expand the tree into a full-width detail view only on an explicit command. The normal inspector reveals a useful discrepancy in one click and its source in two. Returning restores selection, expansion state and scroll position.

#### The Status page changes as you go deeper

At the node, show the accepted explanation and the latest reason to doubt it. Below it, display an ordered list of outcomes with date, change attempted and result. Select a week to freeze that episode’s original prediction beside its latest findings. The first row names what still needs a decision. **Current answer** takes the maker back to the present, even if that week’s approach has been retired.

In Status, open **Experience → Resume → Week ending Dec 19** at the review cutoff. The first screen should answer the question without requiring a trip into the tree.

```text
Resume after sign-in                              Week ending Dec 19 ▾
Status     Plan                                    Candidate · Build 12

Would all three resume without help?                  2 of 3 · Missed
D and E resumed. F opened Tasks.                     [See first actions]

▾ Why did we expect this to work?
  ├─ Make the visit recognizable     Named control   First action missed
  └─ Route to the approved job       6/6 replays     [See binding trial]

  Still untested     Did both visits finish once?     [See pair check]
  Next question      What did F expect to happen?     [Compare explanations]

From Friday · 2 PM observation                       [Open milestone]
```

The decomposition above is the **bet’s reasoning**. Show the explanatory links to the existing problems `x.resume`, `p.bind` and `r.pair`. Do not reparent Product under Resume or infer that the missed first action was caused by the label.

| When I open… | The screen puts first… | The action and its scope |
| --- | --- | --- |
| An unresolved problem | Current question, who is affected, what would resolve it, accepted answer and unanswered children | **Draft this bet** seeds the selected problem. **Refine question** previews a working revision and affected references. |
| A proposed approach | Mechanism, previous answer and competing alternatives under the same question | **Compare** aligns assumptions and required checks. **Try this approach** proposes a trial without replacing the accepted idea. |
| A versioned trial | Candidate build, expected and observed behavior, attempt history, failed cases and conditions | **Repeat test** prepares another attempt against the same criterion. **Change criterion** displays the new protocol separately. |
| An integration obligation | Two or more pinned inputs, their compatibility and the one outcome still required of the combination | **Show missing check** explains what changed. **Plan replay** proposes work against the new tuple. |
| A participant observation | Literal action, task, cohort, time and build, with interpretation below | **See source** opens the cited moment. **Dispute reading** records a competing interpretation with attribution. |
| An artifact | The actual recording, report passage, commit or trace, plus the inputs from which it was produced | **Open original** or **Used by** reveals lineage. An artifact has no completion control. |
| A reviewed finding | Original criterion, verdict, adopted revisions and surviving uncertainty | **Compare with previous** shows the selected changes. **Draft follow-up** carries the unanswered question into Projects. |

**A concrete drill-down.** From the missed prediction choose **See binding trial**. Six per-case results and the approved ID matter here. When only the aggregate is available, display “6/6 reported · individual traces unavailable.” Switch to the pair check. The prior success is labeled **Build 11 · standard order**. Build 12 lacks the full paired run. **Plan replay** opens a suggested block with the build and inputs pinned. Cancel leaves the Calendar untouched. Back twice returns to the original missed prediction.

**A concrete revision.** The maker thinks the words “continue your work” may imply automatic resumption. Open **Compare explanations**. One branch predicts a user will say the job restarts. Another predicts the user can explain the step but will fail to find the control. The next useful test sits under Communication › Expectations. **Draft follow-up** links the old trial to that question. It leaves both branches, the original sample and this week’s delivery visible. Only **Commit bet** creates a future promise.

#### Inspect what the result actually depended on

In **Status**, open **How we got here**. Start with the decision, then disclose the proof. Each row is a navigable read of one history.

| Question | Presentation and behavior |
| --- | --- |
| What were we trying when this opened? | **Original approach** freezes the chosen Idea, required children and investigations at the opening version. Compare another approach without selecting it. |
| What did we actually use? | **Used results** shows the precise returned output, producing Bet and test for each consumed part. Mark a prior-week result **Reused**. Show unconsumed planned work separately. |
| Did we already try something else? | **Attempts** lists dated experiments and their explicit predecessor links. A side rail shows accepted output versions only. Two successors can share a predecessor. A restored selection with no attempt remains a selection event. |
| What did we do differently? | **Plan → Actual steps** marks additions, splits, changes and skipped work. Divergence alone has no effect on the scientific verdict. Offer a deliberate replan. |
| Who still relies on this? | **Used by** lists consumers with the exact pinned version. Expose stale reliance separately from historical reuse. Keep citations under **Mentioned in**. |

For a parent still collecting results, say **No outcome recorded**. A submitted outcome with zero Returns reads **No child results used**. At revision 45 show the proposed binding return with a preview label. At 46 allow **Product → Used results → Approved job ID v5 → Routing replay**. This path must recover the old trace after the next release changes the design.

**Edit without losing the previous idea.** From a selected Problem choose **Try another approach** to author an alternative. A draft does not replace the selected Idea. **Use this approach** previews added, removed and retained child questions and any part that changes to an investigation. It names every open trial whose contract would change. **Break down** asks what the child must answer, whether it is required or investigative, and which section of the current spec or step will receive the result. Offer an inline destination if the first control has yet to be created. Persist through the same operations as the manual core. An essential child must be explicitly demoted before removal.

**Disagree with a result.** Leave ordinary feedback or explicitly **Challenge this proof**. Before committing a challenge, show the exact check, downstream users and what reliance will pause. Follow the source to a criterion, record the diagnosis and choose a repair, a fresh test or a new approach. A retest of unchanged work shows **Reverified**. A new output may show **Improved**. Resolving the note is a separate reasoned decision. It cannot make a dependent result pass.

### 7.3 Compose a bet by changing the triangle

Select a problem and invoke **Draft this bet**. Keep the triangle visible. The inspector becomes an editable statement, prefilled from the selected node and current evidence.

> We think **people lose track of the approved visit after sign-in**. If we **name that visit and bind Resume to its job**, then **three out of three observed coordinators will continue without help**. We’ll check **the first action in each session** and share **the build and findings with the team by Saturday**.

The primary target is **Experience › Resume**. Click Product and choose **Also change → Visit binding**. Supply the distinct routing criterion. Review the highlighted impact on Realization. Choose whether an adjacent edge needs observation, a direct intervention or a recorded rationale for reuse. Additional targets can come from deep in separate branches.

| Role during drafting | Meaning | What the maker must decide |
| --- | --- | --- |
| Primary | Why this bet deserves the cycle | The specific baseline and outcome that would change the decision |
| Also change | A second obligation of this experiment | Its own candidate, prediction and evidence |
| Watch | Something the intervention could damage or render uncertain | What needs rechecking and why |
| Affected | A derived dependency path | Read the explanation, promote to watch or revisit the proposed approach |

**Preview impact** reveals assumed reuse, checks to repeat, estimated work, available human reviews and Calendar capacity. Use plain sentences such as “The previous replay used build 11. This change ships build 12.” The person may remove a co-target before committing. Removing a visible watch cannot erase a real dependency.

**One promise can open several experiments.** The normal surface shows one weekly bet. In **What this commits**, show the target, its selected approach, expected observation and current baseline on each row. Each distinct question opens its own trial. A watch can remain a question. A new attempt on the same problem proposes **Follow up on…** or **Independent trial** with the reason prefilled when known. An experiment on another problem is linked through the finding that motivated it. The user need never type a record ID.

**Commit bet** lives in Projects. Show what will be shared, audience, date, budget and the exact observations that would count. On success pin the bet, return to the triangle and offer **Plan week** or **Find time**. Committing reserves the release promise. Concrete personal hours require placement. An amendment shows the old and proposed claims, asks for the reason and preserves the original for review.

### 7.4 Follow the bet into Outcome, Day and Week

| Destination | Entry from Projects | Return path |
| --- | --- | --- |
| Outcome | Open the selected problem’s working spec, with the experiment and parent edition named. | The saved report appears under the originating problem and current bet. |
| Day | **Find time** highlights the problem’s suggestions alongside existing appointments and all other work. | A chosen date or hour updates the project’s next-work line. |
| Week | **Plan week** shows the release statement above the proposed milestones and dependency graph. | A confirmed plan links each deliverable back to its affected problems. |
| Linear | Open the linked issue or project in its native context. | Refresh status and source version. Retain the maker’s bet even if the issue is closed. |
| Notch | Hover reveals the current task, project, time and one line explaining the target. | Clicking the purpose line reopens the same deep problem and bet. |

**Research.** One text area asks “What did you work on?” The only two block actions are **Reflect** and **Done**. Reflect submits that account, current spec, problem path and authorized material to the selected assistant. Preview the block report and a complete new Markdown spec side by side or as two tabs. Highlight changed passages. Show any newly proposed child or revised hypothesis in context. Repeating Reflect replaces the pending pair. Done saves it once. Pressing Done before a preview prepares it first. Preserve the draft through interruption. The historical account of what was tried and the working target can change before a solution is accepted.

**Day.** At 9 a.m. one **Plan day** cue opens yesterday, today and tomorrow. A left rail occupies about a quarter of the width. Drag proposed one-hour cards to a date’s **Any time** row or an exact hour in the other three quarters. Bring in the maker’s prior selections. Keep one primary milestone per day and three to five total blocks as an editable starting point. Allow generic work. A compact **Confirm** strip summarizes actual writes.

**Week.** Monday is for a demo that exposes a decision. Tuesday combines research with a separate Plan week block. Wednesday through Saturday deliver the selected outcome. Work backward from the latest committed bet and working spec. Keep differences between those versions visible. Show existing Linear tickets to reuse, dependencies, delegate names, parallel branches and the end-to-end integration obligation. A proposed milestone for Friday leaves personal task selection and timing open. Thursday can preselect Friday’s work.

**Calendar.** Free all-day records represent untimed choices. Timed events drive the edge and take their actual start and end from Google Calendar. Moving a block externally updates its card, notch and next-work line after sync. A Calendar move to another day keeps the same experiment identity. Moving across a release boundary prompts a choice about which cycle the work informs. Preserve the external time while that choice is open.

**Always on the Mac.** Launch at login. Between scheduled blocks, hide the glow and reveal the next label on hover. During a block, show three to five words and a click-through glow. With 55–50% remaining blend blue to yellow. At 20% use orange. Red indicates overdue. Clear around menu-bar controls and let the original click reach macOS. After the last open task, fade away and retain hover access. The same behavior applies to every active project.

#### Follow a milestone into Friday without flattening its meaning

**Tuesday · Set the outcome of the work.** In Week, expand the committed outcome. The proposed Friday Linear milestone reads **Report the first action of three coordinators**. Its criterion is a report with three first actions on the same build, including detours. The weekly prediction is three unassisted successes. The milestone can deliver a useful answer either way. Show issue scope, owner, due day and what counts as an adequate report. Confirming this milestone alone uses zero hours of personal calendar time.

**Thursday · Choose a contribution.** Expand the milestone. G-14 and G-15 supply the working build. G-16 still needs a session. Click **Find time** beside G-16. The Day rail proposes **Observe return flow** for one hour. Drop it on Friday’s Any time row or 2 PM slot. Confirm previews one Calendar placement linked to G-16. An assigned teammate’s issues remain visible without becoming personal blocks. If Friday already has that exact block, reveal it instead of proposing a duplicate.

**Friday · Do the hour.** At 2 PM, the notch reads **Observe return flow**. Hover shows “First actions · 3 coordinators · build 12.” Open it to see timing, the linked issue and the question to answer. After 55 minutes press **Done**. A valid immediate state is “Session done · report missing.” The same block can produce a report through its associated work. If this was a Research block, Reflect and Done remain its only block actions.

**Saturday · Read the disagreement.** With the report present, opening any row below should explain why its neighbors can disagree. A visible context link drills into the next row. A level-specific primary action stays local.

| Surface and object | What success means here | What I see in this example | Primary action |
| --- | --- | --- | --- |
| Projects · Weekly bet | The prediction is judged and the maker decides what to retain | Update delivered · primary prediction missed | **Review results** |
| Week · Linear milestone | A usable three-person report is available | Report ready · 3 observations · issue progress shown separately | **Read report** |
| Linear · G-16 | The assigned delivery moved through its workflow | Completed · report attached | **Open issue** |
| Day · Friday | The day’s chosen result can be recapped | First actions captured · next question still open | **Review day** |
| Day · Calendar block | The person concluded the chosen hour | Done · 55 min of 60 | **View result** |
| Status · Behavior trial | The first action met the declared threshold | 2/3 · missed 3/3 | **See first actions** |
| Status · Binding trial | Routing selected the approved job for each case | 6/6 on build 12 · passed | **See replay** |
| Status · Integration | Two complete visits worked together on this build | Full replay missing | **Plan replay** |

**Try the opposite order.** Close G-16 in Linear before attaching the report. Week now says “3 issues closed · report missing.” Attach the report later. It supplies evidence even if the Calendar write is still pending. Marking the appointment Done can never make the recovery test pass. A milestone date change prompts a new scheduling suggestion while existing Calendar appointments stay where the person left them.

**Foresee a second attempt.** If the participant cancels, keep the spent time and the observation shortfall. **Find another hour** creates a separate placement against the same milestone. Moving an unused appointment edits the original placement. A new week tests a new hypothesis against the last review. In all three cases the maker can tell what repeated and what stayed fixed.

### 7.5 Close the week without losing the question

On Saturday, or earlier when the maker is ready, select **Review results**. Lead with the promised communication, actual delivery and observation. Place the prediction beside the observed result. List issues and hours underneath as supporting context.

For each target show a proposed disposition and the exact change it will make. Include **Keep prior answer**, **Adopt candidate** when eligible, and **Decide later**. A watch can remain unresolved. Expose what the user is accepting before the button.

```text
Review · Resume the approved visit                       Due Saturday
Promised    Share the tested build and findings            Shared ✓

Experience › Resume    3/3 expected     2/3 observed      Keep prior answer
Product › Binding      6/6 required     6/6 replayed      Adopt candidate
Product integration    Correct visit on return            Passed
Realization            Full pair replay on build 12       Recheck
Root                   Two visits completed in chat       Still open

What we learned        One person looked in Tasks even after routing worked.
Next hypothesis        Do they expect the job to restart automatically?

                                     [Accept]
```

**Accept** means “record this review as shown.” Above it say **Keep 2 changes · Record 1 missed prediction · 1 check still open**. A **Show decisions** disclosure expands the hour, report and weekly evidence checks, the routing checks and the exact feedback on the root. The user can see what they are attesting to and change a proposed finding before confirming. A skipped or uncertain required check disables the affected adoption and offers to leave it unresolved. No provider signal or agent response can supply that approval.

One manual **Accept** records the maker’s judgment and review. The result view shows the exact heads changed, original claims retained and next open question. Animate the change from Product to both adjacent edges once. Experience shows the observed miss and identifies which validation is outstanding. Communication stays visually stable unless there is new evidence or an explicit dependency. The next hypothesis is available to draft; it has no booked time.

If the maker disputes “2/3,” let them inspect and correct the participant-level classification. A correction needs a source or a labeled personal observation. Regenerate the preview. If a new result arrived meanwhile, retain edits, show the changed rows and require the maker to accept the updated preview. Retry of an already accepted review reopens its receipt.

### 7.6 Compare time and reconsider a solution

Use the **History** control to select a prior release or review. Show the triangle as understood then, its source cutoff and the original recommendation. **Compare with now** highlights changed answers, new questions, retired branches and evidence that expired. A component can be unchanged while a new test makes its prior assessment obsolete.

Select a rejected approach to see which artifacts remain useful and why it was abandoned. **Try another approach** creates a new proposed revision. Historical snapshots stay readable. A failed experiment may leave every vertex the same size while opening a new child question under an edge.

### 7.7 Managing a portfolio of commitments

Switch projects through the sidebar. Each row shows cadence, next release and next reserved time. Selecting a project restores its own focus and working drafts. Mark a release **No block planned** when its next action has no placement. Show **Friday · time open** for date-only work.

A new project starts with a desire, audience, minimum sustainable improvement, first due date and weekly or every-other-week cadence. Preview the next two dates against the shared calendar. New users can stage a one-line idea even with five active slots. Each cycle has one primary bet. A fortnightly project crosses the intervening Saturday with its active bet, spec sequence and evidence intact.

After three consecutive release deferrals, offer to keep the cadence, reduce the commitment or conclude. Ending a project includes a final handoff, portfolio end date, future schedule preview and permanent archive. A missed final handoff remains honestly recorded. Recommitment creates a new period with links back to the prior tree.

### 7.8 Build against this fixture before connecting providers

Use the JSON below as a self-contained scenario. Copy the fenced block into a local fixture resource. It represents an initial snapshot and sequential additions. The initial view contains only records through revision 40. Later observations, proposals and decisions appear when their steps execute. Use a controllable clock. Never let Saturday’s information leak into Monday’s recommendation.

The fixture is a compact **projection trace**. For node `n`, `head` means the committed output `out:n@head`. The initial `idea` text describes the baseline approach. Track current selection separately from that output. `requires` is the ordered UI expansion list. Use the explicit ownership map for reduction and the dependency pins for validity. Entries from the other endpoint of an edge are references. A head change never follows merely from selecting an alternative.

This seed tests user-visible behavior. It is deliberately smaller than an entire scientific journal. The implementation agent can construct a matching test store with the core operations and the proof rules after the JSON. Revision numbers 40–46 are host transaction cutoffs. One can contain many internal receipts.

```json
{
  "schemaVersion": 1,
  "scenario": "gleam-resume",
  "revision": 40,
  "asOf": "2026-12-14T09:00:00-08:00",
  "zone": "America/Los_Angeles",
  "project": {
    "id": "gleam",
    "name": "Gleam",
    "intent": "Let coordinators finish visit work without managing the agent.",
    "root": "root",
    "cadenceDays": 7,
    "cycle": "gleam-2026-12-19",
    "due": "2026-12-19",
    "audience": "Coordinator team",
    "objective": "Finish two approved visits in chat after sign-in without opening Tasks or creating duplicate jobs."
  },
  "vertices": ["mind", "product", "people"],
  "edges": {
    "realization": ["mind", "product"],
    "communication": ["mind", "people"],
    "experience": ["product", "people"]
  },
  "ownership": {
    "root":["mind","product","people","realization","communication","experience","delivery"],
    "mind":["m.finish"],"product":["p.bind"],"people":["u.cohort"],
    "realization":["r.pair"],"communication":["c.expect"],"experience":["x.resume"]
  },
  "essential":["root","realization","communication","experience"],
  "acceptedNeeds": {
    "root@3":["realization@6","communication@2","experience@5"],
    "realization@6":["mind@2","product@11"],
    "experience@5":["product@11","people@1"],
    "communication@2":["mind@2","people@1"],
    "product@11":["p.bind@4"]
  },
  "initialSchedule":[{"id":"w1","type":"research","title":"Observe recovery","target":"x.resume","start":"2026-12-14T11:00:00-08:00","minutes":60}],
  "nodes": {
    "root": {
      "head": 3,
      "question": "Can a coordinator finish both visits from chat alone?",
      "idea": "Coordinate sign-in, resumption and completion in one thread.",
      "requires": ["realization", "communication", "experience"],
      "test": "Observe both visits completed from approval to cleanup without coaching, Tasks or duplicates.",
      "finding": "open",
      "sources": ["intent3", "sessionA"]
    },
    "mind": {
      "head": 2,
      "question": "What counts as a finished pair?",
      "idea": "Each approved visit has one completed job and no pending action.",
      "requires": ["m.finish"],
      "finding": "supported",
      "label": "Completion defined",
      "sources": ["intent3"],
      "confidence": "High for the written definition. User interpretation is open."
    },
    "m.finish": {
      "head": 1,
      "question": "Does sign-in finish a visit?",
      "idea": "Only an explicit per-visit completion counts.",
      "sources": ["intent3"]
    },
    "product": {
      "head": 11,
      "question": "Which approved job can the client continue?",
      "idea": "Recover the current job from the active chat session.",
      "requires": ["p.bind"],
      "test": "Verify the intended job survives closing and reopening its chat.",
      "finding": "mixed",
      "label": "6 replay cases",
      "sources": ["build11", "replay11"],
      "confidence": "Coverage is strongest for single-visit returns."
    },
    "p.bind": {
      "head": 4,
      "question": "What identity survives the sign-in redirect?",
      "idea": "Use the most recently active visit.",
      "alternatives": ["Use the approved job ID", "Ask which visit to resume"],
      "test": "All six routing permutations select exactly the approved job.",
      "sources": ["replay11"]
    },
    "people": {
      "head": 1,
      "question": "Who can show us the first action without training?",
      "idea": "Observe coordinators who have used the old Tasks page.",
      "requires": ["u.cohort"],
      "finding": "mixed",
      "label": "3 observed",
      "sources": ["cohort"],
      "confidence": "Limited to returning users familiar with Tasks."
    },
    "u.cohort": {
      "head": 1,
      "question": "Does the sample cover first-time users?",
      "idea": "Start with returning users and record that limitation.",
      "sources": ["cohort"]
    },
    "realization": {
      "head": 6,
      "question": "Does each approved visit finish on the right job?",
      "idea": "Replay the pair after one sign-in and check the completion records.",
      "requires": ["mind", "product", "r.pair"],
      "finding": "supported",
      "label": "Pair passed on build 11",
      "sources": ["pair11"],
      "confidence": "One scripted order on the baseline build."
    },
    "r.pair": {
      "head": 1,
      "question": "Did both jobs finish once and clear pending actions?",
      "idea": "Compare two approval IDs to final jobs and cleanup records.",
      "sources": ["pair11"]
    },
    "communication": {
      "head": 2,
      "question": "Do people know whether resumption is automatic?",
      "idea": "Say that work continues from chat after sign-in.",
      "requires": ["mind", "people", "c.expect"],
      "finding": "unknown",
      "label": "No retelling yet",
      "sources": ["copy"],
      "confidence": "We have the message and no direct comprehension test."
    },
    "c.expect": {
      "head": 1,
      "question": "What does the recipient think happens next?",
      "idea": "Ask for a retelling before showing the next screen.",
      "sources": ["copy"]
    },
    "experience": {
      "head": 5,
      "question": "What happens when someone returns from sign-in?",
      "idea": "Continue through the current chat prompt.",
      "requires": ["product", "people", "x.resume"],
      "finding": "challenged",
      "label": "1 of 3 unaided",
      "sources": ["baseline", "sessionA"],
      "confidence": "Observed in one small cohort. Cause remains uncertain."
    },
    "x.resume": {
      "head": 2,
      "question": "Can the person resume the intended visit without help?",
      "idea": "Use a generic Resume control.",
      "alternatives": ["Name the approved visit", "Restore the job automatically"],
      "test": "First action continues the intended visit without a hint or detour to Tasks.",
      "sources": ["sessionA", "baseline"]
    }
  },
  "artifacts": {
    "intent3": {"kind":"spec","title":"Completion agreement v3","excerpt":"Two approvals, two final job IDs, no pending actions."},
    "build11": {"kind":"build","title":"Coordinator build 11","excerpt":"Recovery uses the active chat."},
    "replay11": {"kind":"replay","title":"Routing matrix on build 11","excerpt":"Four of six routes passed. The two reversed-order cases failed.","parents":["build11"]},
    "pair11": {"kind":"trace","title":"Two-visit scripted replay","excerpt":"The standard order completed both visits. The reversed order was outside this run.","parents":["build11"]},
    "cohort": {"kind":"roster","title":"Observation scope","excerpt":"Three returning coordinators familiar with Tasks. No first-time users."},
    "copy": {"kind":"message","title":"Instructions","excerpt":"After sign-in, continue your work in chat."},
    "sessionA": {"kind":"transcript","title":"Session A · 00:42","excerpt":"After returning, participant A opens Tasks and asks which visit is active.","parents":["build11","cohort"]},
    "baseline": {"kind":"observation","title":"First actions on build 11","excerpt":"A opened Tasks. B asked for help. C resumed the intended visit unaided.","parents":["sessionA","cohort"]}
  },
  "advice": {
    "id":"advice-40",
    "target":"x.resume",
    "action":"Observe the first click after sign-in",
    "minutes":20,
    "why":"Two causes fit the evidence. Engineers tested routing. The next human action distinguishes discovery from lost state.",
    "reverseIf":"The participant names the right action but the client sends them to the wrong job.",
    "alternatives":[
      {"action":"Fix reversed routing first","minutes":45,"reason":"Known implementation risk. Leaves comprehension unresolved."},
      {"action":"Test the wording","minutes":30,"reason":"Useful if people expect automatic continuation."}
    ]
  },
  "steps": [
    {
      "revision":41,
      "on":"CommitBet",
      "at":"2026-12-14T10:00:00-08:00",
      "selections":{
        "x.resume":"Name the approved visit",
        "p.bind":"Use the approved job ID",
        "product":"Restore the named visit using its approved job ID."
      },
      "science":[
        {"id":"B-resume","problem":"x.resume","purpose":"improvement","baseline":2,"check":"3/3 unaided first actions"},
        {"id":"B-product","problem":"product","purpose":"improvement","baseline":11,"parts":["p.bind"],"check":"Same job when chat reopens"},
        {"id":"B-bind","problem":"p.bind","purpose":"improvement","baseline":4,"forParentBet":"B-product","check":"6/6 routes correct"}
      ],
      "bet":{
        "id":"b17",
        "baseline":40,
        "title":"Resume the approved visit",
        "mechanism":"Name the visit and bind the action to its approved job ID.",
        "targets":[
          {"id":"x.resume","role":"primary","from":2,"expect":"3 of 3 resume the right visit unaided"},
          {"id":"p.bind","role":"also","from":4,"expect":"6 of 6 routes select the approved job"},
          {"id":"realization","role":"watch","from":6,"expect":"Repeat the full two-visit replay on the candidate build"}
        ],
        "humanMinutes":240,
        "reviews":2,
        "promise":"Share the tested build and findings with the Coordinator team.",
        "due":"2026-12-19"
      }
    },
    {
      "revision":42,
      "on":"SaveReflection",
      "at":"2026-12-14T11:55:00-08:00",
      "unit":{"id":"w1","type":"research","title":"Observe recovery","minutes":60,"actualMinutes":20,"target":"x.resume"},
      "artifacts":{
        "raw1":{"kind":"account","title":"Monday account","excerpt":"The person paused on Resume. They asked which visit they would return to."},
        "report1":{"kind":"report","title":"The active visit is unclear","excerpt":"The pause preceded a click. The routing code alone cannot explain the pause.","parents":["raw1"]},
        "spec1":{"kind":"spec","title":"Release spec v1","excerpt":"Name the intended visit before activation. Keep the original first-action test.","parents":["report1","intent3"]}
      }
    },
    {
      "revision":43,
      "on":"ConfirmPlan",
      "at":"2026-12-15T15:00:00-08:00",
      "addOwnership":{"delivery":["report"],"report":["hour"]},
      "science":[
        {"id":"B-week","problem":"delivery","purpose":"investigation","investigations":["report"],"check":"Share the tested build and findings"},
        {"id":"B-report","problem":"report","purpose":"investigation","forParentBet":"B-week","investigations":["hour"],"check":"Report three first actions on the same build"},
        {"id":"B-hour","problem":"hour","purpose":"investigation","forParentBet":"B-report","check":"Capture three first actions within this session"}
      ],
      "milestones":[
        {"id":"M17","provider":"linear","scientificBetId":"B-report","title":"Report the first action of three coordinators","due":"2026-12-18","issues":["G-14","G-15","G-16"],"unitIds":["w2","w3","w4"]}
      ],
      "days":[
        {"date":"2026-12-16","milestone":"Route the correct visit","units":["w2"]},
        {"date":"2026-12-17","milestone":"Show which visit resumes","units":["w3"]},
        {"date":"2026-12-18","milestone":"Observe three first actions","units":["w4"]}
      ],
      "issues":[
        {"id":"G-14","target":"p.bind","title":"Bind the approved job","blocks":["G-16"]},
        {"id":"G-15","target":"x.resume","title":"Name the visit in chat","blocks":["G-16"]},
        {"id":"G-16","target":"realization","title":"Integrate and observe recovery","blocks":[]}
      ],
      "placements":[
        {"id":"w2","type":"execution","title":"Bind approved job","issueIds":["G-14"],"start":"2026-12-16T11:00:00-08:00","minutes":60},
        {"id":"w3","type":"execution","title":"Name the visit","issueIds":["G-15"],"date":"2026-12-17","minutes":60},
        {"id":"w4","scientificBetId":"B-hour","type":"execution","title":"Observe return flow","issueIds":["G-16"],"start":"2026-12-18T14:00:00-08:00","minutes":60}
      ]
    },
    {
      "revision":44,
      "on":"RecordRun",
      "at":"2026-12-17T16:00:00-08:00",
      "artifacts":{
        "build12":{"kind":"build","title":"Coordinator build 12","excerpt":"Named Resume control uses the approved job ID.","parents":["spec1","build11"]},
        "replay12":{"kind":"replay","title":"All six routes select the approved visit","excerpt":"6/6 passed, including both reversed orders. Scope ends at correct routing.","parents":["build12"]}
      },
      "issueState":{"G-14":"completed","G-15":"completed","G-16":"in progress"},
      "work":[{"unit":"w2","actualMinutes":55},{"unit":"w3","actualMinutes":50}]
    },
    {
      "revision":45,
      "on":"PrepareReview",
      "at":"2026-12-19T16:00:00-08:00",
      "artifacts":{
        "integration12":{"kind":"trace","title":"Product integration","excerpt":"Closing and reopening the chat restores the same job. The full two-visit completion and cleanup replay is pending.","parents":["build12","replay12"]},
        "observed12":{"kind":"observation","title":"First actions on build 12","excerpt":"Three returning users in a new session group. D and E resumed the intended visit. F opened Tasks.","parents":["build12"]},
        "delivery12":{"kind":"receipt","title":"Team update delivered","excerpt":"Tested build and both findings shared with the Coordinator team.","parents":["observed12","replay12"]}
      },
      "issueState":{"G-16":"completed"},
      "work":[{"unit":"w4","run":"run-fri","actualMinutes":55,"source":"observed12","status":"done"}],
      "milestoneResult":{"id":"M17","label":"Report ready","source":"observed12","count":3,"of":3},
      "proposedScience":[
        {"bet":"B-hour","source":"observed12","check":"pass","usedReturns":[],"settle":"complete-investigation","return":{"id":"R-hour","to":"step:observe@1","use":"evidence"}},
        {"bet":"B-report","source":"observed12","check":"pass","usedReturns":["R-hour"],"settle":"complete-investigation","return":{"id":"R-report","to":"step:report@1","use":"evidence"}},
        {"bet":"B-week","source":"delivery12","check":"pass","usedReturns":["R-report"],"settle":"complete-investigation"},
        {"bet":"B-bind","source":"replay12","check":"pass","usedReturns":[],"settle":"accept","candidate":"p.bind@5","return":{"id":"R-bind","to":"step:bind@1","use":"part","result":"p.bind@5"}},
        {"bet":"B-product","source":"integration12","check":"pass","usedReturns":["R-bind"],"settle":"accept","candidate":"product@12","acceptedNeeds":["p.bind@5"]},
        {"bet":"B-resume","source":"observed12","check":"fail","usedReturns":[],"settle":"reject","candidate":"x.resume@3"}
      ],
      "review":{
        "id":"review-17",
        "hash":"preview-45-mixed",
        "delivery":"fulfilled",
        "decisions":[
          {"id":"p.bind","verdict":"supported","action":"adopt","head":5,"source":"replay12","idea":"Bind by approved job ID."},
          {"id":"product","verdict":"supported","action":"adopt","head":12,"source":"integration12","idea":"Restore the named visit using its approved job ID."},
          {"id":"x.resume","verdict":"contradicted","action":"retain","head":2,"source":"observed12"},
          {"id":"realization","verdict":"untested","action":"defer","head":6,"source":"integration12"},
          {"id":"root","verdict":"inconclusive","action":"retain","head":3,"source":"observed12"}
        ],
        "next":"Ask a returning user what they expect after sign-in, then observe the first click."
      }
    },
    {
      "revision":46,
      "on":"AcceptReview",
      "at":"2026-12-19T16:30:00-08:00",
      "reviewId":"review-17",
      "previewHash":"preview-45-mixed",
      "headsChanged":{"p.bind":5,"product":12},
      "recheck":["realization","experience","root"],
      "newLabels":{"product":"6 of 6 routes","experience":"2 of 3 unaided","realization":"Recheck build 12"},
      "reviewsUsed":1,
      "rootFeedback":["review-17"],
      "approvedScienceFrom":45,
      "suggestedTarget":"c.expect",
      "proposal":{
        "why":"F opened Tasks even though the routing cases passed. The message has no retelling test.",
        "hypothesis":"Returning users may expect automatic continuation.",
        "basis":["observed12","copy"],
        "test":"Ask a new participant what they expect after sign-in, then observe the first action.",
        "branches":[
          {"if":"Expects an automatic restart","target":"c.expect","action":"Test a more explicit explanation"},
          {"if":"Explains the action but opens Tasks","target":"x.resume","action":"Investigate discoverability"}
        ],
        "caveat":"Asking first may prime behavior.",
        "status":"proposed",
        "placements":[]
      }
    }
  ]
}
```

**Fixture conventions.** Undecorated leaf findings default to unknown until a test states otherwise. Treat the sample’s illustrative titles as local content. For a transcript reference, open its supplied excerpt at the displayed marker. Play media only when media exists. The release spec excerpt stands in for a full Markdown document in this fixture. Show source scope and a short sample badge in the development build.

Use one stateful in-memory repository that can start at any listed revision. Load 40, apply the recorded deltas up to the selected revision and derive the read models. Apply the chosen trial Ideas at 41. Preserve the older committed outputs until 46. A finding visible in a preview cannot advance a head. After acceptance update source bindings on adopted heads, preserve old revisions and read the observed group separately from the prior group. Human work totals 180 of 240 minutes for the illustrated runs. One consequential review has been spent. This fixture charges for approval only. Preview is free.

**How to play the hierarchy.** At 40, `w1` is already on Calendar. At 42 update that unit rather than creating a second one. At 43 create the local report and hour questions and their destinations before opening the three investigative Bets. The milestone can draw from all three issues. Only `w4` collects the first actions. Earlier implementation sessions contribute through recorded steps and provider links. At 45 read `run-fri` from either Plan or Status. All citations of `observed12` share one observation group. The figures are 3 actions reported out of 3 requested and 2 successful actions out of 3 observed. Merge issue-state deltas by ID.

**What changes at Accept.** Simulate `proposedScience` in order at 45. Show the plan without publishing it. At 46 apply that exact preview once. Each row stands for record Outcome → human check → settle → optional Return. The two accepted outputs replace their prior heads. The rejected candidate stays inspectable. The investigation rows close without producing improved output versions. Compute freshness through the explicit `acceptedNeeds` reverse index. The next proposal is unbooked. Derive **Used results** from `usedReturns` only.

**Seeding the live contract tests.** Materialize the initial roles with one child owner each, named criteria, return routes and prior accepted records for dependencies, using the earlier build’s narrower checks. Create the root Idea with the three owned edges as parts. The Product Idea requires binding. Edge-specific local probes may be investigations. The edge candidates declare their exact sibling Needs. Seed prior acceptances through the reducer in prerequisite order. The compact fixture omits those historical operations, so treating its integer heads as imported baselines would fail the acceptance guard. Use follow-up origins with prior same-Problem references for the three changes, initial origins for new investigative scopes and explicit reasons. Use synthetic immutable excerpts and checks only in a disposable test store. Compare outputs by logical identity and cutoff, independent of generated internal receipt numbers.

**Additional states derived from the same seed.** Set a source to unavailable to exercise redaction. Add a counter-observation with a newer revision to exercise review conflict. Remove all observations to exercise an unassessed project. Move w2 by an hour to exercise Calendar reconciliation. Clone a project only under distinct IDs for the five-slot and biweekly tests. None of these variations belongs in the first-run data of a real installation.

## 8. Extended capabilities

After the first complete review, expand the advisor’s context through permissioned adapters. Prioritize the source that would answer the most consequential unresolved question. A deployment adapter helps Realization. A session excerpt can change Experience. A recipient’s explanation can change Communication. An integration’s absence must be visible in the diagnosis.

Later versions may project a triangle inside a specific product area, compare two candidate interventions side by side, or show which types of past advice held up. Preserve the current problem ID and breadcrumbs if local triangles are introduced. Stable navigation and legible feedback are prerequisites for visual complexity.

## 9. A representative authoring workflow

Use the following sequence as a single recording script. Each frame describes a real transition the implementation must support. A passing demo lets the reviewer explain why the week changed direction without being coached through the graph.

| Frame | Maker action | What must be visible | Underlying operation |
| --- | --- | --- | --- |
| 01 | Open Projects on Monday. | One Gleam project, Saturday outcome, all six hit targets, Experience at 1/3, next suggested observation and why now. | `Triangle(gleam,40)` |
| 02 | Click Experience. | Expected continuation beside actual first actions. A visible path into Resume and the source session. | `NodeDetail(experience)` |
| 03 | Open Resume, then Session A. | Original statement and 00:42 locator. The interface distinguishes the observed detour from the assumed cause. | `NodeDetail(x.resume)`, `Artifact(sessionA)` |
| 04 | Return to the problem and draft the bet. | An editable prediction of 3/3 and the baseline. | Local draft plus `Impact` |
| 05 | Add Product › Visit binding. | A second criterion for six replay cases. Realization and Experience light up as affected. Communication receives no automatic change. | Two target IDs, a watch and deduplicated paths |
| 06 | Commit from Projects. | The bet is pinned with promised message, remaining work allowance, two reviews and Saturday due date. | `CommitBet` → 41 |
| 07 | Complete Monday’s observation and Reflect. | Original account, report and revised spec. Return to Experience to see the report attached. | `SaveReflection` → 42 |
| 08 | Confirm Tuesday’s plan. | Two parallel changes feeding one integration ticket. Wednesday timed work and Thursday date-only work appear once. | `ConfirmPlan` → 43 |
| 09 | Open a work block from the notch. | Correct project, visit-binding target, issue and current candidate. After recording the test, the new 6/6 label is identified as a candidate observation. | `RecordRun` → 44 |
| 10 | Inspect the new user observation. | The tested build has 2/3. The old 1/3 and the original goal of 3/3 are separately labeled. | `PrepareReview` → 45 |
| 11 | Open the proposed judgment and press Accept once. | Two solution changes, the missed Experience criterion, missing full replay, fulfilled communication and root still open. | `AcceptReview` → 46 |
| 12 | Compare with Monday and open the next suggestion. | The old snapshot is recoverable. The next question begins at Communication › Expectations. It is ready to consider, with no scheduled hours. | `History`, `NodeDetail(c.expect)` |

The fixture’s initial advisor suggestion is to observe. The maker can choose a broader bet that includes the observation and the implementation. Preserve this difference so a later review can tell what the advisor recommended and what the person chose.

## 10. Four examples that reveal the product

### A. The product gets faster while the experience deteriorates

More builds ship and the effort to change a feature falls. New session recordings show more people backing out. Product can gain capability while Experience becomes challenged. Selecting either reveals the relevant unit, period and source. The application has to preserve that disagreement.

### B. The problem is on the line

Product, Mind and People hold steady. The maker tests a clearer explanation of where to resume. Recipients can now explain the next action. Commit and review this entirely within Communication. A separate observation is needed to determine whether actual completion improved.

### C. A new constraint invalidates an old answer

The maker changes the requirement from one visit to two. The system keeps the established single-visit test and shows its scope. Realization needs a pair replay. Experience needs a two-visit observation. The user can see what remains useful without rediscovering the old implementation.

### D. The maker runs out of reviews before running out of work

One participant is available before Saturday. Cue offers one joint session that first asks the person to explain the flow and then observes their first click. The maker can assess Communication and Experience in the same encounter. The two observations have different criteria and share a session reference. The advisor discloses that the question could prime the participant and suggests a fresh unprompted session before a stronger claim.

## 11. Conceptual model

### 11.1 The seam between the two implementation agents

The core owns the meaning of a revision, operation and eligibility rule. The client owns presentation, focus, draft editing, layout and navigation. Both repositories expose these same operations. Names below are pseudocode for Swift implementation.

```swift
protocol ProjectsRepository: Sendable {
    func read(_ query: ProjectQuery) async throws -> SnapshotEnvelope
    func preview(_ request: PreviewRequest) async throws -> PreviewEnvelope
    func send(_ command: ProjectCommand) async throws -> CommandReceipt
    func changes(since cursor: ChangeCursor?) -> AsyncStream<ProjectChange>
}
```

`read` carries a query from core §11, project ID, optional as-of revision and path. `preview` handles draft impact or review preparation with a base revision and local draft generation. It never commits a choice. Preparing a durable review from submitted evidence uses the separate `PrepareReview` command. `send` carries the exact core command envelope. A receipt has a host watermark, underlying scientific receipt references, pending effects and the affected projections to refresh. Changes can invalidate a specific node or a plan window.

| Read model | Minimum fields the client must receive |
| --- | --- |
| Project summary | ID, intent, active period, cadence, current cycle, due date, state, upcoming placement, selected proposal or bet |
| Triangle | Snapshot revision, root, exactly three role-addressed vertices and three endpoint-addressed edges, advisor selection, active targets, changed IDs, source coverage |
| Part | Stable ID, label, displayed question, accepted solution reference, short finding, measurement and comparison window, confidence rationale, freshness, discrepancy, affected paths |
| Problem tree | Problem ID, selected idea revision, requirement groups with child IDs, alternates, ordered source IDs, current bet links, unresolved questions and revision trail |
| Experiment detail | Commitment ID and scientific Bet ID, role, authoritative fields, planned reduction, pinned checks, actual Returns, independent outcome and settlement, prior attempts, live reliance and available actions |
| Artifact | Kind, human title, exact excerpt or media locator, lineage, scope, source permissions, revision and retrieval state |
| Impact preview | Draft generation, base revision, targets and watches, changed aspects, checks to repeat, assumptions for reuse, estimated work and review limits |
| Judgment preview | Review ID, opaque hash, exact protocol, delivery state, target verdicts, permissible actions, proposed head changes, root consequence, next hypothesis |
| History | Revision pair, old and new claims, accepted and rejected changes, author, time, provenance, target paths and evidence cutoff |

In production the fixture’s artifact strings become accessible references. Both repositories return the same typed unavailable-source result when an excerpt cannot be shown. A view must never branch on fixture mode to simulate success. The fixture host can supply a scenario picker and an injectable clock outside the production view hierarchy.

#### Rendering specialized instances

Resolve a typed instance from the repository using `InstanceDetail`. A route carries project, problem path, selected outcome, as-of revision, unit, facet and optional source anchor. Preserve a return path across Week, Day, Status and the source viewer. A role supplies a title, primary result, leading evidence, available actions and child links. The shared shell supplies navigation, history, refresh state and accessibility.

Keep a small registry of role-specific SwiftUI renderers. A milestone renderer receives an integration criterion and issue breakdown. A session renderer receives a placement, remaining time and work type. A trial renderer receives a baseline, candidate and findings. The geometry layer accepts stable IDs and labels. It has no provider switches. The view displays only actions the core offers for that role and revision. Unknown schema versions open a read-only summary with the subject, provenance and an update notice. An unfamiliar role must never fall back to a generic Done action.

**Extension test.** Add a message-retelling trial that shows a participant’s actual words beside the intended meaning. Supply the role’s evidence policy, read projection, compact row, detail renderer and fixture. Start it under Communication, choose an hour in the existing Day view and use the same historical navigation and review. A new Calendar event type, Linear status, triangle shape or global experiment form would indicate the abstraction leaked.

### 11.2 State owned by the Mac

| State | Values and transition rule |
| --- | --- |
| Project | Selected ID, cycle and live or historical revision. Switching saves local drafts per project. |
| Canvas | Root, vertex, edge or preview selection. Hover is temporary. Keyboard focus and persistent selection are separate. |
| Inspector | Summary → problem path → artifact or trial. Back pops one path segment. Escape dismisses the top transient surface. |
| Draft | Editing → calculating impact → ready → committing → committed or conflict. Apply only the reply matching the most recent generation and base snapshot. |
| Review | Loading → proposed → edited → refreshed preview → accepting → receipt. Disable repeat submission while in flight. Recover by command ID after interruption. |
| Remote state | Last known, refreshing, pending write, conflict or access lost. The local state and the external receipt remain distinguishable. |

Keep the selected project ID, selected problem ID, breadcrumb path, revision and active bet addressable together. Use stable IDs for SwiftUI identity. Do not use array positions, layout coordinates or displayed titles to identify what a click edits. When an accepted revision retires the selected problem, show its successor or the nearest surviving parent with an explanation.

### 11.3 What happens when data changes

1. Load the latest coherent local projection immediately. Refresh permitted sources in the background. If no cached project exists, render the six questions and an explicit loading state.
2. Consume updates by project and revision. Replace related labels, sources and counts in one UI transaction. Preserve focus while a detail view refreshes.
3. Cancel superseded reads or discard their results. A response for a previously selected project cannot repaint the next project’s panel.
4. If a connector is offline, keep the last observed date and a retry path. Distinguish unavailable evidence, no observation and a measured zero.
5. Recompute the impact preview after new evidence or a conflicting provider edit. Keep the maker’s typed edits. Highlight changed assumptions before enabling commitment or acceptance.
6. An accepted local revision stays visible while an external write retries. Recovery must reuse its command ID. A completed review must not post the release or send a message.

### 11.4 Rendering choices

Use SwiftUI for labels, controls, inspector and accessibility. Draw the triangle from a shared geometry model. A Canvas or Shape suffices for the first complete interaction. Metal may supply a restrained surface treatment, shader-based line emphasis and the brief propagation cue. The same geometry defines visible positions, pointer hit paths and accessible equivalents.

Give vertices at least a 44-point hit diameter and each line a 24-point invisible hit corridor. At a corner the vertex wins; the middle portion belongs to the edge. The text label activates the same target. Geometry never moves on hover. Hover emphasis is reversible. A proposed change looks provisional, and accepted changes briefly trace affected paths before settling. Disable animated travel under Reduce Motion. When backgrounded, avoid an idle continuous render loop.

## 12. Experience requirements

### Essential qualities

- **Immediate orientation.** A maker can name the objective, current constraint and next proposed action from the initial screen.
- **Direct inspection.** Every vertex and edge leads to an actual question, current answer, evidence and deeper problems.
- **Honest uncertainty.** Distinguish observed effects, imagined explanations, predictions and accepted decisions. Label sample sizes and observation conditions.
- **Continuity.** The same action is recognizable across Projects, a Markdown spec, a Linear issue, a calendar event and the notch.
- **Human authorship.** The maker can disagree with the suggestion, commit an alternative, keep only part of an intervention or defer judgment.
- **Calm motion.** Motion explains selection and dependency changes. Color alone never carries a verdict.

### Acceptance scenarios

Run the same scenarios against the fixture repository and against the real core seeded from the fixture. Add live-provider checks only where a real Calendar or Linear effect is the subject of the test.

| Scenario | Observable criterion |
| --- | --- |
| Select all six parts | Pointer, keyboard and VoiceOver expose the same six named actions, current findings and explicit root reset. |
| Inspect a shared vertex | Both edge paths reach the same Product revision. Back retains the incoming path. |
| Ask why now | The next action cites a source, time estimate, competing action and reversal condition. The maker can choose another target. |
| Preview an intervention | Selecting Product highlights both relevant integrations. A watch has different semantics from an improvement target. Cancel restores the exact prior snapshot. |
| Commit once | Double submission or a lost response produces one bet, the same pinned baseline and one release promise. |
| Test a pure edge bet | An explanation change can be reviewed even if none of the three vertex solutions changes. |
| Navigate the same hour from both sides | Friday’s milestone and the observed trial lead to the same attempt ID, evidence and 55 minutes. Back restores the originating path. |
| Read conflicting outcomes | Show the fulfilled report milestone, closed issue, done session, failed behavior prediction and missing pair replay simultaneously. Each primary action matches its role. |
| Add a role | The retelling renderer shows its own evidence and action. Older clients can navigate its read-only summary and cannot complete it through the session action. |
| Replace an approach | Inspect a new Idea, select it, then restore the prior selection. Both changes are visible even if the maker never starts work. No output version advances. |
| Compare planned and actual | Three child attempts produce one consumed Return. History shows all three. Used results opens only the producer of the consumed one. |
| Challenge proof | A targeted challenge suspends only the affected reliance paths. A general comment on the same problem leaves them available. |
| Inspect an unavailable source | Show the access gap, scope and last permissible observation. No invented excerpt or automatic success. |
| Reflect twice | The active block retains one pending report/spec pair, with the newest input. Done links exactly one pair to the intended project. |
| Preserve the source of time | A Thursday date-only card becomes one timed event. An external Calendar move updates the notch without changing bet identity or duplicating a ticket. |
| Complete a delegated task | The Linear issue can be done while the root is unresolved. The relevant integration check stays visible. |
| Accept mixed results | Only Product and binding advance. Both adjacent edges carry recheck state. Experience also shows 2/3 against 3/3. Communication has its prior head. Root has one new feedback entry and the same accepted answer. |
| Reopen Monday | A historical view at revision 40 cannot know about build 12. The current view can explain the difference. |
| Hit a stale review | The previously prepared preview cannot overwrite new evidence. Edited rationale survives refresh. |
| Switch during loading | A late answer for Gleam cannot replace another project’s evidence or draft. |
| Cross the fortnight midpoint | Two calendar weeks share one project bet and one spec sequence. Capacity remains one morning ritual and one day plan. |
| End a project | A recorded handoff stops that cadence, frees a slot on the chosen end date and retains the graph for inspection. |

### Delivery priorities

| Slice | User-visible milestone | How to demonstrate it |
| --- | --- | --- |
| 1 · Understand | Explore a real question from the triangle to its original artifact. | Frames 01–03 against revision 40, all six parts reachable. |
| 2 · Decide | Set a multi-target bet with visible consequences. | Frames 04–06, including a canceled alternative and a watch. |
| 3 · Do the work | Trace one research block and one execution block across the calendar and graph. | Frames 07–09, including a moved appointment and a report version. |
| 4 · Learn | Keep the successful change, retain the failed hypothesis and choose the next question. | Frames 10–12, including a stale review and historical replay. |
| 5 · Connect | Replace the fixture repository and validate the same interactions with actual persistence and provider adapters. | Run both suites and compare normalized receipts, heads, deadlines, evidence and screenshots. |

Confirm these behaviors on a notched Mac and on a plain external display. Use screenshots for information hierarchy and short recordings for interactions, hit testing, motion and actual refresh. The strongest test is a maker explaining the decision and the remaining uncertainty after reviewing the screen without coaching.

## 13. Implementation decisions and boundaries

**Proposed ownership.** The core agent owns state transitions, evidence eligibility, graph traversal, versioning, provider reconciliation and query semantics. The full-stack agent owns the native app shell, repository adapter, view models, launcher, source-detail rendering, provider setup, refresh feedback and end-to-end tests. Both own contract parity. Interface names are proposed and should map to existing types in the app checkout where available.

**Start in parallel.** Use the fixture and query contracts first. Build the stateful repository and the live adapter behind the same interface. Simulate failures by injecting effects or typed errors at the boundary. No backend dependency should block designing the six inspectors or testing the accept sheet.

**Cutover.** Load the seed into a disposable local core. Compare snapshots 40, 43, 45 and 46 with fixture outputs after normalizing generated IDs and timestamps. Verify command retries, changed-source handling and historical reads. Swap the repository at composition time. Then exercise a controlled Google Calendar and Linear project with tester-selected data. Synthetic evidence never enters a user’s real Gleam project.

**Migration.** Existing users see their current project, scheduled hours and spec history on first open. Map each existing project to an unresolved triangle. Surface known information under the affected questions and let the person link ambiguous records. Start with unknown findings until evidence supports a stronger statement.

**Contract boundary.** Use the nine scientific operations and judgment rules from the companion’s §11, aligned with *Recursive Scientific Engineering: Functional Core v0.8*. New display roles compose those operations. Only a deliberate contract revision can change what counts as an accepted output, a valid Return or a historical reference.
