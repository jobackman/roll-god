# Roll God development

Use the Forever build of [wow-ui-sim](https://github.com/Osso/wow-ui-sim). Configure it once with your `_forever_` installation. The launcher defaults to `$XDG_DATA_HOME/wow-ui-sim/forever-v0.1.42/wow-sim` (`~/.local/share` if unset). Set `WOW_SIM_BIN` to override the executable path.

From the repository root:

```sh
./scripts/test.sh       # Runs Lua 5.1 specs, then simulator tests
./scripts/simulate.sh   # Interactive session; try /rollgod in chat
```

Each launch links this checkout as `RollGod` in a temporary AddOns directory and uses a disposable WTF directory. Simulator SavedVariables loading is disabled. The standalone Lua test serializes and reloads a fixture to verify history and lifetime totals independently of client disk writes. The launcher permits mismatches with the simulator's pinned UI; the smoke test explicitly checks Forever interface 16001.

`RollGod.toc` lists runtime files in load order. Keep simulator tests out of the TOC. `Core.lua` initializes the per-character `RollGodDB` on `ADDON_LOADED` and registers the status command. See [PLAN.md](PLAN.md) for upcoming features.

## Checking capture

Run `/roll`, then `/rollgod session` to see the session count and latest result. `/roll 1-99` should not increment it. A reload clears the session counter, not the saved statistics. Compare `/rollgod stats` before and after a client reload. Use `/rollgod stats today` or `/rollgod stats week` for shorter periods (UTC midnight, WoW weekly reset). Loot combines Need and Greed only. Streaks are consecutive results within each category.

Each character has separate records per realm/guild, plus a private unguilded bucket. Unresolved guild identities are kept separate. Only confirmed guild records are shared. Individual results are retained for 30 days, pruned on load and on the first roll of a new day. Aggregates survive pruning. Instance IDs identify maps, not unique runs.

`tests/capture.lua` feeds synthetic Forever messages directly to the registered listener. In a group, compare the count with your own numeric Need/Greed results, especially losses. Choices and winner-only notifications are deliberately ignored. If results are missing, note the exact chat text, locale and whether detailed loot messages were enabled. The simulator cannot confirm which messages the server delivers.

### Live loot trace (development checkout only)

1. `/reload` to load the checkout, then `/rollgod trace clear` and `/rollgod trace on` before the first drop. Use real group loot, not demo data. No other addon users are needed.
2. Note the item and observed outcome for a contested win and loss, an uncontested roll, and Greed beaten by Need. Two copies of the same item, passes and ties are also useful. `/rollgod trace status` reports the number retained and discarded.
3. `/rollgod trace off`, then `/reload` to flush `RollGodTraceDB` to the character's `SavedVariables/RollGod.lua`. Recording stops on reload. `on` appends to existing evidence; `clear` stops and deletes it on the next save. Keep a copy before clearing.

By default the trace retains the latest 400 entries, including raw `CHAT_MSG_LOOT` text, names and item links. It never sends them. Keep it private or redact names consistently before sharing. Only the trace table is needed, not `RollGodDB`. Protected values are marked, never treated as readable results. The debug TOC and `.pkgmeta` exclude the recorder and its SavedVariables declaration from packages.

Forever's `LootHistoryDocumentation.lua` and `Blizzard_FrameXML/Mainline/LootHistory.lua` use `LOOT_HISTORY_UPDATE_DROP` with `C_LootHistory.GetSortedInfoForDrop(encounterID, lootListKey)` and `LOOT_HISTORY_UPDATE_ENCOUNTER` with `GetSortedDropsForEncounter`. The former `LOOT_HISTORY_ROLL_COMPLETE` and `LOOT_HISTORY_ROLL_CHANGED` names are not in these docs. A drop can expose `winner`, `currentLeader`, `isTied`, `allPassed` and `rollInfos` (0 main-spec Need, 1 off-spec Need, 2 transmog, 3 Greed, 4 no roll, 5 pass). The trace samples up to 10 drops per encounter update and 40 participants per drop. `GroupLootFrame.lua` reads quality from the fourth result of `GetLootRollItemInfo`.

Check actual server delivery first: compare the history pair, `START_LOOT_ROLL` roll ID and loot handle, chat history links and `LOOT_ROLLS_COMPLETE` handle. Do not assume IDs are interchangeable or join by item alone. A leader, missing winner, cancellation, receipt or absent message does not establish a loss. The trace does not alter production capture, standings or sync.

### Guild epic-loot sync

`spec/epic-loot.lua` runs three independent clients with controlled guild packet delivery, including a relay after the original reporter goes offline. `J?` asks guildmates with Epic Loot sharing enabled for their bounded recent cache; `J1` carries a basic report; `J2` adds the number of opposing Need rollers and their anonymous dice; `J3` uses that format for verified roll-offs. The base report fits one packet; optional paced `JN` supplements attach observed guildmate rolls to its existing author/time/serial. Send and receive filter names against the current guild roster, and no supplement is used without its base report. Each die uses two digits (`00` = 100). Older reports remain readable without opponent details. Catch-up is paced and cancels pending copies when another guildmate sends them. The original reporter, award time, and reporter-local serial identify a report across relays. The relay sender is a guild member, but the original reporter is a claim, not authenticated by the transport.

`J4` is a witness report, not a roll by its author. Modes N/D are Blizzard Need/Greed; G/S are Gargul awards without/with an explicit SR flag. The anchor is the confirmed winner's die; zero means no usable Gargul dice, never a roll of zero. For Gargul only, the shared 20-digit checksum replaces the reporter and serial zero is reserved, so witnesses use the same cache and relay ID. JN W00 means a recipient without dice only for a zero-anchor report. Other W00 entries still represent a roll of 100. J4 uses the same roster filtering, pacing, opt-out and two-lockout retention as personal reports. Award IDs are claims, not authentication. Legacy clients ignore J4.

The simulator cannot establish whether Blizzard gives different players the same `encounterID` and `lootListKey`. The Guild view groups likely matches using the contest type, item, instance signature, winning roll, full multiset of dice, and a ten-second window. Repeated reporters, multiple winners, incomplete dice, and time chains spanning more than ten seconds are not grouped. Matching is presentation-only; records and relay IDs are unchanged. To validate cross-client identity later, use the live trace above on two clients and compare both keys for the same drop and for two separate copies of the same item.

### My Luck

`LuckStats.lua` keeps personal analysis separate from guild payloads. Distribution uses the exact probability of a strictly lower sum through 16 dice, then a continuity-corrected normal approximation. Odds sums 1/N across eligible contests, not across individual dice. For Blizzard rolls, N is the size of the winning tier, including the player. A verified roll-off stores `field` and `best` (highest opposing die) only for one 1–100 die per player, no other ranges, no SR flag and a highest-roll award. The broader Loot table can count verified contested outcomes even when no odds are assigned. Raid chat labels never establish results.

Before pruning, `record.luckArchive` retains aggregate histograms, streaks and per-item outcome/field-size counts, not opponent names. Legacy saves cannot recover missing fields; combined streaks may be unavailable when filters change. Run `lua5.1 spec/luck.lua` for percentile, archive, filtering and denominator checks.

### Roll-off adapter API

Add a file under `Integrations/` and list it after `RollOff.lua` in the TOC. Register a connector at file load with `addon.registerRollOffSource("Name", function(sink) ... end)`. At player login the connector subscribes to its addon's notifications and returns true if connected. Missing addons should return without subscribing. Each connector gets its own sink. No external globals are exported.

| Input | Meaning |
| --- | --- |
| `sink:start({item, duration, id})` | Open an exact item link for this source. Duration in seconds defaults to 30. A new start closes the previous window. |
| `sink:accept({item, id, player, mine, value, low, high, time})` | One accepted die, including other players and custom ranges. Supply a fresh named-field table, not a mutable addon object. `mine` is a boolean; `time` is the original roll timestamp. |
| `sink:stop(id)` | Close rolling, not awarding. |
| `sink:award({item, id, winner, dice})` | Confirm a recipient. Without an ID supply all original dice in order with player, bounds, value and timestamp. |

The table entries above are **field names**, e.g. `sink:start({item = link, duration = 20})`. An optional ID must identify a contest, not an item or award. Pass it consistently or omit it throughout. Adapters validate source fields, reject protected values and suppress duplicate notifications. Never emit an acceptance from an unverified candidate or infer a winner from a receipt.

`RollOff.lua` joins local accepted 1–100 dice to existing manual rows in either callback order until the next frame. Concurrent sources suppress attribution while overlapping. Without a contest ID, the award must match one unique ordered dice snapshot; the timestamps may differ by one consistent offset of at most one second. The tracker considers up to 64 contests per source for delayed awards, until one hour after each deadline or reload. The optional private `row.rollOff` stores source, item, first linked revision, accepted die index and confirmed winner if known. This is separate from Blizzard handles and outcomes. For a confirmed epic from a recorded visit, the first linked row can also store a recap of the accepted 1–100 dice for Epic Loot. The recap can name observed guildmates, but excludes non-guild names and other ranges. It is omitted if the awarded die cannot be identified uniquely. The first linked row of a verified win in an unambiguous 1–100 pool with at least one opponent stores `contestedWin`. On Rare or better loot, this adds one crown win without changing Need stats or Roll Peasant. Older rows lack proof of a contested pool and are not backfilled. See `spec/roll-off.lua` for two independent example sources.

`historyRollOffs` builds a display-only lookup for Roll History. It can recover an association from a unique local Gargul 1–100 die within one second of a Manual row, or supplement an item-linked row from a named J4 Gargul observation in the same visit. The award must be within an hour of the roll. When no item-linked row matches, a named J4 die can also identify an unlinked Manual row within 120 seconds before the award in the same raid visit (one second of clock skew allowed). Both the die and award must match uniquely. These inferences are display-only and expire with the two-lockout report cache. Local checksums suppress guild copies; live winners take precedence. The inspector uses local Gargul dice (including off-spec ranges) only in the transient view. For partial data it accounts for the different omitted dice in J4 (winner) and personal recaps (local player), preserving ties. No observation rewrites history, triggers a celebration or grants crown credit. See `spec/history-roll-offs.lua`.

### Gargul simulator integration (optional)

Run either command from the repo root (requires Python 3.9+):

```sh
./scripts/test-gargul.sh --fetch           # download and run pinned Gargul 8.1.7 with curl + tar
./scripts/test-gargul.sh /path/to/Gargul   # use a local folder containing Gargul.toc
```

The launcher stages a disposable copy alongside Roll God. It adjusts multiline Lua syntax, guards the missing `IsMasterLooter` API and normalizes numeric capture replacements for the Forever simulator's `gsub`. Neither the source addon nor your real SavedVariables are edited.

`scripts/gargul.lua` supplies item data, a roster, a decoded start request and synthetic system chat to the two listeners. Gargul itself processes the rolls, rejects an outsider, stops the roll-off and records a local award. The test also passes a decoded remote SR award without rolls through Gargul's receiver. The test checks trace rows, local history association, Epic Loot reports, and award-triggered roll-off celebrations with tracing off. It doesn't verify live server delivery or SR eligibility rules. Run this separately from `scripts/test.sh`; normal tests don't download addons.

### Soft reserve trace (development checkout only)

1. Save any previous evidence before clearing. After joining the group and loading loot addons, run `/rollgod trace clear` and `/rollgod trace sr`. Check `/rollgod trace status`. This replaces ordinary loot tracing and expands the shared buffer to 2,000 entries until cleared.
2. Observe a roll-off. Note the loot addon, whether you're the organizer or a member, the eligible players, the rolls actually accepted and the award. Try a reroll or delayed handout. A member without the organizer's addon is a useful comparison.
3. Run `/rollgod trace off`, then `/reload`. Copy only `RollGodTraceDB` as described above. Review it privately and consistently redact names and sensitive text before sharing. Clear the trace after saving.

SR mode records visible localized system rolls (all players and bounds), loot chat, bare item links from the raid leader or master looter, and group messages matching English loot keywords, countdowns or roll warnings. These filters can miss announcements or include unrelated text. The start row samples addon versions, group roles and Gargul listener registrations where available. Registration alone doesn't prove an event fires. Look for actual `GL.*` rows.

Only already-delivered group addon messages are observed: GargulComm2 metadata and LootReserve opcodes 12–14 (including short uncompressed bodies). No new prefixes are registered, so clients without the loot addon may see nothing on that channel. No whispers or compressed payloads are saved. This is diagnostic only: SR rows aren't converted to contest results by `trace recover`.

## Window and simulator previews

`/rollgod` or a left-click on the minimap die toggles the movable window.
Escape closes it. Right-click the die, use `/rollgod settings`, or choose
Options → AddOns → Roll God → Open Settings to open the same Settings tab.
Drag the die to move it. Position and visibility are saved per character.
Use `/rollgod minimap [on, off, reset]` to restore, hide or reposition it. See [DESIGN.md](DESIGN.md)
for visual guidance. The Overview opens on This Week. The Guild Spotlight features earned awards
independent of crown qualification. If none are available, it shows personal
loot highlights instead. Natural 100s, 1s and the streak are personal loot statistics.

Run `./scripts/screenshot.sh` to generate `screenshots/preview.png` with
a simulator-only guild and rolls. To inspect another tab (1–6):

```sh
ROLLGOD_LUA='RollGodFrame.tabs[2]:OnMouseUp("LeftButton", true)' ./scripts/screenshot.sh
```

Run `./scripts/readme-screenshots.sh` to refresh the eleven cropped README images
in `screenshots/` using the checkout-only full demo. This does not replace the
CurseForge logo (`screenshots/RollGod.png`). Use `ONLY=hall ./scripts/readme-screenshots.sh` for the Hall of Fame panels. The screenshot launcher supplies a simulator-only item cache.

### Hall of Fame

`Hall.lua` renders all four sections. `Fame.lua` folds retained history over archived personal records and rival aggregates. `Storage.lua` archives rows only when pruning; no row references survive. The first confirmed roll-off link retains the private 1–100 opponents and award die, including for SR. Only roster-filtered Epic Loot data goes on the wire. `EpicLoot.lua` folds expired or evicted reports into guild records. Record scores must strictly improve, so repeated witnesses cannot inflate them.
Weekly title snapshots reuse the existing award thresholds, sampled on the minute ticker, when viewing Champions and at logout. They are per-character observations, not synced archives. Visit tracking remains available to slash commands, Epic Loot and roll-off matching. See `spec/fame.lua`.

### Celebration previews (development checkout only)

Packaged releases include the live celebrations but not the eight fixture buttons.
Each celebration also leaves a local chat recap with a **[Replay]** link.
The link replays the banner without another chat line or guild message.
With guild sharing enabled on both clients, online guildmates running the new
version receive a live banner and their own local recap. In `/rollgod settings`
→ **Roll celebrations**, you can hide personal and guildmate banners and recaps,
or mute their sounds independently. In a checkout, scroll further to
**Celebration previews** to try all eight styles, including the gold Roll God
crowning and purple Roll Peasant curse. At the reveal, Roll God uses Adventure
Success, Roll Peasant uses Human Male Cry, and the natural 1 banners use
Human Male Main Death A. Previews use the personal sound setting. Each adds a
**[Roll God Preview]** chat line with the real **[Replay]** link, without
recording a roll or sending a guild message.
`tests/guild-celebrations.lua` exercises the wire path and the recipient's chat
and replay. Actual delivery and timing still need a two-client Forever check.

Weekly title celebrations use the `V2:sent:revision:roles:wins:losses` claim
(`roles` is 1 for Roll God, 2 for Roll Peasant, or 3 for both). The new holder
publishes after the matching `C2` and optional `C3` updates, only when their own
eligible weekly score rises into a sole lead. An ongoing lead, shared rank,
or login catch-up is not an announcement. Older clients without `C3` only see
Need wins and cannot validate claims that include roll-off wins. Recipients use
the guild sender identity, require a fresh timestamp
and matching day, revision, and weekly counts, and check sole first place in
local standings before showing each title. Repeated claims at the same score
are suppressed for that sender and title in the current week. The two-client
sync spec covers acquisition, handoff, replay, reload and weekly reset rollover.
These are live, best-effort events, not a synchronized record of every guild
leader change. Rebuild the title textures with `python scripts/title-art.py`
(Pillow). The transparent crown and die source images are in `scripts/title-art/`;
the script also draws the shared seal.

For a more common live check, ask one guildmate on a build that includes this
pilot to open `/rollgod settings` → **Guild sync test** → **Help test guild sync**.
With guild sharing on for both clients, their next newly recorded Need roll
sends one `V1` test packet (type `D`) over the normal guild addon channel, even
if the item's quality is unknown. The die value, outcome, and opponents are not sent. A development
checkout shows a **GUILD SYNC TEST** banner and **[Replay]** line; packaged
recipients ignore `D` and the sender never sees their own test echo. This checks
live capture, transport, rendering, and replay, not the natural 1/100 or tie
classification. Arming survives reloads for up to 24 hours and ends on the first
successful send, cancellation, or disabling guild sharing. The opt-in is tied
to the guild it was armed in. Remove the pilot once verified.
The two natural-1 banners share the human male `/cry`; **Tie win** and
**Showdown** share the victory cue; **Tie loss** uses the quest-abandon cue.
Both switches default to on. The cues play at the reveal, use WoW’s **Sound Effects**
volume, and need no extra downloads.
Right-click a banner to dismiss it and stop its cue. Hover to keep the completed
reveal on screen; hover or click the **Bonescraper** subtitle to inspect the
fixture item. Move away to resume the countdown.

## SavedVariables and migration

Schema 3 indexes identifiable items from v1/v2 history before pruning.
Original numeric totals and settings are retained. Already expired legacy
rolls cannot be reclassified, and old results with no winner remain unknown.
Old guild snapshots cannot be filtered, so they are cleared on upgrade and
repopulated by RollGod2 clients. Old clients cannot exchange reports with
this version. Previous builds cannot read schema 3: back up before downgrading.

`Contests.lua` reads resolved LOOT_HISTORY_UPDATE_DROP events. The live
Stratholme trace confirmed the drop key matches the numeric loot chat link ID.
Either source may arrive first. A 10-minute matching window lets a second
source enrich an existing row. Priority losses are stored with value 0 and
excluded from all numeric stats. The local item ledger distinguishes wins,
losses, uncontested wins and priority losses. Neither competitor names nor
their individual rolls are shared. Replay the 23 anonymized drops with
`lua5.1 spec/contests.lua`.

Personal overrides are per character. The guild rules always exclude items
12735 and 12843. Run participant comparisons use those same fixed rules;
personal highlights apply overrides. Lifetime per-item histograms survive
pruning. When roll order is no longer available, an exact custom-filter
streak may be unavailable (shown as a dash). Default streaks are tracked
separately. The trace is never imported automatically. In a checkout, stop tracing and
use `/rollgod trace recover` to fill missing outcomes on legacy numeric rows
in completed visits. This requires a unique exact item variant, choice and
roll in that visit. It never adds rolls or imports priority-only attempts.
Repeat runs can fill missing participant lists by drop key without recounting outcomes. Reload to save the results.

- History rows: timestamp, kind (1 Need, 2 Greed, 3 Manual), value, place
  reference, item reference, optional visit ID. Zero means no reference.
  Optional suffix: drop key, outcome code, winning roll, competing numeric
  count, tied-high flag, runner-up roll and optional participant list.
  Each participant stores name, choice, numeric value (0 for none) and flags
  (1 self, 2 winner). These details expire with the row and are never synced.
  Use `addon.readRoll(record, row)` for display and `addon.rollFields(row)`
  for aggregation. Place and exact item-link dictionaries are per record;
  pruning expired rolls rebuilds them independently of the 30-visit journal.
- Guild snapshots keep count/sum pairs in Need, Greed, Manual order per
  scope. Run reports store the 13 numeric fields in run-packet order.
- A complete roster containing the player starts a 30-day absence timer
  for missing members and previous guilds. A later complete roster confirms
  removal or clears the timer. Personal totals and recaps are not affected.

Run `lua5.1 scripts/storage.lua` for a synthetic before/after comparison
(5,000 rolls, 500 distinct links, 1,000 snapshots and 30 raids). The script
models Forever's SavedVariables formatting, then reloads the serialized
data and checks packet equality. Real sizes depend on link reuse and length.

## Guild competition

Guild sync defaults to on. Use `/rollgod sync` for status and the cached guildmate
count, or `/rollgod sync off` to stop sending and receiving. This does not erase
data already shared. `/rollgod sync on` requests fresh snapshots.

`/rollgod top` shows all-time standings; append `today` or `week` for the
same time windows as personal stats. The crown goes to the most confirmed
contested Need or verified roll-off wins on Rare or better loot; losses do not
change rank and equal win totals share it. Roll Peasant still uses only
contested Need losses on Rare or better loot (minimum three).
Results are dated by the roll rather than the award. Offline members can
appear from cache; players who never overlap online do not exchange data.

For a live check, have two guildmates enable sync and wait 15 seconds.
Each should see the other in `/rollgod top`. Try an ordinary `/roll` and check
that it doesn't affect the crown. Confirm that an eligible contested Need or
Gargul roll-off win changes standings only once resolved.

**Weekly Score Preview:** `WeeklyScore.lua` derives the preview from this lockout's retained personal roll history. Contested endgame Rare+ wins earn 8 for a raid epic, 6 for a dungeon epic, or 3 for a blue. Uncontested epic wins earn 2 in raids or 1.5 in endgame dungeons only with explicit main-spec Need or verified solo MS/SR evidence. They never enter contest counts, dice or droughts. The dungeon allowlist is Blackrock Spire, Scholomance, Stratholme, and Dire Maul; mixed-level or unclassified locations don't count. Raid and dungeon eligibility uses the recorded instance, not current character level. Each eligible die adds (roll − 50.5) / 33 points, from −1.5 to +1.5. Round the sum once to tenths. Divine Favor multiplies each contested win’s loot by 1/1.25/1.6/2/2.5 at consecutive wins 1–5+. The Curse multiplies the 0.5 loss cost by 1/1/1.25/1.5/2/2.75/3.75/5/6.5/8 at losses 1–10+. Round each weekly streak adjustment to tenths once. Opposite results reset the run without removing past adjustments; nonqualifying rolls neither extend nor break it. Roll Peasant requires a negative score and at least five eligible contests, not a drought. Roll God requires positive points and a qualifying win. Roll-offs require explicit same-bracket MS/SR evidence and a confirmed top-die award. A reserve flag for the recipient is not proof another roller was eligible; older unclassified roll-offs are not backfilled.

`P4` adds longest win streak, current win and loss runs, and cumulative Divine Favor and Curse adjustments in tenths to `P3` (which added solo epic counts). Earlier reports can still show averages but lack the ordered results needed for ranking. `P4` is an optional preview companion to the normal snapshot, bound to UTC day, revision, and weekly reset (minute resolution, plus one minute of clock tolerance). It sends aggregate raid epic/dungeon epic/blue wins, eligible dice count/sum, longest drought, and count/sum splits for the verified MS and SR dice. Earlier `P1` previews have no splits. Missing reports are not zeroes. The preview has no effect on existing title claims or persisted champion snapshots. Use `/rollgod demo full` and open Guild → Standings → This Week for a synthetic spread.

The RollGod2 standings packet sends only the local character's counts and sums
for Need, Greed and manual rolls across all three scopes. An optional `A`
packet contains count/sum pairs for Uncommon, Rare and Epic loot in the same
scope order. Accept it only against a matching sender, UTC day and revision,
with consistent counts and sums. Validate largest to smallest: between the
weekly reset and midnight UTC, Today contains This Week, not vice versa.
A `C2` companion contains confirmed Rare-or-better
contested Need wins/losses by scope, bounded by the snapshot's Need rolls.
It is not interchangeable with the older `C` report. An optional
`C3:utcDay:revision:all:week:today` adds verified Rare-or-better contested
roll-off wins, bounded by the matching snapshot's Manual rolls. It follows
`C2`, which remains Need-only for older clients. Lifetime counts use separate
archives for eligible Need outcomes and roll-off wins when history is pruned.
An `E` companion contains count/sum pairs by scope for confirmed
Epic Need losses, bounded by the snapshot's Need rolls. A `W` companion
adds Uncommon items won (including solo wins) and contested Rare wins,
bounded by the matching `A` report's counts. Outcome companions are bound to
the same day and revision and can update when a delayed outcome arrives.
A newer numeric snapshot replaces the companions. Clients without support
for a companion still exchange numeric reports. Epic Curse uses retained
history plus aggregate losses saved when history is pruned; losses already
pruned before this feature cannot be recovered. No items, individual roll
records or third-party records are sent. A login hello includes a snapshot and
requests one reply. Updates coalesce with a 10-second minimum send interval.
Snapshots replace older revisions, never add to them. If a member loses their
save, use `/rollgod sync forget Full Name` on each receiving client to clear
their stale revision, then have the member request sync again. Data is
self-reported, not cheat-proof.

### Guild award rules

`AwardRules.lua` is the standalone Lua catalog for guild titles, regular awards,
and weekly roll stories. Run `lua5.1 scripts/award-requirements.lua` from the
repository root to print a Markdown table of the same requirements the addon
uses in its tooltips. Update thresholds in the catalog rather than in tooltip
strings. `Competition.lua` ranks the resulting scores; `Stats.lua` and
`StoryAwards.lua` turn recorded outcomes into the inputs those rules consume.

### Weekly roll stories

`StoryAwards.lua` computes eight achievement flags and three ranked scores from the current lockout's retained history. Natural 1s, natural 100s and tie wins require Rare+ Need rolls or verified 1–100 roll-offs. At award time the first verified roll-off link stores optional `extreme` and `tie` markers; history-only associations never qualify. Roll-off tie losses join the Need tie-loss award without affecting Need streaks or Robbed. It uses guild-default exclusions and walks rows in original roll order; unknown Need results break a streak, while solo Need and other roll types are skipped. A delayed result can join streaks without advancing the numeric revision.

When these results are present, T4 extends T3 with flags 32 (tie win), 64 (natural 1), and 128 (natural 100) and appends `:highestTieWin:highestRollOffTieLoss` (zero if absent). The original highTie field remains Need-only. Older clients ignore T4. Without those results we still send T3.

The optional guild companion is `T3:utcDay:revision:sent:flags:opponents:winStreak:lossStreak:highLoss:highTie:lowestWin:chaseLosses:rematchWin`. T3 adds a contested win at 25 or lower, a completed chase after at least two Need losses on one item, and a win in the next contested Need roll against the player who beat you. The final five fields are example numbers (zero if unearned). T2 reports only the two loss achievements and their example dice; T1 omits even those examples. Item IDs and opponent names used to detect chases and rematches stay local. The other fields are the largest number of opponents on a win and the best streaks. The message holds only summaries; zeroes are a valid report, distinct from no companion. Keep the field meanings stable and version a changed layout. The receiver checks the base day/revision, rejects older report timestamps, and bounds the scores before replacing the cached results. Existing snapshots and older clients still work; no lifetime state or new SavedVariables migration is needed. The two-client spec covers reports, late outcomes, and week rollover.

## Dungeon and raid recaps

- `/rollgod run` shows the current or most recent visit. `/rollgod runs`
  lists recent visits, newest first. Use `/rollgod run 2` for the previous one.
- `/rollgod run end` stops recording this visit until you leave or restart.
  `/rollgod run start` starts fresh inside a dungeon or raid. Both are local:
  ask guildmates to start fresh too if a reset went undetected.
- The last 30 visits per character retain summaries and personal best/worst
  loot items. Tracking starts after portal entry once the map and difficulty
  are known. A reload resumes the visit. Absences of 10 minutes for dungeons
  or 30 minutes for raids close it. A matching dungeon reset success message
  ends it sooner. Times in the list use the client's local clock.
- With sync enabled, grouped players also send a compact run packet to the
  guild channel with map, difficulty, visit ID, timestamps, Need/Greed totals,
  extremes, streaks and counts of 1s/100s. No item links are sent. Only current
  group members on the guild roster in matching visits are counted. The sender's
  visit ID is bound to one local visit, even across consecutive runs. Late
  joiners can receive earlier totals for the same visit.
- The participant list is based on received summaries, not the entire roster.
  Results are last known, not guaranteed final: a disconnect or leaving before
  a scheduled update can miss the last roll. Map IDs are not unique instance
  identifiers. Verify reset messages and matching with two live guildmates.
  If Forever doesn't emit a reset, re-entering the same dungeon during grace
  resumes it. Use the manual controls to split it.

## In-game demo (development checkout only)

Type `/rollgod demo` to open the demo or return to live data. The scenario
dropdown works on every tab. Direct commands are also available:

- `/rollgod demo full`: populated guild, raid, repeat visits, all roll types and paged history.
- `/rollgod demo tie`: two players share first place.
- `/rollgod demo close`: everyone has a loss; the crown is vacant.
- `/rollgod demo empty`: no rolls or visits.
- `/rollgod demo off`: restore the live window. Reloading also clears demo mode.

The demo clock is fixed to the last full UTC day before reset so Today, This Week and
All Time work even on reset day. The fixtures live in a separate in-memory
table. Real rolls, guild traffic, **Settings** and all non-demo slash commands
remain live. Demo mode is a UI preview, not a way to test capture or sync.

BigWigs removes the `#@debug@` block from the TOC, and `.pkgmeta` excludes
`Demo.lua` itself. Check both the packaged file list and the TOC after a
local packager run with `-d -z -g forever` (no upload, no ZIP).

## Releases

Run `./scripts/test.sh` locally before tagging. With a GitHub remote named
`origin` configured, push the release commit and a new version tag, for example:

```sh
git push origin main
git tag -a v0.1.0 -m "Initial release"
git push origin v0.1.0
```

Only tags matching `vMAJOR.MINOR.PATCH` trigger `.github/workflows/release.yml`.
BigWigs Packager targets Forever (`-g forever`), replaces the TOC version
token and publishes the ZIP to GitHub Releases using the built-in GitHub
token and to CurseForge using the `CF_API_TOKEN` Actions secret. The destination
is `X-Curse-Project-ID` in `RollGod.toc` (1890693). The ZIP should contain a single
`RollGod/` folder with the TOC and runtime Lua files. Keep development-only
paths in the `.pkgmeta` ignore list.
