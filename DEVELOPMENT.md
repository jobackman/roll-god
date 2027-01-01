# Roll God development

Use the Forever build of [wow-ui-sim](https://github.com/Osso/wow-ui-sim). Configure it once with your `_forever_` installation. The launcher defaults to `$XDG_DATA_HOME/wow-ui-sim/forever-v0.1.42/wow-sim` (`~/.local/share` if unset). Set `WOW_SIM_BIN` to override the executable path.

From the repository root:

```sh
./scripts/test.sh       # Runs Lua 5.1 specs, then simulator tests
./scripts/simulate.sh   # Interactive session; try /rollgod in chat
```

Each launch links this checkout into temporary AddOns and WTF directories with
saved-variable loading disabled. Keep tests outside `RollGod.toc`. Load runtime
files in dependency order; `src/Core.lua` initializes storage on `ADDON_LOADED`.

Runtime Lua lives in `src/`: `data/` stores and summarizes roll history,
`rolls/` captures and resolves rolls, `integrations/` adapts external sources,
`visits/` tracks runs, and `guild/` handles competition, records and sharing.
`celebrations/` handles announcements and banners; `ui/` builds the windows,
views and launchers. `debug/` is loaded only in development checkouts and is
excluded from releases. These folders organize the shared addon namespace;
`RollGod.toc` still determines load order.

## Window and simulator previews

Use the [visual guide](DESIGN.md) when changing a view. Open `/rollgod demo`
in a checkout and switch scenarios from any tab:

| Command suffix | Scenario |
| --- | --- |
| `full` | Populated guild, repeat visits and paged history |
| `tie` | Shared first place |
| `close` | No qualifying winner |
| `empty` | No rolls or visits |
| `off` | Return to live data |

The demo uses a fixed clock before reset and separate in-memory data. **Real
rolls, settings and guild traffic stay live.** Reloading clears demo mode.

Run `./scripts/screenshot.sh` to generate `screenshots/preview.png` with
a simulator-only guild and rolls. To inspect another tab (1–6):

```sh
ROLLGOD_LUA='RollGodFrame.tabs[2]:OnMouseUp("LeftButton", true)' ./scripts/screenshot.sh
```

Run `./scripts/readme-screenshots.sh` to refresh the cropped README gallery
in `screenshots/` using the checkout-only full demo. This does not replace the
CurseForge logo (`screenshots/RollGod.png`). Use `ONLY=hall ./scripts/readme-screenshots.sh` for the Hall of Fame panels. The screenshot launcher supplies a simulator-only item cache.

### Celebrations

In a checkout, use **/rollgod settings → Celebration previews** to test all
eight banners. Previews use personal sound settings and send no guild event.
Check hover, right-click dismissal and chat replay. Replay must not add another
chat line or send a guild message.

Rebuild the title textures from `scripts/title-art/` with
`python scripts/title-art.py` (Pillow). The script also draws the shared seal.

## Checking capture

Run `/roll`, then `/rollgod session`. A `/roll 1-99` must not increment the
count. Reloading clears the session, not `/rollgod stats`. Check numeric Need
and Greed losses as well as wins. Choices and loot receipts aren't dice.

### Live traces (development checkout only)

1. Save any previous trace before running `/rollgod trace clear`. In a real
   group, use `/rollgod trace on` for Blizzard loot (400 entries) **or**
   `/rollgod trace sr` for roll-offs (2,000 entries). Check `/rollgod trace status`.
2. Note the item, eligible players, accepted dice and outcome. Include ties,
   duplicate drops, delayed awards, solo loot and Greed blocked by Need.
3. Run `/rollgod trace off`, then `/reload`. Copy only `RollGodTraceDB` from
   the character's `SavedVariables/RollGod.lua`. Traces contain names, links
   and raw chat. Redact consistently before sharing. Clear after saving.

**Blizzard:** Compare the encounter/drop key with the chat link ID, roll ID
and completion handle. Don't assume every ID is interchangeable. The
Stratholme trace matched drop keys to chat link IDs. Replay the anonymized
drops with `lua5.1 spec/contests.lua`. Either source can arrive first;
`Contests.lua` allows ten minutes for enrichment. Priority losses carry zero
and never enter numeric statistics.

**Soft reserve:** Compare organizer and member traces, including a member
without the organizer's addon. Look for actual `GL.*` events, not just listener
registrations. SR mode observes already-delivered traffic; absent messages
don't prove ineligibility.

Run `lua5.1 scripts/replay-sr.lua /path/to/SavedVariables/RollGod.lua` only
on a **trusted** SR recording (loaded as Lua). In the first Gargul trace,
timed announcements identified 26/26 pools but only 25 awards. Simulated
bare links matched just 14 pools exactly. Neither a link nor the highest
die proves who received an item.

## Roll-off adapter API

Add a file under `src/integrations/` and list it after `src/rolls/RollOff.lua` in the TOC. Register a connector at file load with `addon.registerRollOffSource("Name", function(sink) ... end)`. At player login the connector subscribes to its addon's notifications and returns true if connected. Missing addons should return without subscribing. Each connector gets its own sink. No external globals are exported.

| Input | Meaning |
| --- | --- |
| `sink:start({item, duration, id})` | Open an exact item link for this source. Duration in seconds defaults to 30. A new start closes the previous window. |
| `sink:accept({item, id, player, mine, value, low, high, time})` | One accepted die, including other players and custom ranges. Supply a fresh named-field table, not a mutable addon object. `mine` is a boolean; `time` is the original roll timestamp. |
| `sink:stop(id)` | Close rolling, not awarding. |
| `sink:award({item, id, winner, dice})` | Confirm a recipient. Without an ID supply all original dice in order with player, bounds, value and timestamp. |

The table entries above are **field names**, e.g. `sink:start({item = link, duration = 20})`. An optional ID must identify a contest, not an item or award. Pass it consistently or omit it throughout. Adapters validate source fields, reject protected values and suppress duplicate notifications. Never emit an acceptance from an unverified candidate or infer a winner from a receipt.

- Join accepted local 1–100 dice to existing Manual rows in either callback
  order, by the next frame. Overlapping sources suppress attribution.
- Without an ID, require one unique ordered dice snapshot, allowing a single
  consistent timestamp offset of at most one second. Delayed awards can
  match up to 64 contests per source until an hour after deadline or reload.
- Only the first linked row gets contested win credit. Raid chat labels and
  inferred history matches are display-only: never rewrite totals, grant
  awards or trigger celebrations. See `spec/roll-off.lua` and
  `spec/history-roll-offs.lua`.

### Gargul simulator integration (optional)

Run either command from the repo root (requires Python 3.9+):

```sh
./scripts/test-gargul.sh --fetch           # download and run pinned Gargul 8.1.7 with curl + tar
./scripts/test-gargul.sh /path/to/Gargul   # use a local folder containing Gargul.toc
```

The launcher patches only a disposable copy for simulator compatibility.
Gargul processes synthetic rolls, rejects an outsider and records an award.
Before adding another source, test simultaneous requests, identical items,
rerolls and missing or delayed awards with sanitized member-side fixtures.
Keep reserve eligibility unknown unless the source confirms it.

## Storage and migration

- `RollGodDB` schema 3 separates character records by realm and guild.
  Keep unresolved guilds separate. Back up before downgrading. Migration
  indexes identifiable legacy items before pruning; expired results and
  missing winners cannot be reconstructed.
- Use `addon.readRoll(record, row)` for display and `addon.rollFields(row)`
  for aggregation. Pruning after 30 days rebuilds item and place dictionaries
  independently of the 30-visit journal. Never retain row references.
- Guild and shared visit stats always exclude items 12735 and 12843.
  Personal overrides may make archived streak order unknowable. Show a
  dash instead of guessing.
- With tracing stopped, `/rollgod trace recover` can enrich legacy numeric
  rows in completed visits with a unique item variant, choice and roll.
  Never create rolls or import SR attempts. Back up before recovery.
- `Fame.lua` combines archived records and rivals with retained history.
  `EpicLoot.lua` folds expired reports into guild records. Require strict
  improvement so extra witnesses can't inflate a record. Champions snapshots
  are local observations, not a synchronized archive.
- Missing members and previous guilds require a complete roster to start
  a 30-day absence timer and another to confirm removal. Preserve personal
  totals and recaps.

Run `lua5.1 scripts/storage.lua` to serialize and reload a synthetic database
and compare packets.

### My Luck

`LuckStats.lua` keeps personal analysis separate from guild payloads. Distribution uses the exact probability of a strictly lower sum through 16 dice, then a continuity-corrected normal approximation. Odds sums 1/N across eligible contests, not across individual dice. For Blizzard rolls, N is the size of the winning tier, including the player. A verified roll-off stores `field` and `best` (highest opposing die) only for one 1–100 die per player, no other ranges, no SR flag and a highest-roll award. The broader Loot table can count verified contested outcomes even when no odds are assigned. Raid chat labels never establish results.

## Guild competition

See the [weekly rules](GUIDE.md) and [balance simulations](docs/balance.md).
`WeeklyScore.lua` recalculates the lockout from retained history. Date results
by the roll, not the award. Today and All Time rank contested Rare+ Need and
verified roll-off wins; The Cursed counts only contested Rare+ Need losses
(minimum three). Tied leaders share titles.

`AwardRules.lua` is the standalone Lua catalog for guild titles, regular awards,
and weekly roll stories. Run `lua5.1 scripts/award-requirements.lua` from the
repository root to print a Markdown table of the same requirements the addon
uses in its tooltips. Update thresholds in the catalog rather than in tooltip
strings. `Competition.lua` ranks the resulting scores; `Stats.lua` and
`StoryAwards.lua` turn recorded outcomes into the inputs those rules consume.

### Guild version check (development checkout only)

In Settings, scroll past Celebration previews. Leave the name blank for a
guild-wide check or enter a guildmate's roster name for a private check.
Click **Request versions**. Results are in memory only, sorted after ten
seconds and replaced on the next successful request. No reply is inconclusive:
older builds, offline players and players with guild sharing off won't respond.

Both builds handle `RollGod2` requests `D1:Q:<id>:version` from guildmates
on GUILD or WHISPER. Replies `D1:R:<id>:version:<label>` are WHISPER only.
Requests and replies are each limited to one per 15 seconds per client.
The requester lives in `src/debug` and is excluded from releases. Treat the responder as public to the
guild: never add private data (e.g. SR records or logs) to automatic handlers.
That requires a separate explicit consent flow.

### Remote snapshots (development requester)

In **Settings → Open Diagnostics**, enter one guildmate's roster name and
a path such as `RollGodDB.runs.1` or `RollGodDB.records.Realm:Guild Name.history`.
Only `RollGodDB` and `RollGodAccountDB` are available. Dot-separated keys are
literal strings, with a fallback to numeric indices. No Lua expressions.
Request the smallest useful section. Once received, click **Select all** and
press Ctrl+C. Redact identifying details before sharing. Clear or close the
window to discard the result. Never execute copied snapshots as Lua.

Both players need guild sharing enabled and builds supporting snapshots.
The recipient sees who requested which path and the display size. Approval
expires after 30 seconds and applies only to that frozen snapshot. There is
no reply for declines, combat, missing paths, oversize data or older builds.
The sender gets a local notice for unusable data. Try a narrower path.

`RollGod2` uses WHISPER only: `D2:Q:<id>:<path>` and
`D2:R:<id>:<index>:<total>:<body>`. Limit requests and prompts to one per
30 seconds. The compact format omits indentation and reuses keys. Limits:
128 × 180 payload bytes at 0.3-second intervals, 64 KiB formatted text, 20
table levels. The requester waits 40 seconds for the first chunk, then 10
seconds per new chunk. Ignore duplicates; never display incomplete output.
Test consent and copy/paste between two live clients before release.

### Standings protocol

RollGod2 snapshots replace earlier revisions; never add them. Login requests
one reply. Updates coalesce with a ten-second minimum interval. Bind companions
to sender, UTC day and revision. A newer snapshot replaces its companions.
Validate counts and sums against the parent. Between weekly reset and midnight
UTC, Today can contain This Week instead of the reverse.

| Packet | Meaning |
| --- | --- |
| Base | Local Need, Greed and Manual counts and sums by scope |
| A | Uncommon, Rare and Epic counts and sums |
| C2 / C3 | Rare+ contested Need wins/losses / verified roll-off wins, bounded by Need / Manual counts |
| E / W | Epic Need loss counts and sums / Uncommon wins and contested Rare wins |
| T3 / T4 | Weekly story flags, scores and examples. T4 adds tie wins, natural extremes and roll-off tie losses. Reject older timestamps; zero differs from no report. |
| P5 | Weekly score components in tenths, bound to weekly reset minute (±1). Earlier versions can show averages but cannot compete. |

Version incompatible scoring weights or packet layouts. Keep story item IDs
and rival names local. See `spec/sync.lua` for late outcomes and rollover.

**Title handoffs:** After a successful P5 report, the player whose score
changed sends `V3:sent:revision:senderTotal:crownTotal:curseTotal` in signed
tenths. Zero means no handoff for that title. Require a fresh matching revision
and score change. Compare the same roster before and after; verify the new
sole leader locally. Ignore ties, continuing leads, login catch-up, duplicates
and V2 claims.

### Epic Loot

- `J?` requests cached reports from the current and previous lockouts.
  Pace replies and cancel duplicates. Personal reports use author, award time
  and serial across relays. J1 is basic, J2 adds anonymous opposing Need dice
  and J3 covers verified roll-offs.
- J4 records a witnessed award, **not** a roll by its author. N/D identify
  Need/Greed; G/S identify Gargul/soft reserve; M/O classify main/off-spec.
  Gargul witnesses share a 20-digit checksum and serial zero. Relay IDs and
  award IDs are claims, not authentication.
- JN supplements require the base report and roster-filtered names. Dice use
  two digits: 00 means 100, except W00 on a zero-anchor J4 report means a
  recipient without dice. X marks an off-spec observer outside the winning
  pool; never count it as a die, record or history match.
- Group likely duplicates for display only. Require matching contest type,
  item, instance signature, winning die and complete dice within ten seconds.
  Keep ambiguous groups separate. See `spec/epic-loot.lua` for relay tests.

### Live checks with two Forever clients

- Enable `/rollgod sync on` on both clients. After 15 seconds check
  `/rollgod top week`. An ordinary roll shouldn't change rank. Confirm a
  contested win updates once. After a lost save, clear the stale revision
  with `/rollgod sync forget Full Name` on each receiver before resyncing.
- Compare encounter and drop keys for one drop and two copies of the same
  item. The simulator can't establish cross-client identity.
- Verify delivery and timing of natural extremes, ties and title handoffs.
  Check for duplicate banners when both guildmates witness a tie. Repeat
  with only one player sharing. Verify replay stays local.
- Check `/rollgod runs` and `/rollgod run 2` across reloads and consecutive
  visits. Bind each sender's visit ID to one local visit. Only grouped
  guildmates in matching visits contribute. Absence closes a dungeon after
  ten minutes or a raid after thirty. If a reset goes undetected, have
  both clients use `/rollgod run end` then `/rollgod run start`.

## Releases

Run `./scripts/test.sh` before tagging. For a local BigWigs packaging check,
use `-d -z -g forever` (no upload or ZIP). Inspect the file list and packaged
TOC: exclude docs, tests, scripts, screenshots and the debug-only demo,
trace and celebration previews.

Only tags matching `vMAJOR.MINOR.PATCH` trigger `.github/workflows/release.yml`.
BigWigs Packager targets Forever (`-g forever`), replaces the TOC version
token and publishes the ZIP to GitHub Releases using the built-in GitHub
token and to CurseForge using the `CF_API_TOKEN` Actions secret. The destination
is `X-Curse-Project-ID` in `RollGod.toc` (1890693). The ZIP should contain a single
`RollGod/` folder with the TOC and runtime Lua files. Keep development-only
paths in the `.pkgmeta` ignore list.
