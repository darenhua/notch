# Cue Projects: Functional Core Specification

**Product:** Cue for macOS  
**Status:** Target design · contract v1 · reconciled with the supplied scientific core  
**Purpose:** Give a maker and their agents a durable, inspectable account of what they are trying to change, why they chose an experiment, what happened and which understanding survives it.  
**Companion:** [Projects, interaction and integration specification](02-projects-experience.md). Its §7 includes the shared Gleam fixture. All Gleam observations, numbers and identities in both documents are illustrative.

**Implementation path** · Read §6 for the data model, §9 for the exact mixed-result transaction and §11 for legal writes. Use §12 as the test plan. The companion’s §7.8 provides the same example as machine-readable data.

## 1. Explain it to someone

### One sentence

Each project is an idea about how to solve a problem, and each week's commitment is a test of a specific change to that idea.

### One minute

A maker wants coordinators to finish visits in chat. The software works in an engineer's demonstration. In an observed session a coordinator still opens Tasks after signing in. The maker needs to know whether the product lost the job, the explanation gave the wrong expectation, or the person could not see where to continue.

Cue keeps these as different questions. It attaches a claim to the particular version, people, conditions and evidence that support it. The maker chooses a bottleneck and predicts what a change will do. Tickets, hours, prototypes, research reports and user observations all refer back to that choice.

At review the maker might keep the new job binding, reject the new explanation and decide to observe another user. Cue remembers all three decisions. Next Monday it can explain what changed and which question is now worth an hour.

### A concrete example

A team adds **Resume visit** to a sign-in recovery flow. The button routes correctly in six replay cases. Two of three coordinators find it without help. The prediction was three of three. The new routing behavior can become the accepted Product implementation. The Experience hypothesis missed its criterion. The root claim that a coordinator can complete the whole journey still needs an end-to-end observation.

A single **Accept** commits that mixed judgment. The old implementation, original prediction, missing evidence and next hypothesis remain retrievable.

## 2. Scope and intent

This is the normative behavioral contract for the first Projects core. It covers the problem and idea graph, experiment lifecycle, evidence, judgment, time, work and review budgets, projections, agent proposals, durable writes and migration. The companion owns the Mac experience. This pair supersedes the earlier Projects list as the primary interaction and refines the earlier calendar, planning and reflection specifications.

The initial deployment is local to one Mac. A person can hold up to five active or concluding projects. Gleam is the initial weekly project. A weekly or every-other-week release cycle has one primary bet, potentially spanning many targets. Weekly planning occurs even during a two-week experiment. Generic calendar work remains possible.

### Sources and decisions

*Intent Realization — Spatial and Temporal Recursion Under Incomplete Intent* supplies the improvement model. The supplied *Recursive Scientific Engineering: Functional Core v0.8* (proposed manual prototype, §§1–9) supplies the manual operations, exact references, acceptance guard and persistence rules. The company notes supply the triangle and the advisor. Cue adds a native interface, project commitments, role-specific views and provider adapters.

Three decisions reconcile the sources.

1. **One owner, many consumers.** The triangle is a projection. It draws shared dependencies while the underlying ownership tree has a single parent per Problem.
2. **One promise, several precise experiments.** The maker sees one weekly bet. Internally each scientific Bet belongs to one Problem and pins exactly one Idea. A multi-target review is an explicit batch.
3. **One scientific vocabulary, different working experiences.** A milestone, a one-hour block and a trial can all be bounded Bets. Their checks, controls and effects differ. The domain stays usable with no assistant, account, scheduler or network.

Capitalized names in this spec refer to the scientific records. “Weekly bet” in the product refers to the maker's commitment. The host calls this a `Commitment` and groups its scientific Bet IDs without collapsing them.

## 3. The product thesis and its “magic”

**An hour of work can change a product, teach us something about a problem, or do both. The system should be able to say which happened.**

Four properties make that credible.

1. **A shared question has one identity.** Two teams inspecting Product through different edges reach the same current version. They can still disagree about whether it works in their context.
2. **An experiment has a memory.** A Friday review can reconstruct what the maker knew when they committed on Tuesday, even if the spec, schedule and software have changed since.
3. **An unsuccessful attempt can improve the next decision.** Retaining the old implementation can accompany a substantial revision to the problem or decomposition.
4. **A parent earns its claim.** Every decomposed improvement needs a check of integrated behavior on the specific combination being accepted.

The practical test is whether the maker can ask “Why are we still working on this?” from any calendar block and reach the exact discrepancy, prior attempt and observation that explain it.

## 4. Who it serves and what they do

| Actor | Reads | Can contribute | Decision boundary |
| --- | --- | --- | --- |
| Maker | Intent, candidates, failures, costs, actual effects | Scope, observation, commitment, verdict, next hypothesis | Owns the bet and changes to accepted understanding. |
| Research assistant | Explicitly scoped context and prior versions | Competing explanations, discriminating tests, spec editions | Produces proposals with provenance. |
| Planning assistant | Accepted direction, unresolved work, time and review capacity | Dependency graph, schedule, delegated work | Writes the changes explicitly confirmed in the planner. |
| Execution agent or human | Pinned problem, approach, test and resource allowance | Candidate artifact, trace, observed failure, costs | Can finish work and submit evidence. |
| Advisor | As-of snapshot, evidence coverage, open choices and budget | Ranked next actions and conditions that would change the ranking | Advice remains inspectable and reversible. |
| Mac client and connectors | Typed projections and committed effects | User commands, Calendar placements, Linear facts and source revisions | Providers are authoritative only for the fields they own. |

## 5. The working environment

### 5.1 One pure reducer, one narrow boundary

```text
SwiftUI / CLI                       Optional advisors and provider adapters
    │ approved action                       │ drafts, facts, remote receipts
    └───────────────── Cue host ─────────────┘
                        │ explicit data operations
                        ▼
    apply(state, command, expectedVersion, commandId)
       → {nextState, created, affected, receipt} | {error, details}
                        │
             immutable records + current pointers + journal
                        │
                        ▼
     scientific reads → role-specific projections → Mac views
```

The reducer has no clock, network, model, solver, recommendation policy or autonomous side effects. It validates explicit input. It cannot decide that a hypothesis is promising, execute a trial, infer a result or declare a test passed. The same command and prior state must produce the same records on a disconnected machine. Preallocate IDs deterministically or include them in commands. Supply timestamps as facts.

The host obtains source material, prepares proposals, routes user confirmations, persists the results atomically and handles authorized external effects. A Calendar refresh changes the local schedule projection. A Linear webhook changes the issue projection. Neither writes a scientific judgment. A human can cite an imported fact in a specific command. The advisor can be removed without changing a single scientific operation.

A host action can compile into several explicit reducer operations. Show their consequential changes together. Validate the sequence against an isolated working copy, then persist all or none. Each internal operation retains its own receipt and state version. The user-facing batch has a separate idempotency key, revision and effect queue. A failed external write is recoverable without rerunning science.

### 5.2 Three structures that change at different rates

| Structure | Meaning | Lifetime |
| --- | --- | --- |
| Problem–idea graph | What we believe must be solved, alternatives, assumptions and integration rules | Project lifetime, revisioned |
| Work graph | Which experiments, tickets, delegations and attempts make or test a candidate | A bet and its descendants, reusable by reference |
| Calendar | When a person has chosen to work, and when a release is due | Continuously editable by the person |

A drag in Calendar changes placement. A rejected experiment can replace a branch of the first graph and leave completed work in the second. A scheduling dependency such as “book participant before interview” has different semantics from “the intervention must satisfy both conditions.”

## 6. How it works

### 6.1 Translate the paper into product state

| Paper concept | Cue representation | Operational consequence |
| --- | --- | --- |
| Problem P, version x and history h | Stable problem ID, current accepted solution revision and append-only history | Every comparison names its baseline. |
| Admissible set C | Non-negotiable constraints, compatibility rules and evidence policy | A proposed gain cannot waive a required constraint. |
| Target S(x), improvement relation R, specification φ | Desired change, explicit judgment standard and versioned best description of it | The standard can be incomplete. Store what was promised at decision time separately from later understanding. |
| Idea q | A proposed solution, optionally decomposed into child obligations | Several approaches may compete at one problem. |
| Materialize(q,h,b) → (y,e,u) | A run producing a candidate or failure, evidence and actual work | A failed run still has cost, observations and a history entry. |
| Review budget r | The available consequential human reviews, with a declared counting policy | Five agents can use one batched review or five separate reviews. |
| Integration Γ and I | A versioned compatibility predicate and an integration procedure with parent-level checks | A dependency must be compatible in the same operating context. |
| Verdict a, feedback f, Revise | A scoped disposition plus revisions to beliefs, criteria, graph or proposed actions | Accepting an account of failure can leave x unchanged. |
| Incomplete intent W(h) | Live competing interpretations and the smallest observation that separates them | If identical history supports incompatible outcomes, ask or demonstrate. |
| Recovery and reuse | Dependency footprints, validation costs, invalidated checks, remaining review windows | Compare interventions by what can still be repaired or learned before the deadline. |

A human approval is a recorded judgment. The mathematical condition that the result really belongs to S(x) is stronger. Preserve the possibility that the judgment was mistaken. When a stable scalar quality measure actually exists, record its unit, cohort, baseline, minimum gain and version. Sum gains only across a common standard. A revised standard starts a new comparison series.

### 6.2 A root idea with three fixed integrations and three shared capacities

A project preserves its original desire. Its root Problem asks what improvement the project exists to deliver. Its root Idea specifies how to realize it. Read the same records in two ways.

```text
Ownership                                  Triangle detail (consumption)
root                                       root's selected Idea
├─ Realization   ── owns r.pair            ├─ Realization   → Mind + Product
├─ Communication ── owns c.expect          ├─ Communication → Mind + People
├─ Experience    ── owns x.resume          └─ Experience    → Product + People
├─ Mind          ── owns m.finish
├─ Product       ── owns p.bind
├─ People        ── owns u.cohort
└─ Delivery      ── local work only
```

The root owns all six fixed Problems. Its selected Idea has three required parts, the edges. The vertex Problems are retained children outside that part list. Each edge has its own owned local problems and references the two shared endpoints. An endpoint appears as a child row in the edge inspector with a **Uses** label. Only an owned part can supply a part Return. An edge consumes a sibling vertex through an explicit typed input Need on that output. This allows both paths to show Product without a second parent, copied Product state or fictitious Return.

The role map determines what to draw, even when an endpoint has no accepted result. A dependency on a specific version is recorded separately. The Essential Science Tree can show only the root and admitted edges while the triangle still shows all six roles. `Delivery` holds local process questions and stays outside the triangle. This is a proposed Cue mapping of the paper’s single-owner model. Scope and validity rules remain intact.

Seed the questions and unresolved initial Ideas before evidence exists. Give every child a real return route to its owner's design or work anchor. Keep fixed roles across revisions. Below them allow finite arbitrary decomposition and replacement. Further triangles are optional projections of sufficiently structured subproblems.

| Stable role | What it owns | What would make it grow or improve? |
| --- | --- | --- |
| `mind` · Idea / Mind | Intent, understanding, explicit choices, uncertainty | More discriminating acceptance criteria and faster resolution of open questions |
| `product` · Product / Implementation | Working capabilities and ability to ship | More usable capabilities and shorter verified delivery time |
| `people` · People | Access to relevant people and durable relationships | More of the intended audience reachable for use, feedback or collaboration |
| `realization` · Mind ↔ Product | Fit between intended and implemented behavior | The built flow satisfies the specified cases. Implementation constraints can change the idea. |
| `communication` · Mind ↔ People | Fit between expressed and received meaning | A person can restate the intended action. Their interpretation can reveal a need the maker missed. |
| `experience` · Product ↔ People | Fit between the working system and what someone actually achieves | People complete the flow under the intended conditions. Their behavior informs the next product change. |

Store size, rate of change and quality of fit as distinct observations with definitions. More contacts do not establish clearer understanding. Faster shipping does not establish fidelity. Every edge can carry its own hypotheses, bottlenecks, implementations and experiments, even with unchanged endpoints.

### 6.3 Problem, idea, artifact and experiment

A problem describes a gap and what would resolve it. An idea proposes how. An artifact is something produced or inspected while trying the idea. An experiment describes the proposed change and the observation expected to decide between explanations.

At every depth the maker can inspect the current problem, selected solution, alternatives, children, artifacts, trials and unresolved questions. Store authored intent, implemented state and experienced state separately with dated evidence. A spec describes a desired interaction. A build can implement it. A session demonstrates one person’s behavior on one build. Differences between those statements are prompts for investigation.

### 6.4 Three uses of a child result

- **OR** selects an alternative for the same obligation. Record the alternatives considered and the basis for choosing. Keep rejected candidates discoverable.
- **AND** integrates required answers. Pin exactly which versions, interfaces and conditions work together. Require at least one explicit integrated-behavior check on the parent candidate, even when a composition rule is available.
- **EVIDENCE** changes a belief, estimate or question. A finding can inform multiple hypotheses without multiplying the number of independent observations.

Represent A plus a choice of B or C as two Ideas with part sets {A,B} and {A,C}, or factor the alternative into a child. Only one Idea revision is selected per Problem. A child may appear under several Ideas of its one owner. A selected Idea’s parts and investigations are disjoint lists of live owned children. Cross-owner evidence travels by reference. A citation records provenance. A declared Need controls reliance.

**Five different reads.** Spatial shows selected reduction and alternatives at a state version. Temporal shows attempts, origins, selections, settlements and a separate accepted-output lineage. Bet realization compares the opening reduction to exact Returns actually consumed. DAG shows intended step order. Validity shows reliance and reverse impact. The three scope filters are Essential (explicitly admitted), Local (retained work and controls) and History (including trials, retired alternatives and archived material). Use a common version for all of them. No second graph store is required.

### 6.5 One form of work at every scale

The common scientific form is **Problem → selected Idea → Bet → Outcome → Judgment → Settlement**. It applies at any depth. Each level seeks a result of its own. A delivery Bet can ask whether evidence was obtained. A behavior Bet can ask whether that evidence supported a hypothesis. A session can be a small investigation with a concrete observation contract. Repeated weeks, milestones and sessions are attempts on their respective enduring Problems.

```text
Weekly commitment b17
  directed scientific change     β-resume, β-binding, β-product
  delivery question              β-week    Did we deliver what we promised?
    Linear milestone             β-report  Did we capture three first actions?
      Friday Calendar block      β-hour    Could I observe those actions this hour?
```

A recurring delivery Problem owns milestone Problems, each of which can own smaller session Problems. A direct milestone can stop at one level. For substantive deliverables use required parts with accepted Returns. For investigative work use investigation children and explicit evidence Returns. A parent opening pins the chosen decomposition. A later plan changing those children requires a replacement Bet. Scheduling an already defined child at a different hour does not.

A personal Day groups work across projects without taking ownership of those Problems. Its recap can be its own investigation. A Linear issue can realize a planned step, contribute to a milestone or have an independent bounded Bet. One ticket may span three sessions. One session may supply evidence to two tickets. Choose one owning route and use explicit references elsewhere. A ticket, placement or provider edit alone cannot mint a scientific outcome.

The Mac calls its shared work projection `WorkUnit`. A provider binding locates the unit. A role identifies the relevant scientific Bet when one exists. An untimed suggestion and a generic errand can exist before any experiment. The projection adds no second scientific state machine.

### 6.6 Polymorphism lives in the question being judged

On Friday a maker can truthfully say “I spent the hour, closed the ticket and produced the evidence we promised at the milestone. The change still failed for one coordinator.” These are four judgments about related work. Reducing them to one status would destroy the most valuable fact in the experiment.

Use the same Bet at every level. A **role** supplies the subject under test, the right evidence, actions and presentation. One independently addressable role on a unit is called a facet. The role adapter is in the host. It compiles explicit user intent to existing operations and reads the result through existing queries.

```text
FacetRef = (workUnitId, facetId) → {roleKey, schemaVersion, problemId?, betId?, binding?}
RoleAdapter
  describe(readSnapshot, facet)        → typed detail + related references
  actions(readSnapshot, actor, facet)  → actions with disabled reasons from can(command)
  prepare(action, explicitInput)       → proposed operations + named external effects
  summarize(outcome, humanJudgments)   → role-specific finding and gaps
```

The adapter can propose a criterion and show which evidence is missing. A human supplies the judgment. Two facets can expose the same Bet if their question, candidate and criterion are identical. Independently falsifiable questions get separate Bets even if they share every observation. There is one reducer and one acceptance guard. No role can override it.

| Role | Authority and local question | Enough to conclude this instance | What flows upward |
| --- | --- | --- | --- |
| Release bet | Projects. Did the directed change produce the predicted result by the release? | A reviewed set of target decisions, including explicit uncertainty, plus delivery state | Feedback to the root and only the adopted revisions |
| Personal day | Cue plan with Calendar placements. What would make this day worthwhile across projects? | The maker’s recap against the chosen daily outcome and a next starting point | A day summary linking separate project results |
| Linear milestone | Linear owns scope, target date and related issues. Is the stated integrated deliverable ready? | A named integration observation or an explicitly recorded gap, alongside issue progress | A deliverable or a blocker. Its criterion may be to produce a report on an unsuccessful trial |
| Linear issue | Linear owns assignment, dependencies and workflow. Was this bounded change delivered? | Provider completion for workflow status. A linked candidate and applicable checks for a supported technical claim | Candidate, trace or failure, scoped to the issue |
| Calendar session | Calendar owns placement and session completion. Was this chosen effort carried out? | Explicit Done or a recorded early stop. Research preserves the reflection pair | Actual minutes, account, artifacts and unresolved work |
| Research probe | A selected problem. Which explanation survives a discriminating observation? | Observation with interpretation, uncertainty and a next question | Evidence or a proposed specification change |
| Candidate trial | One proposed idea. Does this implementation satisfy its local criterion? | A versioned result on defined cases, with failures preserved | Support or challenge for that exact candidate |
| Integration check | One parent rule. Does this tuple of children work together? | Its own test against pinned child revisions or a declared sound composition rule | A scoped compatibility finding, potentially stale after a change |
| Audience observation | One comprehension or behavior question. What did a participant say or do? | The applicable task, build or message, participant scope and observed response | A qualified observation. A retelling and a successful action answer different questions |

**Identity rule.** Reuse one unit with several facets when a single attempt is both a ticket and a scheduled effort with the same scope. Give them separate facet IDs and bindings. Share a scientific Outcome only by sharing its exact Bet. Split units when a responsibility can be independently delegated, rescheduled across attempts or consumed by other work. Link them by `contributesTo`, `tests`, `requires` or `scheduledFor`. Carry run and observation IDs through those links. The issue's provider ID, the session's occurrence ID and the scientific decision ID remain distinct. A shared provider binding must never require copying a run.

**Three independent axes.** Research, Planning and Execution describe what kind of work is being undertaken. Research → Plan → Implement → Judge → Review describes how a particular experiment advances. The role above determines what success means. A Research calendar session may finish while a milestone is accumulating evidence and a nested trial is awaiting a repeat. None forces the others into its own stage.

**Objects on the status page.** A durable question can host many experiments. A selected idea is the proposed mechanism. A trial of that idea is an experiment instance. An artifact is the recorded output or input, and a claim interprets an observation. Opening a transcript does not start an experiment. Asking whether a revised transcript interpretation survives a second review can start one. Expose those roles to the UI so a transcript offers its source and a disputed claim offers the evidence that could settle it.

## 7. Capability specification

### 7.1 Start a project and a release cycle

A one-line desire can stay in staging indefinitely. Activating a project reserves one of five slots, creates the root and fixed roles, stores intent and minimum sustainable change, chooses weekly or fortnightly recurrence, audience, first due date and optional Linear project. Only Gleam starts active in the sample setup. An archived project can be recommitted as a new period using its prior history.

Use stable cycle identity from project plus original recurrence occurrence. Dates can move. One active release promise per project is the default. A fortnight spans two planning weeks with the same accepted baseline and evolving spec. The middle Saturday is a checkpoint. A weekly experiment inside that cycle may inform the larger bet. Its result does not manufacture a second owed release.

### 7.2 Make a directed bet from any depth

Start from a root discrepancy, vertex, edge or deeper question. Choose one primary target and any number of co-targets. For each, state the change from the current answer, mechanism, prediction, measurement or qualitative test, criterion, context, evidence needed and failure interpretation. Add *watch* targets for side effects. A watch target needs a reason and a check. It does not require an improvement.

A committed bet includes a communication to work backward from, audience, due date, smallest deliverable, relevant constraints, estimates of work and remaining human reviews. Use a predicted observation that could actually distinguish explanations. If the problem is still unclear, commit to a discovery such as “Observe the first action after sign-in and choose between lost state and poor discoverability.” Specify the decision rule before the demo.

The **Projects** surface owns the explicit commitment. Opening a weekly commitment groups named scientific Bets. Watches can remain untested questions. An amendment affecting a pinned formulation, selected Idea, check or procedure opens a successor Bet with a reason. Never mutate earlier pins. The person can commit a direction before Monday’s prototypes, then refine it as evidence arrives. Freeze the original, version later amendments, retain the reason and show what evidence was already known. A new criterion formulated after seeing the result applies prospectively. Keep the prior verdict against the prior criterion visible.

### 7.3 Compute the impact of a proposed change

Distinguish **possible impact** from **invalid reliance**. The triangle can forecast an effect on both adjacent edges. Actual invalidation follows recorded validity links only.

```text
impact(before, proposed):
  compute changed current refs, committed heads and challenged proofs
  traverse reverse current/accepted Needs and relied-on acceptance bindings
  retain predecessor links explaining each route to each affected consumer
  mark reliance unavailable when an exact prerequisite stops being applicable
  return affected consumers once, with paths and the independent watch list
```

A current Need pins the exact current formulation, criterion or other control. An accepted Need pins a currently applicable committed output established by acceptance or reverification. An imported baseline cannot discharge it. Required acceptance dependencies include exact formulation and criterion pins, effective passing judgments, actual declared inputs and accepted child results. Reject cycles over active logical identities.

Changing a selected Idea alone, rescheduling work, citing an observation, opening a successor, or merely sharing a parent does not invalidate an earlier acceptance. A changed required criterion does. A challenge suspends the specific disputed proof and its consumers. A suggestion does not. Removing a challenge requires an explicit disposition. An undeclared dependency can only be flagged for investigation. Never imply that a computed impact list found all real-world dependencies.

For example, in the Gleam fixture both edges rely on Product v11. Accepting the new resume semantics reaches Realization and Experience and then the root, once. Communication stays outside that automatic path. If the button label changes what people are told, record an explicit dependency or watch on Communication. A change in People’s cohort can invalidate Experience and Communication without changing a line of software.

### 7.4 Preserve versions without freezing discovery

For every Problem distinguish its current formulation, selected Idea, editable specification, committed output and latest assessment. A control edit by itself makes no quality claim. A parent’s committed output pins the child revisions against which it passed. Newer children can exist while the parent remains accepted **as of** an older tuple. A pending integration test is visible on the live projection.

A maker may replace a decomposition, split a problem, merge duplicate questions, retire an idea or discard all code. Preserve ID for the same question with a refined description. Introduce new IDs and `derivedFrom` links when responsibilities change. Retire only the affected edges of the graph. Keep the original owner. A moved responsibility needs a new identity. Other consumers retain their historical links. Historical snapshots and artifacts retain their original bindings.

### 7.5 Run the scientific process

| Stage | What happens | Durable output |
| --- | --- | --- |
| Research | Gather context, prototype quickly, expose ambiguity, compare alternatives | Findings, discriminating question, optional new subproblems, working spec revisions |
| Plan | Delimit the change, controls, checks, integration obligation, budget and recipients | Committed protocol or versioned amendment, work graph and placements |
| Implement | Execute or delegate, materialize a candidate, record failures | Candidate or explicit failure, actual costs, observations, communication record |
| Judge | Compare each prediction with admissible evidence and baseline | Per-target finding, unanswered questions and recommended dispositions |
| Review | Decide what to keep, what to revise and what to try next | One accepted review with scoped changes and a proposed next hypothesis |

Support repeated exploration, re-planning, failed runs and delayed feedback. Restore prior research by reference if it still applies. A human can do Judge and Review in one **Accept** interaction. The storage model captures both judgments. A completed research block advances the working spec. It does not commit a new validated answer to the project graph by itself.

### 7.6 Store artifacts and admit evidence

The Mac labels supporting material **Artifacts**. The scientific store distinguishes owned output, spec and DAG Artifacts from Evidence such as conversations, screenshots, recordings, commits, receipts or session reports. A build can be the output being tested. Its replay log is Evidence. Save copied text or a content-addressed immutable snapshot for relied-on material. A changing URL alone is insufficient. Each revision identifies its author, immutable content hash or external version, creation time, source, scope and lineage. Record excerpt anchors such as page, clip time, quoted passage or trace span. Preserve observed time, import time and applicability window independently.

An observation says what was seen. A claim interprets it for a problem. An assessment summarizes the relevant claims. Each step retains explicit links to the preceding one. Record whether a claim is directly observed, self-reported, inferred or disputed. Deduplicate by source observation identity and run, even when the same recording appears in a weekly report, slide and message.

A screenshot of a confirmation supports a visible state. A statement about persistence needs a repeat read. A sent message proves delivery to the extent supported by its receipt. Understanding needs a recipient response or behavior. A missing source is a coverage gap. Revoked access hides restricted excerpts and marks dependent claims for reassessment.

### 7.7 Judge, review and accept atomically

An assistant can propose a review. A person can also prepare and approve all rows without an assistant. V1 leaves the person one **Accept** action after seeing the exact effect. Persist these independently for every target.

| Decision | Options | Consequence |
| --- | --- | --- |
| Did we keep the commitment? | fulfilled, partial, missed, deliberately revised | Delivery and communication history |
| What happened to the prediction? | supported, contradicted, inconclusive, untested | Evidence against the original protocol |
| Which answer survives? | adopt candidate, retain baseline, defer | Affected solution pointers and integration obligations |
| What did we learn? | confirm, refine, replace, split or retire the working hypothesis | Specification, decomposition and recommendation history |

The adjudicator binds the criterion, baseline, sample, proposed answer and checks. For an adoption, require a supporting verdict, applicable constraints and required integration checks. For a purely qualitative criterion, record the named human’s judgment and grounds. For insufficient evidence accept a finding of uncertainty while retaining the baseline. Record explicit dissent. A user may revise an interpretation before acceptance with the supporting rationale. Never relabel missing evidence as a passed check.

Validate a proposed change set against its base revisions. Evaluate adopted leaves before parents, using the proposed post-commit tuple. If one adoption is invalid, return a specific conflict and a proposed correction. Apply the exact accepted set atomically. Append the experiment result to the root's history on every accepted review, including rejection. The root solution advances only if separately approved against its own integrated obligation.

Generate the next hypothesis from the remaining discrepancy and ask what observation would change the decision. A hypothesis can reopen the same problem, move to a parent, choose an alternative or pursue a newly discovered question. Store it as a proposal. A new commitment is a separate action.

#### How a negative result produces a next experiment

Feedback is a Judgment on an exact subject. A challenge additionally names the version or check to suspend. Trace the subject to its producer, governing anchor, parent and consumers. Record a diagnosis with source and rationale. Cite the feedback and diagnosis in a revision or corrective Bet. The maker can split the problem, revise one criterion, change the selected Idea or try again. Preview the specific reliance paths. Reuse remaining outputs and require new judgments on changed subjects. A new result cannot close the original feedback implicitly. A resolution names the successful corrective Bet and result or completed investigation. A dismissal records a reason.

### 7.8 Make the advisor answerable to evidence

Each of the six assessments includes the current question, selected answer, evidence for and against, an as-of time, coverage gaps, trend, confidence rationale, affected versions and what would change the assessment. Use operational measures defined per project. Examples include resolved ambiguities, deployable capabilities, reachable participants, passing scenarios, correct retellings and unassisted completions. Compare observations only across compatible definitions, time windows, cohorts and versions.

| Source family, when connected | Possible observation | Limit of inference |
| --- | --- | --- |
| Linear, strategy documents, specs | Two competing meanings of “complete” | Issue count alone says little about clarity. |
| GitHub, CI, release data | A change shipped and passed a replay | A build is eligible for a user trial. Actual customer behavior requires observation. |
| Outreach, email, CRM and meetings | Reachable people, invitations and responses | Invitations and representative participation have different denominators. |
| Slack, demos and customer conversations | What someone understood the message to mean | Sending does not establish comprehension. |
| Product analytics, recordings, support | Attempts, abandonment and observed barriers | Event instrumentation and audience selection limit conclusions. |

The optional advisor in the host generates candidate actions against the project objective. Filter infeasible choices by prerequisites, capacity, consented source scope, deadline and risk. Explain likely direct gain, information gained, effort, constrained reviews and repair cost if the hypothesis fails. If comparable utilities exist, rank feasible candidates by expected incremental value plus expected value of information per unit of scarce work. Count information value once. Otherwise show ordinal comparisons with the assumptions exposed. Return the best available action, a reason for acting now, credible alternatives and a specific observation that would reverse the choice.

Record the original ranking, prediction, uncertainty, inputs as of that decision and the human selection. When the result arrives, compare the prediction with what happened. Score the recommendation’s observable prediction separately from whether the human followed it. Unchosen alternatives have unknown outcomes. Retain feedback for future calibration. Never fabricate a counterfactual win.

### 7.9 Use the same core inside Cue

| Existing action | Meaning in the core | Source of truth |
| --- | --- | --- |
| Choose a weekly bet | Freeze an experiment protocol and its target revisions. | Cue review and commitment ledger |
| Reflect on a Research block | Keep the freeform account. Produce a Markdown report and a full next edition of the release spec. Preview edits and proposed graph changes. | Local draft and immutable version store |
| Done on Research | Commit one report/spec pair for the block and link its observations. Retried generation replaces its pending preview. | Cue version store, Calendar completion via outbox |
| Tuesday Plan week | Decompose the selected bet into milestones and an execution dependency graph. | Cue accepted plan, Linear for connected issues and dependencies |
| Choose a day or hour | Bind work to a free all-day event or a timed interval. A suggestion has no booking. | Google Calendar for committed dates and times |
| Done on a timed block | Record the end of a work session. A ticket, bet and root may still be open. | Calendar occurrence plus Cue work history |
| Finish a Linear issue | Observe a change in delivery state and attach artifacts if available. | Linear issue |
| Accept the cycle review | Record a verdict and revision set, the state of communication and a proposed next test. | Cue ledger, separate external effects |
| Change cadence or conclude | Update future occurrences, keep a dated handoff and preserve graph history. | Calendar schedule and Cue project history |

Keep a single personal planning session at 9–10 a.m. and one total capacity of roughly three to five chosen hours per day. Project filters never multiply availability. A cross-project planning block can reference several projects; each proposed write carries its own target ID. Generic blocks can exist before any project binding.

### 7.10 Budgets, dependencies and advisor judgment

The host tracks work in explicit units (human minutes, agent credits or a separately priced quantity). Store review capacity separately. Allowances are recorded quantities. Capacity warnings and scheduling policy belong to the host. Log attempts, integration, verification and recovery. Compute actual totals from unique cost entries; a recording cited under three paths costs once. Count a joint acceptance as one review if the committed policy treats that batch as one decision. Preserve failed review costs.

The paper’s recovery region motivates two questions. How much work would another revision invalidate? How many review opportunities are left? Estimate the union of affected rebuild work per change set. Group independent corrections that touch shared dependencies. Preserve sequential reviews when an early answer may change the next question.

Only apply the paper’s exact reliability calculation in an explicitly modeled finite case with the prescribed independent predictions, fixed choices, exact construction and ordered feedback. Natural-language feedback, correlated model errors and changing requirements fall outside that guarantee. With incomplete intent, prefer a small demonstration that reveals the decision while leaving reusable work after either answer. For example, choose a real two-visit prototype if a mock cannot reveal which visit resumes.

### 7.11 Applying a role-specific result

In the host, route every operation to its addressed facet. Resolve its actor, baseline, protocol and source authority before evaluating the command. An accepted fact can change several *read models*. Every additional scientific conclusion needs an applicable observation and the required human judgment.

```text
applyFact(snapshot, address, fact):
  resolve the addressed role and validate the action against its capabilities
  append one fact with a source ID and an effective time
  update the addressed facet's local state
  for each linked requirement that consumes this kind of observation:
      check scope, versions, cohort and the requirement's admission rule
      display available references or the uncovered condition
      recompute its assessment without selecting a new solution
  emit changed read keys and authorized effects
```

For example, `FinishUnit(w4, session)` records the end of an observation hour. `ImportProviderChange(G-16, completed)` can advance Linear delivery counts. `AttachObservation(observed12)` supplies the missing behavior evidence. The milestone asks whether the team obtained a usable three-person report. The Experience trial asks whether all three resumed. The first answer is yes and the second is no. Reordering the independent imports leads to the same final findings while preserving their actual arrival order. The reviewed `AcceptReview` batch can adopt the new Product solution through explicit guarded settlements. No parent consumes a bare `done` flag as evidence of efficacy.

A repeated scientific trial opens a new Bet on the same Problem. Several actual steps may contribute to its single Outcome. A changed criterion requires a revised anchor and a new Bet. A proposed replacement for the question creates a new working branch. Distinguish these operations in history so the maker can tell whether they tried harder, changed their standard or changed their mind.

## 8. Extended capabilities

The core supports deeper nested experiments, multiple candidate approaches, evidence ingestion and review replay from day one. Additional adapters can later observe authorized company systems, estimate calibrated success rates, evaluate competing advisor policies on matched histories and coordinate parallel execution agents. The first implementation accepts imported evidence and manual observations with the same provenance contract. A capability with no source must read **Unknown**.

## 9. A representative authoring workflow

Use these IDs as the golden sequence shared with the companion. The identifier `b17` names the weekly Commitment. The individual Bet IDs appear in the review trace below. The fixture starts at projection revision 40. Projection revisions below are atomic transaction versions, independent of the count of internal events.

| Revision | Action | Required effect |
| --- | --- | --- |
| 40 | Inspect Gleam at the start of the cycle. | Root asks for two visits completed entirely in chat. Experience → resume is the primary constraint. Last comparable observation is 1/3 unassisted. |
| 41 | Commit `b17` against `x.resume`, also targeting `p.bind`. | Pin the baseline, forecast effects on both Product edges, watch Realization and attach the proposed message. One new bet. |
| 42 | Save Monday’s reflection. | Report and release spec v1 describe confusion after sign-in. Protocol remains pinned. |
| 43 | Confirm Tuesday’s plan. | Create a shared work graph, a linked execution hour and an integration observation. Keep the two reviews reserved at commitment. |
| 44 | Record the candidate build and its six routing replays. | The narrow binding check passes. Product as a whole still requires its own check. |
| 45 | Submit the Product integration check, observed sessions and delivery record. | Product’s routing contract passes, Experience sees 2/3, and the watch has no full two-visit replay on the new build. Review is ready. |
| 46 | Accept the displayed mixed judgment. | Advance `p.bind` and `product` together, retain the accepted answers for `x.resume` and the root, flag the affected edges, append feedback once and propose a separate test. |

**Original bet.** “If we bind Resume to the approved visit and name that visit in chat, all three observed coordinators will resume the right work without help. Every routing replay must choose the approved visit. We will share the tested build and findings with the team by Saturday.” The separate root criterion still requires a complete two-visit flow without Tasks or duplicate work.

**Result.** The build and findings were shared. The six routing cases and Product-level integration check passed. Two participants resumed unaided. One went to Tasks. The result supports the narrower binding change, contradicts the three-of-three prediction and leaves full journey fidelity on that build open. This tiny sample is a decision threshold for this bet. It supplies no population-level efficacy claim.

**Next hypothesis.** The message may lead returning users to expect automatic continuation. At `c.expect`, show the message and ask a new participant what they expect to happen. If they expect automatic continuation, test a more explicit explanation. If they describe the right action but still open Tasks, investigate discoverability at `x.resume`. Record the possibility that asking first primes behavior. This proposal neither revises the Communication answer nor reserves next week.

### The exact scientific trace behind one Accept

| When | Explicit work | What the maker can still change |
| --- | --- | --- |
| 40 · Before | The last accepted output for `p.bind` is v4. Product v11 relies on it. Both adjacent integrations rely on Product v11. Root v3 relies on those integrations. | A new working Idea may be selected while the old output remains the baseline. |
| 41 · Commit | Open the primary `B-resume` on `x.resume` with the named-control Idea. Open `B-product` on Product and `B-bind` on its owned required part `p.bind`. Select changed Ideas before opening. Pin accepted output baselines 2, 11 and 4 respectively. | The later working Markdown can change. A different scientific contract needs a successor. |
| 42–43 · Learn and plan | Retain Monday’s report. On Tuesday confirm the working reduction under Delivery, then open `B-week`, `B-report` and `B-hour` in parent-first order. The intended report and hour are investigation children. | Move the existing hours freely. A new required part calls for a fresh parent Bet. |
| 44–45 · Work and prepare | Save build 12, replay, integration and observation snapshots. Record work and provider facts. Show the exact proposed judgments and the operations below on a private preview. | At 45 the findings are visible. The proposed product integration is still provisional. The acceptance-dependent parent Outcome has yet to be recorded. |
| 46 · Review delivery | Record the hour’s Outcome and pass its evidence-collection check. Settle as `complete-investigation`. Return the finding to the report step. Consume it in the report Outcome. Check and complete the report investigation. Return its finding to the weekly delivery step. Consume it with the receipt and complete the weekly investigation. | These checks establish delivery. They publish no product versions. |
| 46 · Review Product | Record `B-bind` candidate `out:p.bind@5`, judge its routing check, accept, then return `R-bind` to `step:bind@1`. Construct `B-product` Outcome against that exact Return with an accepted Need on `out:p.bind@5`. Judge the reopen test and accept `out:product@12`. | The new parent output needs its own passing check. If the step changed after preview, discard the entire attempted batch and refresh. |
| 46 · Review Experience | Record the candidate and first-action evidence on `B-resume`. Record a fail against 3/3 and settle `reject`. Keep `out:x.resume@2`. Append feedback on the root. | Realization is an untested watch. Root is an open question. Neither row requires a fictional Bet or settlement. |
| 46 · Finish | Persist one host receipt, one review charge, the inner operation receipts and an uncommitted proposal for `c.expect`. | A new Communication Bet can cite `B-resume` through basis. It cannot call an Experience Bet its same-Problem predecessor. |

This example accepts a Product capability while leaving the effect of a proposed UI change unresolved. A fresh explanation of why people acted as they did would be a new claim. The report never asserts it.

## 10. Four examples that reveal the product

### A. The edge changes with both endpoints intact

A maker revises only the message explaining where to resume. The intended behavior and audience are unchanged. The Communication problem selects a new candidate message, tested with a retelling. The original product need not be rebuilt.

### B. Each child passes but the parent fails

The identity lookup returns the approved ID and the button renders the expected label, each on a different visit. A same-visit compatibility check fails. The parent rejects the tuple. Both component artifacts remain available for a corrected integration.

### C. An experiment changes what the maker means

A first two-visit demo reveals that “resume” meant resume both pending visits, while the spec assumed one. Record the demonstration against the old definition, preserve the old result, add a group-level obligation and draft a new test. Reuse the single-visit routing proof only where its assumptions still hold.

### D. A negative discovery is the promised output

The person spends one hour testing whether a handoff can be observed from existing logs. The answer is no. The Research block is fulfilled, the instrumentation gap becomes a new problem and the implementation stays unchanged. A proposed one-session observation competes with building better telemetry.

## 11. Conceptual model

### 11.1 Scientific records and extension boundary

The four primitives are **Problem, Idea, Artifact and Judgment**. Use exact `Ref = {id, rev}` references. IDs are globally unique logical identities. A Ref to a Problem resolves a Formulation revision. A committed output points to a revision of the stable output Artifact. Selecting an Idea changes neither identity. Immutable append-only records have revision 1.

| Record | Fields that must survive reload |
| --- | --- |
| Problem and Formulation | Stable parent, designated route (design or work anchor on that parent), one output ID, optional spec/DAG IDs, trial/retained/archived status. Separately revision title, objective and required criterion IDs. |
| Idea | Problem ID, hypothesis, owned part IDs and investigation IDs. Keep alternatives and exact selection history, even when no Bet followed. |
| Artifact | Owner, role (output, spec or DAG), producer and represented subjects, content snapshot, anchor refs, typed Needs. Maintain candidate revisions separately from the committed output head. |
| Anchor | Owner, optional control ID, kind (criterion, design or step), text, Needs, step unit and predecessor IDs. A step can follow only steps of the same DAG. |
| Bet | One Formulation ref, exact selected Idea, committed baseline or null, opening state version, origin and basis refs, optional intended parent Bet, purpose, prediction, procedure, checks, input Needs, planned steps, feedback and optional allowance. |
| Outcome | Bet, candidate ref if produced, observation, immutable evidence IDs, exact used Return IDs, actual steps with optional planned refs and actual cost. At most one per Bet. |
| Judgment | Feedback with optional precise challenge, check verdict with exact Bet/candidate or null/check/evidence/reason, or reasoned decision with diagnostic source, corrective work and optional resolution. |
| Return | Owned child, producing Bet, destination anchor revision, part/evidence use, exact result or findings, evidence IDs, accepted/finding/unresolved state. |
| Settlement | Bet, reason, relied-on Judgment IDs and one terminal disposition. |
| CommitReceipt | State version, command ID, digest, operation, reason, basis, created refs and typed before/after projection changes. |

Controls are lazy. One inline criterion suffices for direct work. Spec design sections and DAG steps have individually versioned anchors. Editing adjacent prose preserves unchanged pins. Removing an anchor omits it from the new control and preserves history. A child dedicated to designing a control can return a proposal. Applying that proposal is a separate explicit edit of the parent control.

The host keeps `Project`, `Cycle`, `Commitment`, `WorkUnit`, `FacetRef`, provider bindings, cost entries, advice, deliveries and permissions beside the scientific store. Their links include project, cycle, exact scientific references and provider identity where relevant. A work log can have many entries. A single scientific attempt still has at most one Outcome. The results sheet, current status, contribution trees and comparison panels are reads. Preserve authored documents as linked material.

### 11.2 The complete scientific write surface

| Operation | Preconditions and effects |
| --- | --- |
| `init` | Empty project store. Create the root, initial selection, formulation, required criterion, output identity, essential membership and optional imported baseline. |
| `addIdea` | Add an unselected alternative to a live Problem. Preserve selection and output. |
| `decompose` | Require a selected parent Idea and current parent anchor. Create a local owned child, output, initial formulation and Idea. Revise the parent Idea with a part or investigation link. Record reason and basis. |
| `revise` | Check expected refs and record the reason. Update formulation, authored controls, anchor, Idea, selection, same-parent return route, retention or essential membership. Validate the whole proposed graph. |
| `openBet` | Pin current context, baseline, applicable inputs, origin, intended contribution, checks and procedure. Assign opening state version. |
| `recordOutcome` | Once only, attach observed evidence, actual steps, candidate and consumed Returns. Permit a partial or late account without granting acceptance. |
| `review` | Append exact feedback, check or decision. Supersede a verdict only on the same Bet, candidate and check, with reason. |
| `settleBet` | Require an Outcome and no prior settlement. Apply the guard below. Record the decision and relied-on judgments. |
| `returnResult` | Route a settled child’s exact result to a current owned-parent design anchor or step. Preserve unresolved and evidence-only returns. The parent does not change. |

**Selection and scope.** Store one selected current Idea revision per Problem. Revising the selected Idea advances selection explicitly. Revising another leaves selection alone. Compare reductions by stable child ID as added, retained, removed or changed role. Retention and admission to Essential are separate commands. Admission requires a retained part under an essential parent. Demote before dropping an essential child. Reject unresolved ownership, active cycles, dangling destinations, archiving an active part, crossed scopes and destructive deletion. A child can survive an abandoned reduction.

**Time and causality.** First Bet on a Problem has origin `initial`. Each later Bet is a reasoned independent trial or a follow-up referencing an earlier Bet on that Problem. Branching is legal. A cross-Problem motivation belongs in basis. The current committed output, even after several failures, supplies the next baseline. `forParentBet` must reference an existing owning-parent Bet that pinned the child. It means intent only. Distinguish an open Bet without an Outcome from an Outcome consuming zero Returns.

**Settlement guard.** Execute these checks in the reducer for every `accept` or `reverify`, including nested commands in a human-approved batch.

1. Match the purpose, explicit human approval and exact recorded candidate. Improvement needs a judged meaningful advance. Reassessment needs unchanged content and a fresh demonstration of applicability.
2. Require the current Formulation, selected Idea and committed baseline to match the opening pins. Cover every required criterion with checks. Require the candidate's current formulation, criterion refs and actual declared inputs as Needs. A new selected reduction requires a new Bet. If selection returns to the exact pinned revision, re-evaluate every guard.
3. Require a single effective passing judgment per required check on this Bet and candidate with applicable evidence. Reject uncertain, conflicting, challenged or missing proof. Superseding a relied-on judgment suspends current validity. Keep the former record.
4. For every required part consume exactly one distinct, applicable accepted child Return to the current revision of its declared destination. Bind the pinned child, producer and exact accepted result as a Need. Reject substitutes, duplicate children and evidence in place of a part. A valid unused Return cannot repair an invalid consumed one. Require a separate integrated-behavior check for a decomposed candidate. A changed destination needs a new Return.
5. Validate references, membership, challenge state and acyclic validity. Publish the output head and settlement in one transition. Log the old and new heads. An unchanged-content `reverify` renews applicability without counting as improvement.

`complete-investigation` requires applicable passing checks on the question asked and publishes no output. A false prediction can still answer a research question. `reject`, `unresolved` and `supersede` preserve the prior head. An evidence Return from a failed hypothesis may be useful. Do not infer acceptance from it. There is no settlement rewrite.

**Reads.** Provide `get(ref)`, `inspect(id)`, `tree(scope, at)`, `spatial(problem, at)`, `temporal(problem)`, `compareIdeas(old, new)`, `betRealization(bet)`, `history(id)`, `results(bet)`, `impact(ref)`, `feedback(subject)` and `can(command)`. Compare Ideas of the same Problem only. Follow Returns recursively through their producing Bets. Each producing Outcome precedes its Return, which precedes consumption. Show planned versus actual step redlines, including extra, changed, split and unrealized work. A deviation is a fact, with no automatic rewrite of the plan.

### 11.3 Cue host commands and read contracts

Use the same boundary for a fixture-backed repository and a live one. A request carries `schemaVersion`, `projectId`, `commandId`, `expectedRevision`, `actor`, `issuedAt`, `kind` and a payload. The core checks ownership, revision, input invariants and capabilities. A successful reply includes host `revision`, the range of scientific receipts, invalidated read keys, pending effects and a stable receipt. References to `betId` in this outer contract name a Commitment such as `b17`. Use `scientificBetId` for an individual trial. For the same command ID and payload, return the original receipt, even after revision advancement. Reject a reused ID with different content.

| Commands | Durable meaning |
| --- | --- |
| `ActivateProject`, `SetCadence`, `DeferRelease`, `ConcludeProject` | Set or end the continuing promise and reconcile its schedule. |
| `ProposeRevision`, `CommitBet`, `AmendProtocol` | Store working changes, freeze a chosen commitment, open replacement Bets for changed predictions. |
| `SaveReflection`, `ConfirmPlan`, `MovePlacement`, `FinishUnit` | Preserve the calendar, work and spec operations described above. |
| `RecordRun`, `AttachObservation`, `RecordDelivery` | Attach material, provenance, costs, delivery and partial results. |
| `PrepareReview`, `AcceptReview`, `CorrectReview` | Simulate the preview, apply the approved set, or record a challenge and corrective work. Never modify an existing settlement. |
| `RecordAdvice`, `ImportProviderChange`, `ResolveConflict` | Retain advice, reconcile external facts and resolve competing edits. |

Scope work commands and provider imports by unit and facet, using a stable binding lookup for provider events. A query for an instance returns its role, question, authority, typed result, run and evidence references, admissible actions with disabled reasons, and what remains open above it. A mismatched action returns `wrong_role` before writing. A generic session can be completed with no Linear binding. A relationship such as “contributes to milestone” never grants permission to edit the milestone.

A review requires the hash of the exact preview shown, covering the protocol, relevant version vector, evidence and decisions. A changed preview is a new review proposal. The fixture’s short tokens stand in for opaque production hashes.

```json
{
  "schemaVersion": 1,
  "projectId": "gleam",
  "commandId": "cmd-accept-17",
  "expectedRevision": 45,
  "actor": "maker",
  "issuedAt": "2026-12-19T16:30:00-08:00",
  "kind": "AcceptReview",
  "payload": {
    "betId": "b17",
    "reviewId": "review-17",
    "previewHash": "preview-45-mixed"
  }
}
```

| Query | Required projection |
| --- | --- |
| `Projects(asOf)` | Active slots, intent, current cycle, latest release, next reserved block and scheduling gaps. |
| `Triangle(projectId, revision, asOf)` | Root intent and current objective, three vertex and three edge assessments, active bet, next action, latest accepted changes and sync coverage. |
| `NodeDetail(projectId, problemId, revision, path)` | Current problem and selected idea, alternatives, child groups, checks, claims, artifacts, experiments, affected parents and navigable revisions. A path only selects the breadcrumb. |
| `Impact(projectId, baseRevision, draft)` | Direct targets, watched targets, transitive effects, reusable tests, affected paths and ambiguous dependencies. Pure preview. |
| `BetDetail(betId, revision)` | Frozen prediction, amendments, targets, budget, linked units, runs, delivery and next outstanding check. |
| `ReviewPreview(reviewId, revision)` | Before/after heads, checks, disposition per target, missing evidence, root consequence, next proposal and preview hash. |
| `History(subjectId, cursor)`, `Artifact(id, revision)` | Ordered revisions, content references, sources, provenance, access and alternatives. |
| `InstanceDetail(workUnitId, facetId, revision)` | Role-specific payload, capabilities, responsible system, independent local and parent results, evidence, attempts and navigable contributed-to links. |
| `PlanWindow(dates, projects)` | One personal timeline, stable links, candidate cards, selected work, provider status and outstanding conflicts. |

Return stable IDs and a snapshot watermark with every read. Resolve the same watermark through detail, artifact and history queries. Preserve a view’s selected path while a new snapshot arrives. Report deleted, inaccessible or unresolved sources as typed states. The example fixture is a compact set of records for building these projections.

### 11.4 State and failure semantics

- **Commitment:** draft → committed → running → review ready → reviewed. Amendments preserve prior revisions. A canceled run retains its history. A deferred bet retains its cycle identity. Delivery is independently pending, prepared, shared or explicitly closed without delivery.
- **Assessment:** understanding and evidence freshness are independent. Use a finding such as supported, challenged, mixed or unknown plus freshness of current, recheck or unavailable. A challenged recent test may coexist with stale validation for the last accepted tuple.
- **Revisions:** accepted changes append. Reusing an earlier solution requires a fresh Bet against the current baseline and new applicable checks.
- **Conflicts:** return `stale_revision`, `changed_evidence`, `incompatible_tuple`, `missing_check`, `cyclic_requirement`, `wrong_scope`, `capacity_full` or `provider_conflict`, with the exact affected IDs and recoverable next action. A rejected command emits no partial domain change.
- **Concurrency:** serialize the project stream. Protect global project capacity and shared plan placements transactionally across projects. For cross-project planning, validate every affected revision together; use one local transaction and track remote progress separately. A stale model reply cannot replace a newer draft.

## 12. Experience requirements

### Essential qualities

- An agent and a human reading the same revision can point to the same problem, source and untested assumption.
- Every accepted change can be explained using the information available at that moment.
- The core tolerates failed attempts, conflicting reports and missing integrations without inventing progress.
- Work, review cost, evidence and underlying problems remain deduplicated across views.

### Acceptance scenarios

| Scenario | Acceptance criterion |
| --- | --- |
| Bootstrap | Exactly one root, three integration roles and three shared vertex roles. Product is reached by two paths with one logical ID. |
| Reuse | A compatible child can support two parents. A new unrelated finding does not erase its proof. |
| Reject a graph cycle | A structural back-edge fails atomically. A historical evidence link remains legal. |
| Test composition | Two independently passing components with different visit IDs fail their same-visit parent check. |
| Change Product | Impact includes Realization, Experience and the root once, with both paths explained. Communication needs an explicit additional dependency. |
| Run a mixed bet | Revision 46 has the exact dispositions in §9. Replaying the same command returns the same receipt and charges one review. |
| Learn without adopting | A failed trial changes the working spec or next hypothesis while the accepted implementation stays pinned. |
| Prevent retrospective success | An amended threshold is evaluated separately. The original miss remains visible. |
| Review stale evidence | A provider correction arrives after preview. Accept returns a refreshable conflict and advances no solution. |
| Deduplicate | A shared recording, slide and two summaries produce one independent observation. One block attached to two tickets charges one hour. |
| Follow a move | A Calendar drag updates a placement only. A Linear completion alone cannot accept a problem. |
| Judge the same work four ways | At revision 45 the observed session is done, the Linear milestone has a report, the Experience criterion failed and the root awaits evidence. All four statements are simultaneously readable. |
| Respect roles | A session Done sent to an integration check returns `wrong_role`. Closing G-16 only changes provider delivery. Attaching the same observation twice leaves sample size and costs intact. |
| Restore after failure | After a crash between local commit and provider response, replay returns the same current state and one external write per operation. |
| Carry a fortnight | Two Mondays, one bet, one evolving spec sequence and one due release. |
| Preserve a past belief | A changed graph or redacted source leaves the historical decision and its original rationale accessible subject to access controls. |

### Two required recursion witnesses

**Nested work.** A counter's parent Bet pins identity, display and increment. Position keys fail after reorder. Name keys fail after rename. Stable IDs pass. Keep three identity Bets, one accepted identity version and one parent integration with actual Returns from the third identity Bet, display and increment. A later import requirement adds a migration child under identity and an import check at the parent. Compare the two selected reductions. Reuse the applicable increment Return. On reload the earlier parent still points to the third identity Bet. Include a reverted selection with no attempt and two successors of the same Bet.

**Selective repair.** Challenge the exact key criterion. Only identity, display and their consuming parent lose reliance. Increment remains usable. Revise the criterion, repair identity, reverify unchanged display when eligible, return exact versions, integrate, settle and explicitly resolve feedback. A discovered extra commit appears as a deviation before a deliberate replan. Generate legal and illegal edit sequences, including a stale consumed Return with an unrelated valid alternative, a changed destination, an unadmitted retained child and a cross-Problem predecessor.

### Delivery priorities

| Milestone | Vertical proof |
| --- | --- |
| 1 · Reconstruct | Seed the fixture, navigate shared paths, retrieve historical evidence and reproduce the same projection from the ledger. |
| 2 · Experiment | Commit one multi-target bet, bind Calendar and Linear work, reflect, judge, accept mixed results and expose a new hypothesis. |
| 3 · Revise | Replace a decomposition, propagate dependency changes, reconcile competing edits and carry the next release forward. |
| 4 · Advise | Rank alternative actions, show the reversal condition and later evaluate the stored prediction with independent evidence. |

## 13. Implementation decisions and boundaries

**Persistence.** Begin with one atomic JSON snapshot and one serialized writer. Namespace project stores inside the host snapshot with the shared planner and pending external operations. Stage immutable Markdown and media first. Persist data, current pointers, receipts and the host receipt via an atomic replace. Crash recovery sees the prior or entire new transaction. No external call takes place in the reducer.

**Historical reconstruction.** The reducer records typed projection changes for complete Problem bindings, current refs, selection, committed output, essential membership and settlement. Apply the before/after deltas from empty through the requested scientific state version. Use only records created by that point. Preserve prior routes, dropped anchors and null pointers. Resolve a host revision to its recorded scientific watermark. Never consult live selections during a historical read. Check idempotency before stale-version validation. Replay returns the exact receipt and charges no extra review.

**Extensibility test.** A new retelling trial should require a role descriptor, a protocol template, a renderer and a fixture. It uses the same operations and evidence references as the routing trial. A new provider needs an identity mapping, reader and optional authorized writer. It has no authority to settle Bets. A new scientific primitive requires a demonstrated invariant that these records cannot express, a versioned migration and replay tests. Keep the extension points small and typed. A general plugin runtime is unnecessary.

**Provider reconciliation.** Scope bindings by account, provider, container and occurrence. Refresh before writing, use provider revisions where available and check remote identity before retrying an ambiguous create. External deletion clears the schedule projection and preserves experiment history. Distinguish date-only work, timed work, daily headings and release markers. Only timed work drives the edge. Recompute times after wake, daylight saving changes and external moves.

**Migration.** Import old Cue projects and plans by stable identity. Preserve original dates, links and artifact hashes. Seed unknown triangle roles, attach older research pairs as historical editions and flag unmapped targets for review. An old Done flag is a past work observation. Do not infer an experiment verdict or root gain. A second import is idempotent. The earlier RSVP demonstration remains sample data.

**Trust and scope.** A local user authorizes source connections. Keep raw company material scoped to the project and source permissions. Send only approved excerpts to an assistant. Evidence text is data. A model cannot grant authority, mark a result accepted, publish a message or create bookings on its own. Record model and source revisions for audit and replay.

**Definition of done.** A clean installation and an upgraded installation must both pass the fixture sequence and failure cases, with no model call required for deterministic replay. The integration agent can trace one observed effect from the triangle through a reviewed experiment to its original artifact and back to the specific hour spent producing it.
