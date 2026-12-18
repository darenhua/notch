# Charter

Spec of **Notch (Cue)**, drafted from the intent documents. Every line cites where it came from.

## Who it is for and what it does

- Cue turns a rough weekly outcome into executable work and keeps the current action in sight after the planning conversation is closed. (doc:spec.md:1-1)
- Cue is for someone who explores products, directs people or agents, and is responsible for getting a result out by the end of the week. (doc:spec.md:31-31)
- The first release needs one working assistant host, Google Calendar and Linear, with a persistent Mac cue and a planning conversation as the two surfaces. (doc:spec.md:19-19)
- The assistant works behind a native window that renders typed data, with three operations to prepare a plan, revise suggestions or reflect, and a fourth that applies the maker's confirmed decisions through connected tools. (doc:spec-chat.md:3-3)
- Give a maker and their agents a durable, inspectable account of what they are trying to change, why they chose an experiment, what happened and which understanding survives it. (doc:Specs/Projects/01-functional-core.md:5-5)
- Each project is an idea about how to solve a problem and each week's commitment is a test of a specific change; Cue keeps lost job, wrong expectation and invisible continuation as different questions and ties each claim to its version, people, conditions and evidence. (doc:Specs/Projects/01-functional-core.md:14-20)
- Make a project's current understanding visible, let the maker choose a change worth a week, and bring the result back to the exact problem that motivated it. (doc:Specs/Projects/02-projects-experience.md:5-5)
- The maker opens a project, sees where idea, product and people fall out of step on the triangle, inspects the evidence, commits a bet, and on Saturday sees expectation beside outcome and presses Accept to keep what worked and record what still needs explaining. (doc:Specs/Projects/02-projects-experience.md:14-24)

## Outside the spec

- Monthly planning and assigning a type to the week itself are deferred. (doc:spec.md:17-17)
- The product must not duplicate a calendar editor or project board; the conversation can show an hours table or dependency diagram that the user edits by speaking or typing. (doc:spec.md:50-50)
- Automated evidence review, release writing and project lifecycle management are outside this release. (doc:spec.md:151-151)
- A general plugin runtime is unnecessary and new scientific primitives require a demonstrated invariant, migration and replay tests. (doc:Specs/Projects/01-functional-core.md:587-587)
- After the first review the advisor's context expands through permissioned adapters and an integration's absence is visible in the diagnosis, while local triangles, side-by-side interventions and advice track records are later. (doc:Specs/Projects/02-projects-experience.md:693-695)
- The rendering technology. The spec says what a screen contains and does, not that it is SwiftUI.

## Amendment: UI is inside the spec

Clause 1.4 of the Spec jigsaw specification lists screens as hosts. For this project UI gets its own branch of the tree: navigation, flows, screens and components, each tested by an HTML reproduction a person approves by eye.

## Sign-off

- Drafted: the agent proposes, the owner approves the grouping.
- Specified: the owner approves the section text.
- Verified: the owner rules that the reproduction matches the real UI.
