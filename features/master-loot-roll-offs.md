# Master loot and soft reserve roll-offs

**Status:** The [adapter API](../DEVELOPMENT.md#roll-off-adapter-api) and Gargul integration now link accepted manual rolls to items and matching awards in private history. The [simulator test](../DEVELOPMENT.md#gargul-simulator-integration-optional) covers Gargul 8.1.7. Live delivery, especially remote awards, remains unverified. Matched roll-offs remain visible in private history and eligible Epic Loot reports. Verified contested 1–100 wins on Rare or better loot count toward the Roll God crown, but roll-off losses do not count toward Roll Peasant. Other adapters, grouping across separate roll-off requests, and SR-specific statistics are still proposed.

## Goal

Show what a manual roll was for, who competed and whether the player won. Support soft reserve (SR), main spec before off spec (MS > OS) and open master loot rolls. Ideally, a raid member can use Roll God without installing the organizer's loot addon.

`Capture.lua` counts only the local player's manual 1–100 rolls. Unlike Blizzard Need/Greed results, these rolls have no loot history ID. Keep the ID-based matching in `Contests.lua` intact. A reservation establishes eligibility, not that a contest has started.

## First milestone: observe real raids

Use the development-only recorder in `Trace.lua` with [`/rollgod trace sr`](../DEVELOPMENT.md#soft-reserve-trace-development-checkout-only). Don't change production stats or sync.

- Record timestamps, visible system rolls from all players with bounds, relevant raid warnings and group announcements with senders, item links and loot receipts.
- Record loot addon versions, available lifecycle callbacks, relevant addon message prefixes and narrowly scoped payloads. Note leader and master looter identities where available.
- Keep a bounded local buffer larger than the current 400 entries. Don't capture unrelated conversations or transmit traces. Redact names consistently before sharing.
- Compare organizer and ordinary member views, including a member without the organizer's addon. Collect examples for Gargul, LootReserve, SoftRes.it workflows and manual master loot. Note the actual rules, accepted rolls and awards separately.

**Exit criterion:** Replay sanitized fixtures in tests. For each tested setup, document what a member can observe about opening, eligibility, closing and awarding. Mark missing signals as unknown.

## Integration candidates

These are upstream leads, not verified Forever APIs. Check the installed versions and which clients receive each signal.

- **Gargul:** inspect [RollOff.lua](https://github.com/papa-smurf/Gargul/blob/master/Classes/RollOff.lua) for `GL.ROLLOFF_STARTED`, `GL.ROLLOFF_ROLL_ACCEPTED`, `GL.ROLLOFF_STOPPED` and `CurrentRollOff`. Check [AwardedLoot.lua](https://github.com/papa-smurf/Gargul/blob/master/Classes/AwardedLoot.lua) for `GL.ITEM_AWARDED`. Start here.
- **LootReserve:** [Comm.lua](https://github.com/ZEUStiger/LootReserve/blob/master/LootReserve/Comm.lua) exposes roll requests with item, players, duration and phase, plus pass and deletion messages. Verify how closure and awards are communicated.
- **[SoftRes.it](https://softres.it/), [SoftRes addon](https://www.curseforge.com/wow/addons/softres) and [WeakAura](https://softres.it/weakaura):** determine whether each provides live roll signals or only reservation data.
- **Chat fallback:** recognize tested, localized announcement formats from trusted organizers. Don't open a contest on an arbitrary item link.

Prefer verified local addon events, then verified group addon messages, then recognized announcements. Normalize them into one contest lifecycle. Multiple sources describing one action must not create extra contests or rolls.

## Contest lifecycle

**Use the timer to stop accepting rolls, not the handout.** A master looter may distribute several items long after rolling ends.

1. **Rolling:** Open on a recognized request. Track organizer, item, source, contest ID if available, round, eligible players, allowed ranges and deadline. Prefer an explicit duration; test 30 seconds as a fallback. Time alone never proves a roll belongs to an item.
2. **Awaiting award:** Stop collecting on an explicit stop or deadline. A new request can close a previous chat-only window when only one can be distinguished. Keep multiple awards pending. Leave ambiguous rolls manual.
3. **Resolved or unknown:** Use a reliably matched award or trusted winner announcement. A loot receipt can corroborate an award but may just be the master looter picking up the item. Never infer a winner from the highest roll, a timeout or an item link alone. Preserve the numeric roll even if the outcome stays unknown.

For example, if Johan rolls 87 and Bob rolls 91 for the same item, record a loss by four only if both rolls competed at the same priority and Bob's win is confirmed. A later trade must not pull intervening rolls into this contest.

## Implementation and statistics

- Extract a reusable all-player roll parser from `Capture.lua` while preserving existing personal capture. Route events in `Core.lua` to an independent roll-off module with optional addon adapters.
- Associate contest details with the original roll rather than recording it twice. Keep participant details local. Separate dice rolled, unique contestants and contests entered.
- Allow multiple authorized rolls per person, including identical values. Track rerolls as rounds of one contest. Respect passes, deleted rolls, cancellations and priority changes. Don't assume a range always means a particular priority.
- Preserve custom bounds for context, but exclude non-1–100 rolls from ordinary luck statistics. Do not label a verified roll-off as SR without independent evidence.
- Later, expose item details, rivals and outcomes in My Luck, Competition and Adventures. Count only confirmed contested wins and losses in contested win rates. Show solo wins and unknowns separately.

## Questions to settle with fixtures

- Can a member without the loot addon reliably distinguish SR from open rolls, or should the UI say only “Roll-off”?
- How do we distinguish simultaneous contests, duplicate drops and delayed awards for identical items? When should unresolved awards expire?
- Which signals distinguish repeated notifications from legitimate extra rolls, ties and deleted results?
- Can we replay unrelated manual rolls, missing announcements and conflicting sources without changing existing manual totals or Blizzard contest results?
