# Cue for macOS

**Click Preview edge on the welcome screen or in Settings → Reminders.** Move the pointer across the menu bar during the 12-second preview. The preview runs through all four colors without changing your plan. Cue runs on macOS 14 or later. The release build includes Apple silicon and Intel code.

## Use Cue

1. Pick **Open Cue when I log in** if you want automatic startup. Enter a weekly goal or start with an empty day. A Sunday goal starts the coming Monday.
2. In **Day**, add a block. Give research a question or execution a concrete finish. Turn on **Now** to start an hour, or drag a card onto an hour, a date, or **Any time**.
3. Choose **Review** and **Confirm**. A suggestion stays local until you place it. An untimed block stays out of the reminder queue. **Keep this plan** can finish empty morning planning.
4. Close the planner. Hover at the top center of the display to see the current block. Click to pin, click outside to dismiss, or right-click for quick actions. Buttons and rows take on the current reminder color as you hover, even when another app has focus. Open the menu bar circle to reopen, pause, or quit.
5. Use **Done** to finish. For research, write what happened, click **Reflect**, review the report and weekly spec, then click **Done**. Open **History** to read or export an edition.

The edge starts blue, goes yellow around halfway, orange at 80% and pulsing red at the deadline. At normal brightness, a solid band covers the upper half of the menu bar. Moving wisps cover the rest and fade into the desktop. Both pull back around the pointer so you can read and click the menus. The sides and bottom have a narrower band. Adjust the display, brightness, menu bar inset, reduced motion and optional generic notifications in **Settings → Reminders**.

Morning planning runs from 9 to 10 on Monday through Saturday by default. The unfinished morning reminder stays first until confirmation. Other late blocks yield to the next block. **Settings → Planning** controls recurring days and suggested hours. Closing the window leaves Cue in the menu bar. Quitting stops reminders.

## Projects preview

Choose **Projects → Explore example** for the read-only Gleam walkthrough. Select a corner or a side. From Experience and Realization, **Product** opens the same finding. The list button offers the same choices as the triangle.

In **My projects**, enter a release objective and add findings to any of the six questions. **New project** offers weekly or every-other-week releases. The five active slots include Gleam. Archive keeps your notes and frees a slot. The dates on this map are planning cues. The calendar, provider destination and weekly planner remain shared as in Cue 1.1.

The [core contract](Specs/Projects/01-functional-core.md) and [Mac experience](Specs/Projects/02-projects-experience.md) describe the larger agent prototype. The [synthetic example](Tests/Fixtures/gleam-resume.json) is separate from your data.

## Plan a week

Enter the Saturday outcome and any source material in **Week**. **Plan week** proposes Wednesday through Saturday milestones. Edit owners, checks and dependencies before approving. Selecting a ticket in **Day** records a personal choice separately from its milestone. Try **Suggest times** for a calendar preview. You can confirm fewer than three hours.

Local mode works without an account or background server. It provides editable outlines. Select a suggestion and use `split`, `any time` or `tomorrow` for local adjustments. Freeform planning and assisted reflection use the optional Claude Code or Codex integration.

## Connect a workspace

Open **Settings → Connections**. Personal is your existing plan. A new workspace has a separate on-disk database and its own calendar and project credentials. Only the active workspace syncs and shows reminders. You can keep everything on this Mac by leaving the calendar and project unconnected and choosing **Local**.

| Destination | What to do in Connections |
| --- | --- |
| Google Calendar | Choose **Connect Google Calendar**. If setup opens, enable the [Calendar API](https://console.cloud.google.com/apis/library/calendar-json.googleapis.com) and import the JSON for a [Desktop app client](https://console.cloud.google.com/auth/clients). Sign in in your browser. Find or create the dedicated Cue calendar. Choose other calendars for busy times. |
| Apple Calendar | Choose **Use Apple Calendar** and allow EventKit access. Pick a writable source, including any Google account already in macOS Calendar. Cue finds or creates its named calendar there. Cue verifies the local store. The account delivers changes to your other devices. |
| Linear | Choose **Connect Linear**. If needed, register a [Linear OAuth app](https://linear.app/settings/api) with PKCE and the exact callback `http://127.0.0.1:53682/callback`. Enter the public client ID and sign in. Select the project and, when several teams are available, the team for new issues. A personal key is also supported. |
| Todoist | Choose **Use Todoist**, enter a [personal API token](https://app.todoist.com/app/settings/integrations/developer), and select a project. Tasks, descriptions and dates sync through the [Todoist API](https://developer.todoist.com/api/v1/). Milestones, dependencies and reports stay local. |

**Linear project documents.** Saving reviewed reports is enabled for newly selected Linear projects. For an existing project, check **Save reviewed research reports to Linear Documents**. In Reflect, read the Report tab and check the project shown above **Done**. Turn off the checkbox for a private edition. The report may contain verbatim notes, especially when using the local template. Cue sends the report and its title to the project, with no separate notes or weekly spec attachment. History shows the resulting link or lets you publish a local report after confirmation. Each published edition has a stable document UUID so retries can recover a lost response. The [Linear schema](https://github.com/linear/linear/blob/master/packages/sdk/src/schema.graphql) defines the document mutation and project association.

**Changing destinations.** Switch the project in the picker before linking work. After linking, use **New workspace** for a different project, provider or account. Sync keeps queued changes bound to their original account and destination. Disconnect removes the local credential. It leaves remote records in place and pauses pending writes until the same account reconnects. Closing a block in Cue leaves the external task status unchanged.

**Planning assistants.** Use **Check sign-in** for the CLI already installed on this Mac. Choose Local, Claude Code or Codex in the segmented control. Checking sign-in only checks status. Preparing or adjusting a plan and reflecting can send relevant work, reports, tickets, times and notes to your chosen assistant. Account usage limits may apply. Cue reviews the structured reply and requires confirmation before writing a plan.

- **Claude Code** opens `claude auth login` in Terminal. Return a browser code to that prompt if one appears. Claude receives the requested snapshot and can read the same data through Cue’s local read-only MCP tool. See [Claude Code authentication](https://code.claude.com/docs/en/authentication) and the [CLI reference](https://code.claude.com/docs/en/cli-reference).
- **Codex** opens `codex login` in Terminal. Expand its options for `codex login --device-auth` if supported by your account. Cue uses an ephemeral, read-only session with a scoped prompt. See [Codex authentication](https://developers.openai.com/codex/auth/).

## OAuth setup for a build

1. Register the Google Desktop and Linear clients once for the build. For a test audience, include the accounts that should be able to sign in. Follow [Google’s native OAuth flow](https://developers.google.com/identity/protocols/oauth2/native-app), [Calendar scopes](https://developers.google.com/workspace/calendar/api/auth) and [Linear’s PKCE flow](https://linear.app/developers/oauth-2-0-authentication). Cue requests the app-created calendar, calendar list and free/busy scopes from Google and read/write access from Linear.
2. Copy `.env.example` to `.env` in this folder and add the two public identifiers. `Scripts/package.sh` accepts only these public IDs as app settings. For Xcode, set `CUE_GOOGLE_CLIENT_ID` and `CUE_LINEAR_CLIENT_ID` as user-defined build settings. Without registrations, Cue shows the setup forms in Connections.
3. For one Mac, set the same keys in `~/Library/Application Support/Cue/.env` or enter them in Connections. A Google Desktop client that requires a secret can use the JSON import or a private `CUE_GOOGLE_CLIENT_SECRET` in that local file. Keep that file owner-readable only. Never ship it. The imported secret is stored with the grant in Keychain.

Cue follows the browser and local callback approach used by [VS Code](https://github.com/microsoft/vscode/blob/main/extensions/github-authentication/src/flows.ts) and [Codex](https://github.com/openai/codex/blob/main/codex-rs/login/src/server.rs). [GitHub CLI’s OAuth library](https://github.com/cli/oauth) illustrates the trade-off between browser and device flows. For Google and Linear, Cue binds only to `127.0.0.1`, uses S256 PKCE and a fresh state, and validates the callback host, port, path and state. Google gets a temporary port. Linear uses its registered port. If a browser cannot return, paste the **full return URL** into the pending sign-in’s secure field within four minutes. Treat that URL as private. The assistant CLIs handle their own code exchanges and keep their own credentials.

## Replace a provider

Use [Adapters.swift](Cue/Services/Adapters.swift) to implement `CalendarAdapter` or `ProjectAdapter`. Map the provider’s API to typed entries, project snapshots and verified receipts. Set capabilities in [Domain.swift](Cue/Core/Domain.swift), wire authorization and setup into Connections, and register the implementation in `Adapters.standard`. [AssistantHosts.swift](Cue/Services/AssistantHosts.swift) defines the independent assistant interface.

For a database-only installation, the built-in SQLite repository owns the plan, task graph, reports and pending writes. Read `cue_schedule`, `cue_milestones`, `cue_issues` and `cue_research` with a read-only connection. Keep one writer. A custom deployment can supply its own `WorkspaceRepository` through `AppDelegate.openRepository` and inject providers through `makeAdapters`. Preserve atomic workspace saves, immutable editions and the retry journal. Older serialized field names are retained for compatibility.

## Data and removal

Cue keeps Personal at `~/Library/Application Support/Cue/`. It holds `Cue.sqlite`, its journal files and `Editions/<week>/vNNN/` with the original notes, report, spec and manifest. Additional workspaces live in `~/Library/Application Support/Cue Workspaces/<UUID>/`. These local files and exports can contain private information. Provider tokens and keys use macOS Keychain. Direct calendar sync writes timing and Cue metadata into the dedicated calendar. The local server for OAuth is bound to the loopback interface only while connecting.

1. Use **Settings → Data & help** to export records or show the data folder. **Archive and start fresh** preserves a dated copy and quits.
2. To uninstall, disable **Open at login**, disconnect accounts in each workspace and quit from the menu bar. Revoke app access or API keys at each provider if desired. Mac calendar permission is managed under Privacy & Security.
3. Move Cue.app to Trash. Local data, archives, exports and remote calendar or project records remain in their respective locations.

## Build and test

Open `Cue.xcodeproj` in Xcode, select the shared **Cue** scheme and run on **My Mac**. There are no third-party Swift packages. The app uses AppKit, SwiftUI, MetalKit, EventKit and SQLite. The bundled Metal shader compiles at runtime.

| Command from this folder | Purpose |
| --- | --- |
| `Scripts/check.sh` | Build Debug and replay critical data contracts, planning, recovery and OAuth loopback callbacks with simulated provider responses, Calendar, Linear documents, Todoist and both CLI hosts. Uses the JSON examples in spec-chat.md and a Python 3 stand-in. |
| `.build/Build/Products/Debug/Cue.app/Contents/MacOS/Cue --check-logins` | Check installed CLI sign-in status without sending a prompt. |
| `.build/Build/Products/Debug/Cue.app/Contents/MacOS/Cue --fixture research 78 --notch` | Explore the overdue research panel in memory. Also try `--fixture execution 18` or `--fixture planning 0`. Quit the preview from its menu. |
| `.build/Build/Products/Debug/Cue.app/Contents/MacOS/Cue --fixture execution 18 --lifecycle` | Exercise the real renderer and panels for roughly 15 seconds, including a simulated sleep and wake. |
| `Scripts/package.sh` | Archive both architectures, apply a local ad-hoc signature, mount the DMG to verify it, then write the app, image and SHA-256 file to dist. |

The local DMG is for development on this Mac. It has no Developer ID or Apple notarization. For public distribution, provide a Developer ID Application identity in `CUE_SIGN_IDENTITY` and an existing notarytool Keychain profile name in `CUE_NOTARY_PROFILE`. Run `Scripts/package.sh distribution` to sign, submit, staple and verify the app and image. Publication is separate. Verify live accounts, login after reboot, the destination display configurations and a quarantined download on another Mac before distributing.
