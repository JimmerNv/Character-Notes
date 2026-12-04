# Character-Notes

Character-Notes packages **CharNotes** for **WoW Forever only**. It keeps account-wide character notes, marks selected players, and offers optional group alerts, tooltips, context-menu actions, data transfer, and opt-in addon-message sharing.

## Installation

1. Download the release ZIP and extract it into the WoW Forever `Interface/AddOns` directory.
2. Confirm that the installed path is `Interface/AddOns/ElvUI_CharNotes/ElvUI_CharNotes.toc`.
3. Start the game and enable **CharNotes** on the AddOns screen.

The repository name is deliberately different from the installable folder name. The ZIP contains exactly one top-level folder: `ElvUI_CharNotes`. 

## Chat tag icons in ElvUI and WIM (v1.13.20)

WoW Forever may display a character as `Arthemo Arcus` in chat, while
its tooltip, target frame and Character Notes entry identify it as
`Arthemo-Arcus`. Chat and WIM now recognize this **existing, unambiguous**
space/hyphen alias without renaming any saved note, changing a character's
explicit realm, or guessing if no matching entry exists. Normal exact matching
continues to take precedence.

For ElvUI's Chat module, CharNotes registers with the public
`Chat:AddPluginIcons()` hook. ElvUI places the icon **before the sender's
clickable name**, not before the message body. The previous ChatFrame
message-prefix fallback is suppressed on ElvUI chat frames once the plugin
is active, and likewise on WIM frames when WIM's native sender-link modifier
is active. The fallback stays available when neither integration is installed.

`/cn status` displays whether the ElvUI plugin registered and aggregate
rendering/secret-value counters. It does not disclose player names or notes.
In-game verification is still necessary on the WoW Forever client.

## WIM chat icons and sender matching (v1.13.19)

When **WIM (WoW Instant Messenger)** is installed, CharNotes adds a second
independent display path for the tag icons enabled for chat. The WIM player
conversation title shows the partner's icons even if WIM changes the chat line
format or removes the usual player hyperlink. Standard chat filters and WIM's
string modifier continue to work separately. The optional WIM module uses
WIM's `OnWindowCreated`/`OnWindowShow`/`OnWindowPopped` API; it does not modify
WIM's source or protected chat handling. Tags and saved notes are preserved. Incoming senders sometimes omit the realm even though a note is saved under `Name-Realm`: the shared chat/WIM resolver now finds a unique matching character across realms when the sender provided no realm. It refuses to guess when multiple characters share the name or a conflicting explicit realm was provided. `/cn status` displays aggregate counters for unmatched, ambiguous and realm-omitted matches without logging names or message contents. To check a specific player, target them and run `/cn iconcheck`, or run `/cn iconcheck Name[-Realm]`. It reports only the lookup reason and tag counts, not the player name or note text.
Battle.net (account) windows are not assigned character tags without a verified
character identity.

Use `/cn status` after receiving a message to see registration and aggregate
filter counts (`seen`, `matched`, `noEntry`, `noVisibleTag`, `secret`). These
counters contain no player identities or message text. They are diagnostic
only; local mock tests cannot confirm rendering inside the WoW Forever client.

## Applying a saved talent build (v1.13.15)

1. Open a saved build in the planner (`/cn talents`, or select a build in a general note).
2. Select your current character class and click **Apply talents…**.
3. Review the missing points and confirm the staging action.
4. Open WoW's talent window to **apply or discard** the pending changes yourself.

CharNotes **only stages missing talent points**; it never commits the talent configuration,
refunds existing ranks, or overwrites saved builds. A class mismatch, conflicting choice,
pending external changes, or an API read failure blocks another staging attempt.

If the WoW talent window is already open, CharNotes now reads the **active config for
its own character class** instead of overwriting Blizzard's shared view config.
Uncached previews for other classes must wait until the WoW talent window is closed.
Live validation in WoW Forever is still required.

## Diagnostic traces

Support logs include explicit calls and return/failure states for saved-build loading,
model selection, preflight, talent API reads, pending purchases, note saves, and tag actions.
Examples: `P.model(class=DRUID, viewerOpen=true, cacheHit=false)` and
`C_Traits.PurchaseRank(config=42, node=713, rank=2)`.

Traces contain only allowlisted parameter names and numeric IDs, class tokens, counts,
booleans and fixed status codes. Player names, tag/note titles, note bodies and chat contents
are **never copied into trace details**. Logs remain bounded to 3,000 entries and expire
after 24 hours; captured errors contain the preceding five minutes. The support dialog
can export a recent trace even when no Lua error was captured. Review generated reports
before posting publicly because third-party error text may still contain personal data.

## Optional WIM integration (v1.13.18)

When WIM (WoW Instant Messenger) is installed, CharNotes displays the
configured chat tag icons in WIM message windows and Blizzard chat. The
standard chat-event filter remains active inside WIM windows, so icons stay
visible even when WIM's optional string modifier is unavailable. The integration
registers with the modern `ChatFrameUtil` API or the legacy Blizzard chat API,
whichever the client exposes. It covers whispers, guild/officer, party/raid,
instance/channel chat, say/yell and emotes where those events are delivered to
WIM. The modifier
avoids adding duplicate icons when both paths run. Neither WIM message
history nor protected chat functions or SavedVariables are changed.
Only tags with **Show icon in chat** enabled are displayed. WIM and ElvUI
are optional.

## Development

The runtime addon lives in `CharNotes/`. Its manifest targets Forever interface `16001`. ElvUI and Titan Panel are optional integrations. `ElvUICharNotesDB` is the account-wide SavedVariables name.

Run the checks from the repository root:

```powershell
python scripts/check_code_quality.py
lua5.1 syntax_check.lua
Get-ChildItem tests/*.lua | ForEach-Object { lua5.1 $_.FullName }
lua5.1 feature_check.lua
python -m unittest discover -s tests -p "test_*.py"
node --test tests/test_issue_validator.cjs
python scripts/build_release.py
```

The structural quality gate checks descriptive Lua identifiers, adjacent function
purpose comments, typed parameter and return annotations, Python function
docstrings and single-letter bindings, and consistency of the root Lua/TOC
mirror. It prints file and line diagnostics and exits nonzero for violations.
Only conventional numeric Lua loop counters (`i`, `j`, `k`) are exempt from the
single-letter rule. Semantic documentation quality, naming precision and
live-client behavior still require review. No extra Python dependencies are required.

The Lua tests use API mocks. It cannot validate protected APIs, the UI, ElvUI, or addon messaging in the actual WoW Forever client.

## Releases

CI runs the code-quality gate, Lua syntax checks, mock tests, Python and JavaScript tests, and package build on branch pushes and pull requests. The release workflow enforces the same checks before publication.

In the GitHub repository, open **Settings → Secrets and variables → Actions** and configure these values.

| Location | Name | Value |
|---|---|---|
| Secrets | `CURSEFORGE_API_TOKEN` | An [author API token](https://authors.curseforge.com/account/api-tokens) with access to this project. |
| Variables | `CURSEFORGE_PROJECT_ID` | The numeric project ID for Character Notes & Alerts. |
| Variables | `CURSEFORGE_GAME_VERSION_IDS` | A JSON array containing the IDs for the supported WoW Forever versions. The [CurseForge Game Versions API](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api#Game-Versions-API) returns the IDs. |

Push a version tag on the commit containing the workflow and the version in `CharNotes/ElvUI_CharNotes.toc`. The current manifest uses `1.13.20`, so the matching tag is `v1.13.20`.

```bash
git tag v1.13.20
git push origin v1.13.20
```

The release workflow checks the tagged source and produces `Character-Notes_v1.13.20_Forever.zip` and its SHA-256 checksum. It publishes the ZIP and checksum on GitHub and invokes `scripts/publish_curseforge.sh` to upload the same ZIP to CurseForge. Both sites get the same English release notes derived from user-facing Conventional Commits since the preceding version tag. Each included commit contributes its subject and complete multiline body, including detailed bullets, paragraphs, code blocks, and breaking-change instructions. Internal commit types remain excluded. A stable tag uploads as Release, an `-alpha` tag as Alpha, and a `-beta` or `-rc` tag as Beta.

You can rerun a failed workflow from **Actions → Publish WoW Forever release**. A recorded CurseForge file ID lets the workflow skip an upload that already succeeded. If an interrupted upload leaves `<!-- curseforge-upload-pending -->` in the GitHub release notes, check the project’s CurseForge file list. Replace the marker with `<!-- curseforge-file-id:123 -->` using the actual file ID if the ZIP arrived. If CurseForge has no upload for this tag, remove the pending marker and rerun the workflow.
