# Live guild roll celebrations

**Status:** Personal and guild celebrations are wired to live loot events. The fixture buttons remain development-only. Live delivery between two WoW Forever clients still needs a check.

## What pops up?

Make an exceptional roll a brief guild moment. Personal single-roll previews run just under four seconds. The guildmate natural 1 and tie reveals get closer to five seconds to let the extra beats land. The soft backdrop keeps the game visible. The player's own Blizzard **Need** roll or verified 1–100 **Roll-off** on a **Rare (blue) or better** item can qualify. Greed, unassociated manual rolls, and unknown quality don't qualify.

| Trigger | Banner | Motion |
| --- | --- | --- |
| Your natural **1** | **YOU DIED** | The **1** opens large and centered, then rises and stays. A red line grows outward as the headline fades in, followed by the item detail. |
| A guildmate’s natural **1** | **PRESS F** / **For** / **Johan** | **PRESS F** appears first, then a smaller **For**. Both rise and shrink as the name fades in. The item detail comes last. No key is bound. |
| Natural **100**, no confirmed tie | **NOT EVEN CLOSE** | A gold die slams into place on `100`, overshoots, then settles. The subtitle says “rolled 100,” not “won,” unless the win is confirmed. |
| Won a Need tie | **99 VS 99 → NO SWEAT** | Both dice show the actual roll (99 in this example). Your die lights up gold; the other die turns red with an **F**. |
| Lost a Need tie | **99 VS 99 → NOT GOOD ENOUGH** | Your die turns red with an **F**; the winner stays lit in gold. Both rolls remain visible. |
| A guildmate wins a Need tie | **99 VS 99 → JOHAN WINS** | Both dice start neutral. After a beat, the winner lights up gold and the losing side turns red with an **F**. |

Both local and guild versions name the roller and show the quality-colored item. For a tie, put the roller at the left die and the other roller at the right die; highlight the confirmed winner. For larger ties, show “3-way tie at 99” (etc.) only when the count is verified. Don't invent an opponent name if it's unavailable. Keep the joke about the dice, not the player. A 1 is a bad roll, not necessarily a loss.

Start with these designs, then consider variants after a guild night. Use original layouts with the client’s built-in Need dice icon and fonts; don’t bundle Blizzard artwork or third-party audio. Anchor the banner near the top center with some padding and avoid full-screen flashes. Right-click dismisses it and stops its sound; other clicks pass through except on the item-link subtitle. Hovering holds the fully revealed banner so the item can be inspected; leaving resumes the countdown. Personal and guild celebration sounds have separate toggles, both on by default. Use built-in WoW cues at the reveal: Human Male Main Death A for either natural 1, the same victory cue for a personal tie win and the guild showdown, and the quest-abandon cue for a personal tie loss. No custom clips or downloads. **Show my roll celebrations** and **Show guildmate roll celebrations** independently control local banners and recaps. Display and sound settings don't control what you publish; the existing guild sharing switch does. Preview all six locally from settings without recording rolls or sending messages.

## Capture and timing

- Use the existing own-roll capture in [Capture.lua](../Capture.lua) and confirmed outcomes in [Contests.lua](../Contests.lua). Hook accepted records in [Core.lua](../Core.lua), including outcome enrichment (`"updated"`). Reuse the loot history handle for matching, not item name or number. Keep stats and history unchanged.
- Prefer the Forever quality marker already used by [Stats.lua](../Stats.lua); if missing, try cached item info and allow a short lookup within the event's live window. Don't guess quality or show a delayed popup once the moment has passed.
- Celebrate only a confirmed same-priority Need tie in which your roll matches the winner's. Never infer the winner from roll order or sort order.
- Skip local and guild celebrations for known solo rolls: a Need outcome of `solo` before the banner fires, or a verified roll-off with no other accepted 1–100 die. This doesn't affect stats or weekly awards.
- For a 1 or 100 with a history handle, wait up to 1.25 seconds so a confirmed tie can replace the standalone banner. If the result is still missing, show only the standalone banner. Rolls from 2 to 99 have no standalone banner, so wait up to three minutes for the group to finish rolling.
- There's no follow-up popup after the applicable Need deadline or after reload. A Need roll without a handle can get a standalone 1 or 100 banner; don't match it to another notification by item and value alone.
- Roll-offs use the verified award callback in [RollOff.lua](../RollOff.lua). Both standalone extremes and ties wait for the award and require an unambiguous accepted 1–100 pool. Only ties with the award winner count; a tie takes precedence over a natural 1 or 100 banner. These are labeled **Roll-off** because Gargul doesn't reliably distinguish Soft Reserve from other roll-offs.

## Local chat recaps

Each live celebration adds one line to the default chat window with the roller, the item, the result, and a **[Replay]** link. Natural 1 recaps lead with **YOU DIED** or **PRESS F for [name]**, matching their banners. Clicking it restarts the banner on that client, using the existing display and sound settings. It doesn’t post another recap, record another roll, or send anything over the network. The last 100 recaps are replayable until reload. Development previews add a clearly labeled **[Roll God Preview]** recap and exercise the same replay link without recording or sharing a roll.

## Guild delivery

- [Sync.lua](../Sync.lua) sends one live `V1` addon packet after classification, separate from the debounced stats snapshot. Sending and receiving require the existing guild sharing switch and a confirmed roster. Recipients with a compatible addon and guildmate celebrations enabled see the banner and local chat recap. No guild chat posts, retries, relays, or offline delivery.
- [GuildCelebrations.lua](../GuildCelebrations.lua) carries the send time, sender-local serial, banner type, item ID, quality and optional verified tie count. It uses the guild message sender's name, never sends opponent names or item links, and displays a clickable item ID fallback on an uncached client. It validates bounds and freshness, suppresses the sender's own echo and deduplicates and rate-limits each sender. Reports are self-reported, not proof of a result.
- Only the confirmed winner sends a Showdown; tied losers see their own result locally. The legacy `T` code still carries 100 ties. The `S` code adds the actual roll for Need ties at 1–99. Roll-offs use `O` for standalone extremes and `R` for ties, with the roll included in both. Older clients ignore unrecognized codes rather than showing the wrong type. No cross-client merge is attempted based on item and roll alone.

## First playable slice

1. In a development checkout, open `/rollgod settings` and scroll to **Celebration previews** to try all six styles and the two sound toggles. The preview doesn't use live rolls or guild sync.
2. Replay chat-first, history-first, repeated events, late outcomes, and simultaneous drops of the same item. Test Rare and Epic boundaries, unknown quality, Need vs. Greed, a solo 1, and both sides of two- or three-way ties, including at 99 and 100. Check that stats don't change and each accepted roll pops at most once.
3. `tests/guild-celebrations.lua` exercises sending and receiving guild events, suppressing echoes and duplicates, rejecting stale or malformed events, and replaying the received banner locally. `scripts/test-gargul.sh` checks award-triggered celebrations against Gargul. Verify actual guild delivery and outcome timing on two live Forever clients.

**Open questions for the pilot:** Is Rare+ too noisy on loot-heavy raid nights? How long can we wait for a tie before the joke feels late? Can we reliably identify and deliver a single showdown when two guildmates tie, including when only one of them shares?
