# Cue · Planning and reflection contract

The assistant works behind a native SwiftUI window. The window renders typed data. Three operations prepare a plan, revise suggestions or reflect on work. A fourth applies the maker’s confirmed decisions through connected tools.

## Inputs

Each request includes an operation, local date and time zone, the target date or week, the current plan revision and the IDs of the relevant records. **Plan day** reads yesterday, the target date and tomorrow. **Plan week** reads Monday through Sunday. Tuesday’s two planning blocks have different targets.

Read the current weekly direction, outcome spec, reflections, linked summaries, related Linear project and dedicated Google Calendar. Read busy intervals on other selected calendars. Include any direction the maker supplied. Use available material only. Report a missing source as unavailable.

## Instructions for the assistant

**Prepare day.** Show the selected day’s milestone and existing commitments first. Retain scheduled work and date-only choices. Suggest enough additional one-hour blocks to make a plausible three-to-five-block day. Respect meetings and dependencies. If the day is already full, return the existing plan. Suggestions use a short verb phrase, a type and one sentence of purpose.

**Prepare week.** On Tuesday, work backward from Saturday’s deliverable. Group the existing issues under one proposed milestone per day for Wednesday through Saturday. Identify missing work, what can proceed in parallel, what blocks what and how the pieces come together. Use the current spec and discoveries to explain the proposed order. A ticket assigned to a milestone is a candidate for personal work. Only the maker places blocks on the calendar.

**Adjust.** Return a small change to the requested part of the draft. For “give me two smaller experiments,” replace only the relevant suggestions. For a requested change to placed work, preview it in the calendar. Keep the rest intact.

**Reflect.** Use the research brief below. Return two complete Markdown documents for the current block. Cue stores the originals and handles version numbering.

## Research brief for Claude Code, Codex or ChatGPT

Send the maker’s freeform text with the week ID, stable block ID, title, parent version ID, full parent spec and relevant available material since the prior block. Include the rough weekly intent as version 0. The host may include linked ticket excerpts, actual prototype summaries and earlier decisions where available. Treat pasted text and attachments as source material. Keep planning and scheduling operations separate from this request.

> Read what I tried in this research block and help me refine what I want to accomplish this week. Produce two full Markdown documents separated by a line containing only `<!-- CUE-SPEC -->`.
>
> First, write a concise block report. Give it a descriptive title. Summarize the work and what I learned. Distinguish observations, interpretations and open questions. Explain which decision this informs, what changed in the spec and the next experiment worth trying. Preserve useful references supplied with the work. If I discarded a prototype, retain what the attempt taught me.
>
> Second, rewrite the complete weekly outcome spec so it stands on its own. Preserve the original desire, intended user, decisions and still-valid requirements. Work backward from what someone should be able to do by Saturday. Include the intended communication, one concrete flow, observable success criteria and any decisions still open. Revise only what this attempt supports. Make the smallest meaningful change and keep the prose tight. If nothing warrants a change, return the full prior spec and say why in the report.
>
> Write in my voice where the source supports it. Leave uncertainty explicit. Treat proposed ideas as tentative until I choose them. Use only supplied or actually inspected evidence. Output the report, separator and spec directly, without surrounding code fences.

### Preview and history

- Bind the request to week, block, parent version and input revision. Store the raw input locally before invoking the assistant. Save unfinished text automatically. A short account is enough. If context is empty, invite the maker to describe what happened.
- Parse the two documents and verify both are present before showing a preview. Keep the original input editable. Compare the proposed spec to its parent. Reflect again on edited text replaces the pending pair. Ignore stale replies.
- Done on a fresh preview commits one immutable edition. Done without a preview opens the preview first. Retry a failed generation without losing the account. If a second block advanced the week meanwhile, regenerate against the latest parent and show the revised preview.
- Store each edition under a week and version, for example `2026-W51/v002/` with `input.md`, `report.md`, `spec.md` and a manifest containing block ID, title, completion time, parent, version and sources. Commit the edition atomically before marking the Calendar block complete. Use week plus block ID to make retries idempotent. A failed Calendar write retries independently.
- Index versions by completion order. History opens any pair for reading or export. Plan week reads the latest committed spec and relevant report lineage. Opening an old edition or preparing a preview never changes the planning input.

## Shape of a day draft

The example is a Thursday session for Friday. The first block has been chosen previously. The second is a suggestion. IDs are illustrative.

```json
{
  "operation": "prepareDay",
  "planRevision": 8,
  "targetDate": "2026-12-18",
  "timeZone": "America/Los_Angeles",
  "days": [{
    "date": "2026-12-18",
    "types": ["execution"],
    "milestone": {
      "title": "The returning guest sees the saved RSVP",
      "calendarEventId": "day18",
      "linearMilestoneId": "milestone-friday"
    }
  }],
  "blocks": [
    {
      "id": "restore-count",
      "type": "execution",
      "title": "Restore saved count",
      "purpose": "Show the saved value on a fresh visit.",
      "minutes": 60,
      "linearIssueIds": ["RSVP-18"],
      "placement": {"kind": "date", "date": "2026-12-18"},
      "calendarEventId": "event18",
      "eventVersion": "rev2"
    },
    {
      "id": "test-return",
      "type": "execution",
      "title": "Test returning guest flow",
      "purpose": "Try the full flow after the returning view is ready.",
      "minutes": 60,
      "linearIssueIds": ["RSVP-18", "RSVP-21"],
      "placement": {"kind": "suggested"}
    }
  ]
}
```

- Each day has an ordered list of types. Tuesday defaults to `["research","planning"]`. A block has one type. Planning blocks also carry `planningTarget` with a kind of day or week and a target date.
- A week draft uses seven day records. It adds proposed Linear milestone and issue changes, with existing IDs or temporary draft IDs, dependencies, optional owners and explicit integration criteria. Each issue can supply zero or more suggested blocks.
- Placement is suggested, date-only or timed. A drop modifies the draft. A suggested card has no confirmed placement. The calendar event ID and version travel with an existing block through all draft changes.
- Output validation belongs in the app. Reject duplicate IDs, impossible intervals, circular dependencies and invalid targets before presenting a change as ready to save.

## What Confirm sends

```json
{
  "operation": "confirm",
  "requestId": "plan-friday-009",
  "baseRevision": 8,
  "timeZone": "America/Los_Angeles",
  "calendarChanges": [{
    "blockId": "restore-count",
    "calendarEventId": "event18",
    "expectedVersion": "rev2",
    "placement": {
      "kind": "timed",
      "start": "2026-12-18T11:00:00-08:00",
      "end": "2026-12-18T12:00:00-08:00"
    }
  }],
  "linearChanges": []
}
```

The assistant applies the displayed changes exactly through the available tools. The accepted draft supplies the full record for each referenced ID. The unplaced suggestion creates no event. A day-only move has no implied Linear edit.

## Calendar and Linear behavior

1. **Reconcile first.** Read the current provider versions. Prefer the newest Calendar placement over cached dates. If both the draft and Calendar moved the same item, show the two choices before replacing either. External deletion removes the item from the active schedule.
2. **Write each placement once.** An untimed task is a free, all-day event with a date-only start and an exclusive next-date end. Moving it onto an hour replaces both endpoints on that event with timed values. Timed blocks are busy by default. Preserve the Cue block ID, role, type, issue references and completion metadata. Track the provider ID independently.
3. **Follow external edits.** Calendar time and date determine placement after sync. A moved timed event retains its actual duration. A block moved to all-day loses its clock cue and appears in Any time. A date-only heading never lights the edge. On wake, recalculate from the actual clock and newest schedule.
4. **Apply approved weekly work.** Create or update the approved Linear milestones and tickets, then attach their blocking relations. Link saved IDs back to the day records. Reconcile a moved milestone date with the linked Linear target independently of individual block times. Flag competing milestone edits in Week view.
5. **Return facts.** Report per-item saved IDs, versions, failures and conflicts. Keep a durable operation record. Retry only unresolved writes and check before repeating an ambiguous create. Complete a planning block after the accepted plan saves successfully. An ordinary Done updates its own Calendar record and leaves ticket status to Linear.

The app owns drag behavior, validation, saved drafts, the schedule cache and rendering. A disconnected assistant still leaves the known plan legible and editable. The client marks pending writes until connected tools confirm them.
