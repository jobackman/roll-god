# Roll God — WoW Forever addon plan

**Goal:** Open `/rollgod` and see who has the luckiest loot dice in your guild, how you compare, and a few stories worth sharing on raid night.

## v1 rules

- One entry per character, not account. Only addon users contribute. Each character records and publishes **only its own** results, even when several guildies see the same roll.
- Record resolved numeric Need and Greed rolls (wins and losses), plus manual rolls with exact bounds 1–100. Ignore passes, choices without a result, loot receipts and other roll ranges. Never infer a roll from a win.
- Count rolls made while guilded, including in groups outside the guild. Scope records to realm, guild and character. On a guild change, start a separate record; never publish the previous guild’s stats to the new guild. Wait for confirmed guild identity before syncing.
- Keep lifetime totals plus recent history from day one. Aim for five scopes: this run, this raid, today, this week and all time. Start with day/week/all-time guild comparisons; add shared run recaps once session matching works. No alt merging, non-user tracking or external service. Let players disable sharing; explain that previously shared summaries may remain cached.

## 0. Build and test locally first

Use [wow-ui-sim](https://github.com/Osso/wow-ui-sim) for Forever. Follow `../better-pallypower/DEVELOPMENT.md` and `../better-pallypower/scripts/simulate.sh`: default to `~/.local/share/wow-ui-sim/forever-v0.1.42/wow-sim`, allow `WOW_SIM_BIN`, and isolate AddOns and WTF in a temporary session. Keep simulator scenarios in `tests/`, outside the addon load list. Use a disposable save fixture for persistence tests rather than the normal no-saved-vars mode.

Start with a load smoke test and deterministic Lua fixtures for two simulated guildmates. Inject events and replay exchanged packets locally; no live players required. Record the target interface and locale. Check these assumptions against available Forever UI sources and simulator support:

1. Inspect loot chat and available loot-history events for Need and Greed, including a loss, a win, an uncontested choice and two copies of the same item. Can we identify the local player, roll type and actual number? Do results arrive once, or are there repeats? Check whether chat settings affect capture.
2. Compare `/roll`, `/roll 1-100`, `/roll 1-99` and another player's roll in system chat. Look for client-provided localized format strings rather than hard-coding English.
3. Verify persistent per-character storage, guild identity, addon prefix registration if required, guild addon messaging, sender names, payload limits and throttling. Test after `/reload` and relogging.

**Exit criterion:** Save repeatable message/event sequences as parser fixtures. Label synthetic inputs and document any unverified server behavior, especially losing-roll visibility and multiplayer delivery. These are not blockers for local development. Pick one authoritative result source per roll type. If the client exposes only winners, do **not** present their average as general loot luck. Ship manual stats first and revisit loot capture before awarding the crown.

## 1. Decide the crown

Combine Need and Greed, weighting each actual roll equally. Manual rolls get their own tab and never influence the crown. For a standard 1–100 die the expected mean is 50.5.

- Qualify after **20 loot rolls**. Show progress before then; leave the title vacant if nobody qualifies.
- **Luck score = (sum of loot rolls + 20 × 50.5) / (number of loot rolls + 20)**. That gives everyone 20 imaginary average rolls for ranking only, so a lucky first evening has less influence. Keep the raw average visible too.
- Example: 20 rolls averaging 65 score **57.75**; 100 rolls averaging 60 score **58.42**. The second player gets the crown. Compare unrounded scores; exact ties share the title.
- These are tunable game rules, not a measure of skill. Revisit after a few guild runs. Show the formula in a tooltip.

## 2. Design direction: a guild night recap

See [DESIGN.md](DESIGN.md) for the visual guidelines, proposed views and simulator review checklist.

Make it feel like opening a native Forever panel to laugh about the night's dice, not checking a performance report. Celebrate ridiculous luck and bad beats equally. Keep jokes about the dice, not the player. No automatic chat announcements.

**Visual style:** Use Blizzard's Forever frame templates, parchment or dark inset backgrounds, gold headings, native fonts, tabs, buttons, tooltips and scrollbars. Reuse built-in dice, loot and item icons and item-quality colors where appropriate. Check assets in the Forever simulator before relying on them. Prefer composing existing textures over shipping custom artwork. Keep exact layout and charts open.

**Example raid recap:** “Johan rolled a 2 on Need, then a 100 on Greed.” “Jaina rolled under 20 four times in a row.” Show the actual rolls, item links when available, and the number of attempts. Only claim sequences that the recorded results support. For short runs, lead with highlights even when nobody meets the 20-roll crown threshold.

### Candidate views and statistics

The following are ideas, not a fixed UI design. Decide screens, navigation and visualizations together later. Keep stats independent of presentation and prepare a seeded demo guild for comparing designs in simulator screenshots.

**Guild leaderboard** — Crown holder, score, raw average, loot roll count, Need/Greed split and last update. Highlight your row. Show unqualified characters separately. Label this as the latest known standings, not an always-online global ranking.

**My dice** — Need, Greed, manual and combined loot views. Show count, mean, best, worst, natural 1s and 100s, plus a ten-bucket distribution. Use “—” for missing values.

**Guild curiosities** — Start with three cards computed from the same data:

- **Perfect Timing:** most natural 100s on Need.
- **Vendor Luck:** largest positive difference between Greed and Need averages (at least 10 of each).
- **The Floor Inspector:** most natural 1s on loot rolls.

Show counts alongside opportunities, share ties and hide awards with no qualifying result. Later: streaks, item-linked highlights and a weekly recap. Don't claim win rates without reliable contest data.

## 3. Local data and guild sync

**Keep recent detail locally; share summaries.** Store a bounded local history (initial target: 30 days) with timestamp, kind, value, optional item ID/link, zone or instance and local session ID. Keep lifetime totals independent of pruning. Use a common server calendar for day and week boundaries; verify available clock/reset APIs before choosing the weekly cutoff. Record session boundaries even before building the recap UI. Treat a raid night separately from an instance lockout: a wipe or reload should not start a new run.

**Guild scopes:** Key summaries by sender, scope and period ID so yesterday's packet cannot overwrite today's. Initially sync all-time, current day and current week; include compact highlight details only where needed. Later, match shared runs via an agreed group session ID, not just an instance name. Test two consecutive runs of the same dungeon, late joiners, midnight rollover and a raid spanning a reload. Never merge ambiguous runs. Retain recent completed session summaries so players can revisit a run after leaving.

**Summary format:** Per character and guild, store a schema version, monotonically increasing revision, and three summaries: Need, Greed and manual. Each summary contains count, sum, min, max, ones, hundreds and ten histogram counts (1–10 through 91–100). Derive combined views and scores locally. Keep a separate cache of guildmates' summaries.

- **Capture:** Normalize local events to `{kind, value, resultID?}`. Use a stable result ID when available to reject repeated notifications for the same roll. Never deduplicate by number or item alone: consecutive identical rolls are valid. Update local totals immediately, increment revision and mark dirty.
- **Publish:** Use a versioned addon prefix on the guild channel, not visible chat. On login/guild join, announce presence and request current summaries. Online peers reply with their own snapshot after a randomized delay, coalescing requests during login bursts. Publish changed totals after a short debounce, with a maximum send rate. Fit the verified byte budget; if needed, sync only ranking/card fields and keep histograms local.
- **Receive:** Require a guild-channel message from a current guild member. Key the record by the API-provided sender, not a name in the payload. Validate version, lengths, numeric bounds and consistent totals. Replace a sender's cached snapshot only on a newer revision; never add received totals. Duplicate and out-of-order messages are harmless. Never execute payloads.
- **Offline behavior:** Cached players remain visible to existing peers while offline. A new install learns only from players it overlaps with online. Missed updates self-correct at the next snapshot. No third-party relaying in v1. Exclude departed members once roster data is reliable.
- **Limitations:** Friendly competition, not cheat-proof. Local SavedVariables can be edited. A lost save may restart revisions below cached values; provide a documented per-player cache reset for recovery before wider release.

## 4. Build in playable slices

| Slice | Deliverable | Acceptance check |
| --- | --- | --- |
| A. Client probe | Minimal `.toc`, simulator launcher and fixtures | Addon loads locally; replay sample events. |
| B. Personal tracker | Parsers, local history, period totals, `/rollgod me` text summary | A scripted run matches expected totals, including losses; a save/load round trip preserves them. |
| C. Guild competition | Score function, guild sync, `/rollgod top` | Two players see the same crown after syncing. Replayed messages never inflate totals. |
| C2. Run recaps | Session matching and scoped highlights | Two runs of the same dungeon stay separate; a reload preserves a raid. |
| D. UI exploration | Agree on screens and visualizations, then prototype with demo data | Review simulator screenshots for empty, provisional, tied and offline states. |
| E. Optional guild pilot | Install instructions and a small raid-night trial | Check server-specific behavior and ask whether the crown feels fair. |

Keep client-specific code in `Capture.lua` and `Sync.lua`, pure aggregation and scoring in `Stats.lua`, initialization/storage in `Core.lua`, and presentation in `UI.lua`. Start with plain Lua and the client's built-in UI. Test pure logic outside the game using the matching Lua version.

**Regression cases:** own vs other players’ results, localized messages, two identical legitimate rolls, repeated loot notifications, 1 and 100 boundaries, wrong manual ranges, no data, qualification at 19/20, tied scores, malformed/old packets, simultaneous logins, sharing disabled, guild switch and missed updates.

## Later: observed guildies

Keep observed rolls separate from owner-reported totals. Before merging observations, establish whether the client exposes a stable shared contest ID and how to reconcile conflicting reports. Without that, two witnesses could give the same roll twice the weight. Leave this out of v1.
