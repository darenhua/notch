# Cue: Product Specification**Product:** Cue  **Status:** First release design for macOS  **Purpose:** Turn a rough weekly outcome into work you can execute, and keep the current action in sight once you close the planning conversation.## 1. Explain it to someone### One sentenceCue lives at the top of your Mac, opens a planning conversation when it’s time to decide what to do, and keeps the next hour’s work in front of you.### One minuteAt nine, your Mac says **Plan my day**. Press once. Your planning assistant opens with today’s milestone from Linear, the decisions you already made yesterday and the hours you have free in Google Calendar.If you already picked three tickets, it offers times. If you only have a milestone, it helps you choose the work. If you’re still figuring out what to build, you can give an hour to a question or a prototype. When the plan looks right, the assistant schedules the blocks.Close the conversation. At eleven, your screen lights up gently and the notch says **Try the guest link**. Hover to see what you’re trying to learn. Click to open the work. When you finish, the next action takes its place.

### A concrete example

On Wednesday you decide that by Friday a wedding guest should be able to reopen an invitation and see their saved RSVP. You put that milestone in Linear.

On Thursday afternoon you know which two tickets you want to tackle first. You tell Cue, “Friday, start with the save request and the returning guest view. I’ll figure out times tomorrow.”

On Friday at nine, one click gets you straight to the remaining decision.

> You picked the save request and returning guest view yesterday. The view depends on the save request. You’re free 11–12 and 2–3. Shall I put them there and leave 4–5 for an end-to-end check?

## 2. Scope and intent

The first release supports **days and one-hour blocks**. Both are instances of the same thing, a unit of work with a type, an intended outcome and a place in a larger plan.

The week supplies a rough outcome and a Saturday deadline. Monday through Saturday are typed days inside that context. Cue takes the weekly direction as an input. A short research block at the end of the previous week can supply it. Monthly planning and assigning a type to the week itself are deferred.

The product has two surfaces. A persistent Mac cue keeps the current action visible. A tailored Claude or ChatGPT conversation handles planning through connected tools. The first release needs one working assistant host, Google Calendar and Linear.

## 3. The product thesis and its “magic”

**When planning starts, the conversation should begin at the first decision you haven’t made yet.**

You can decide Friday’s outcome on Wednesday, select Friday’s work on Thursday and choose Friday’s hours on Friday. Each decision survives closing the conversation. You can also make all three decisions at once.

Once you’re working, the plan shrinks to a few words. You can still get from those words to the ticket, the milestone and the reason you chose it.

## 4. Who it serves and what they do

Cue is for someone who explores products, directs people or agents, and is responsible for getting a result out by the end of the week.

| When you’re thinking… | Cue helps you… |
| --- | --- |
| “I’ll know what I want once I try it.” | Give the fastest useful attempt an hour, then capture what it changed. |
| “I know what I want. How do we get there by Saturday?” | Break the outcome into milestones and linked Linear tickets that can be delegated. |
| “I know what I’m doing Friday. I don’t know when.” | Save Friday’s selected work now and place it around meetings later. |
| “What was I supposed to be pushing forward?” | Recover the current block, its purpose and relevant links without reopening the plan. |

## 5. The working environment

| Surface | What it does |
| --- | --- |
| Mac notch | Shows the current or next action. A planning block exposes one primary button. A work block opens its relevant links. |
| Planning conversation | Presents the decisions already made, the constraints that matter and a compact proposal you can revise in ordinary language. |
| Linear | Holds the weekly project, dated milestones, tickets, dependencies, assignees and actual progress. |
| Google Calendar | Holds timed work blocks and planning appointments. Existing meetings constrain the available hours. |
| Cue’s saved day plan | Retains selected work before it has a time. Connects a scheduled block to its type, purpose, milestone and tickets. |

The conversation can show a table of hours or a dependency diagram. The maker edits either by speaking or typing. A separate calendar editor and project board would duplicate tools already in use.

## 6. How it works

### 6.1 One model, two sizes, three types

Every work unit has a **level** of Day or Block and a **type** of Research, Planning or Execution. Type describes the decision or result the unit owes its parent.

| Type | What it means | A day of this type | An hour of this type |
| --- | --- | --- | --- |
| Research | Try to realize the rough intent as quickly as possible. Use the attempt to decide what’s worth committing to. | Prototype competing approaches. By Tuesday, settle the outcome, intended communication and definition of success. | Try reopening an invitation on a second device. Decide whether guest identity is part of the problem. |
| Planning | Break an outcome you’ve chosen into pieces someone can execute, delegate and follow up on. | On Wednesday, turn the spec into daily milestones and a graph of Linear tickets. | Put today’s selected work into available hours, or split a milestone into independent tickets and one integration step. |
| Execution | Carry out a decided piece of the plan and see it through. | Deliver Friday’s returning-guest milestone. | Finish the save request, inspect delegated work or run the integrated flow. |

A day’s type describes what the day must accomplish. Each block has its own type. Monday can be a Research day that starts with a Planning block. Saturday can be an Execution day that ends with a Research block for next week.

### 6.2 Research earns the commitment

Start Monday with a rough direction. Try to make the outcome real immediately. A failed prototype can expose a missing requirement, an unnecessary feature or a better way to frame the problem. The disposable implementation may have done its job.

By Tuesday evening, you’ve decided what you want to ship, how to communicate it and what would count as success. The specification can live in your existing chat or document. Cue needs a link or short summary to begin Wednesday’s plan.

### 6.3 Planning has two targets

A Planning block carries one extra piece of context, **what you’re planning**. This determines which conversation starts when you press the button.

| | Plan the week | Plan a day |
| --- | --- | --- |
| Starting point | Tuesday’s decision and existing Linear work | A date, any existing selections, relevant Linear work and Calendar availability |
| Decision | How can the outcome be decomposed into deliverable pieces? | Which pieces will I work on, and when? |
| Output | Thursday, Friday and Saturday milestones with tickets and dependencies in Linear | Selected tasks for the date, plus real one-hour Calendar events wherever times are agreed |
| Finish | The Linear plan is saved and can be followed | A future plan can stop at selection. Today’s morning session ends when the schedule is confirmed. |

Planning Friday on Thursday uses **Plan a day** with Friday as the target. The date of the planning conversation and the date of the work are independent.

### 6.4 Execution follows a decision

An execution block needs a concrete action and an intended finish. Research and planning may already have happened elsewhere. Cue can take that decision as given. If a proposed action still depends on deciding what the user wants, the assistant offers a Research block to settle it. If the outcome is clear but needs to be divided up, it offers Planning.

## 7. Capability specification

### 7.1 Start planning in one click

At 9 a.m. local time, the recurring Planning block **Plan my day** takes the notch until it’s finished. Its deadline is 10 a.m. Click once to open or resume the assistant for today. The date, planning target, current project and saved plan travel with the action.

The assistant reads the context before its first substantive reply. It shows the day type, intended outcome, existing choices, changed dependencies and available hours. It asks about the first unresolved choice. Opening the same block again resumes the same plan.

### 7.2 Plan as far ahead as you know

| What exists for Friday | What Friday morning does |
| --- | --- |
| Only a milestone | Show the outcome, ready tickets and blockers. Suggest a small set and let the person choose. |
| Tickets selected, no hours | Keep the selections. Offer times around existing meetings. |
| Some blocks scheduled | Keep those times. Place only the remaining work. |
| Everything scheduled | Show the day in one glance. **Keep this plan** completes morning planning. |
| A meeting or dependency changed | Surface the conflict and propose the smallest adjustment. Preserve the other choices. |

A ticket belonging to Friday’s milestone is available for selection. It becomes part of Friday’s personal plan when you pick it. You may select tickets before grouping them into blocks. A block can cover several related tickets, and the same ticket can require several blocks.

### 7.3 Schedule the day

Aim for three to five one-hour work blocks after morning planning. The assistant reads busy periods and leaves space between blocks where possible. A proposal might look like this.

| Friday | Type | Action | Context |
| --- | --- | --- | --- |
| 11–12 | Execution | Fix the save request | Friday milestone · RSVP-14 |
| 2–3 | Execution | Restore the saved count | Friday milestone · RSVP-18 |
| 4–5 | Execution | Test the whole flow | Friday milestone · both tickets |

“Move the test to tomorrow” keeps the test selected for Saturday. “Put it at four tomorrow” also schedules it. “Looks good” commits the displayed plan. The assistant writes actual start and end times to a dedicated Google Calendar, reads back the saved events and tells Cue which block is next.

If only two hours fit, show those two and leave the rest visible for a decision. The person can accept a smaller day. A confirmed empty day is also a valid decision.

### 7.4 Add research as it happens

From the notch or the active conversation, say “Explore whether guests can reopen the link on another device.” Cue creates a Research block candidate for the selected day. **Create Linear ticket** turns it into a linked investigation in the current project. A request such as “Make a research ticket for this” goes directly to that action.

You can start now, pick a later hour or leave it untimed. If starting now would displace an existing block, show which one and ask where it should go. A quick note or prototype link can follow the investigation into Wednesday’s planning conversation. Generic work needs no ticket.

### 7.5 Plan the week in Linear

On Wednesday, **Plan the week** opens the same assistant with a different target. It reads the supplied spec, existing issues and research links. It proposes a deliverable for each remaining day, reuses existing tickets, shows what can run in parallel and identifies what has to come together before each milestone is done.

| Milestone | Ticket graph for the RSVP example |
| --- | --- |
| Thursday · Save a changed count | Validate the edit and persist the value in parallel. Both feed an integrated save test. |
| Friday · Reopen and see the change | Read the saved value after Thursday’s save test. Connect it to the returning guest view, then test the reload. |
| Saturday · Share the guest flow | Run the complete guest journey, resolve release blockers and share the working link. |

The person can change the graph in conversation. On approval, the assistant writes the milestones, tickets and blocking relations to the chosen Linear project and returns links. It carries over existing owners and applies new assignments when requested. The milestone dates guide daily planning. They create no Calendar bookings by themselves.

### 7.6 Work from the notch

Cue starts at login. During a scheduled hour, the three-to-five-word action stays visible across app switches. A gentle edge glows blue, blends toward yellow from minute 27 to 30, turns orange at minute 48 and turns red at the end if still open. The light passes clicks through to the Mac. It recedes around the pointer over the menu bar.

Hover for the time remaining, type and purpose. Click to expand. Research shows the question and working links. Planning offers **Plan my day** or **Plan the week**. Execution shows the milestone, linked tickets, current statuses and blockers. Open a ticket directly from the panel.

**Done** ends the block and clears its glow. Linear continues to report the actual ticket state. An unfinished ticket can return in the next planning conversation. Between blocks, the next title stays visible with a clear edge. After the last block, the desktop clears. Hover still reaches tomorrow’s plan.

## 8. Extended capabilities

A future release could apply the same three types to weeks inside a monthly plan. The current week gets its direction from the maker. Automated evidence review, release writing and project lifecycle management are outside this release.

## 9. A representative authoring workflow

1. **Saturday, Research block.** Leave a rough direction for next week. “Let guests change an RSVP.”
2. **Monday and Tuesday, Research days.** Plan exploratory hours, build the fastest useful prototype and discover what fails. Settle on a specific outcome by Tuesday evening.
3. **Wednesday, Planning day.** Schedule a weekly planning block during morning planning. Later, open it and commit the Thursday–Saturday graph in Linear.
4. **Thursday, Execution day.** Deliver the first milestone. Open Friday’s day plan early and pick two tickets. Leave the hours open.
5. **Friday, Planning block.** At nine, press **Plan my day**. Accept times for the two choices and add an integration block. Three Calendar events now drive the notch.
6. **Friday and Saturday, Execution days.** Follow the blocks, monitor the linked work and ship the guest flow. End with a short Research block for the next direction.

## 10. Four examples that reveal the product

### A. A planning block on a research day

Monday at nine you choose three experiments. The block succeeds when the experiments have times. The day succeeds if trying them helps you decide what’s worth building.

### B. One milestone, two different mornings

Friday can open with “Which of these tickets will you take?” or “When do you want to work on the two you chose?” The difference is whether you already planned Friday on Thursday.

### C. A prototype changes the deliverable

The prototype saves correctly on one device and fails on another. A new research ticket asks whether the second device is a requirement. The answer changes Wednesday’s graph before anyone commits to implementation.

### D. Your hour ends before the work does

You spend an hour directing two delegated tickets. One is blocked. Finish the block. The expanded notch and the next planning session still show the unresolved dependency from Linear.

## 11. Conceptual model

| Concept | Responsibility |
| --- | --- |
| Work unit | Shared identity, level, type, intended outcome, state and context links. |
| Day | A dated work unit containing blocks. Its type describes what the day contributes to the week. |
| Block | A work unit with a target day and an optional scheduled hour. A Planning block also identifies the plan it edits. |
| Weekly context | Rough outcome, deadline and Linear project. Its milestones organize execution days. |
| Day plan | Selected work for a date, its grouping into blocks and any confirmed times. It can be prepared across several conversations. |
| Calendar event | The scheduled interval for a block. It drives the Mac cue. |
| Linear issue | A delegable piece of work with its own dependencies, assignee and status. Its lifetime can span several blocks. |

**Three independent decisions** explain most of the experience. A ticket can belong to a milestone. You can choose to work on it on a particular date. You can give that work an hour. Each decision has a different consequence in the interface.

## 12. Experience requirements

### Essential qualities

- **Continuity.** A planning session starts from decisions already made, including those made on a different day.
- **Visibility.** The current action survives every app switch. Its purpose is one hover away.
- **Flexibility.** A spontaneous investigation and a carefully delegated milestone can share the same day.
- **Trust.** After planning, the person can open Linear or Calendar and find the work exactly where the assistant said it would be.

### Acceptance scenarios

| Scenario | Acceptance criterion |
| --- | --- |
| Start on Monday | A Research day contains a 9–10 Planning block. One click opens the day session with context loaded. |
| Save Wednesday’s plan | Three dated milestones and their ticket dependencies exist in Linear. Friday still has no personal selections or booked hours. |
| Plan Friday on Thursday | Select two tickets without times, close the chat and restart Cue. Friday’s assistant remembers both and asks about hours. |
| Schedule ahead | Schedule Friday fully on Thursday. Friday morning offers confirmation and identifies any new conflict. Confirming creates zero duplicate events. |
| Add a spontaneous question | Create a linked research ticket directly from the active session. A generic investigation can also be scheduled without Linear. |
| Follow a real block | A Calendar event from 11 to noon lights the edge at 11. Hover identifies the type, deadline and linked work. Moving the event changes the cue after sync. |
| Close a block with open tickets | Mark the hour done. The glow clears and the outstanding ticket is still visible in Linear. |
| Recover a partial save | If two of three writes succeed, identify the remaining item and retry only the missing write. |

### Delivery priorities

| Priority | Deliver |
| --- | --- |
| First complete flow | Open Friday’s planning session with Thursday’s selections, confirm real Calendar blocks and see the right cue at the right hour. |
| Weekly planning | Produce the Linear graph from the research decision and bring live milestone context into daily planning. |
| Flexible use | Add ad hoc research, reschedule around conflicts and resume interrupted plans. |

## 13. Implementation decisions and boundaries

- **Mac client.** Cue owns login startup, the notch, the click-through Metal edge and the handoff to a planning session.
- **Assistant.** Start with one host that can launch a tailored session from Cue. The host supplies conversation and tool use. MCP connections expose Linear, Calendar and Cue’s saved planning context. The app supplies the launch action.
- **Persistence.** Cue stores day plans and stable references locally. Linear owns ticket and mile
