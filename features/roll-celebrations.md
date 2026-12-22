# Live guild roll celebrations

**Status:** Personal celebrations are wired to live loot events. The six fixture buttons remain development-only; live guild delivery is not implemented.

## What pops up?

Make an exceptional roll a brief guild moment. Single-roll previews run just under four seconds. All tie previews run just under five seconds to give the reveal time to land. The soft backdrop keeps the game visible. Only the player's own Blizzard **Need** roll on a **Rare (blue) or better** item qualifies. Greed, manual rolls and unknown quality don't qualify.

| Trigger | Banner | Motion |
| --- | --- | --- |
| Your natural **1** | **YOU DIED** | The red headline slowly fades in over the vignette, followed by “Johan needed on Bonescraper · rolled 1.” |
| A guildmate’s natural **1** | **PRESS F FOR** / **Johan** | A small prompt sits above the roller’s name, which slowly fades in as the headline. “Needed on Bonescraper · rolled 1” follows. The addon doesn’t send a chat message or bind a key. |
| Natural **100**, no confirmed tie | **NOT EVEN CLOSE** | A gold die slams into place on `100`, overshoots, then settles. The subtitle says “rolled 100,” not “won,” unless the win is confirmed. |
| Won a Need tie at **100** | **100 VS 100 → NEVER IN DOUBT** | Your die lights up gold; the other die turns red with an **F**. |
| Lost a Need tie at **100** | **100 VS 100 → 100 WASN’T ENOUGH** | Your die turns red with an **F**; the winner stays lit in gold. Both rolls remain visible. |
| Spectating two guildmates tied at **100** | **100 VS 100 → JOHAN WINS** | Both dice start neutral. After a beat, the winner lights up gold and the losing side turns red with an **F**. |

Both local and guild versions name the roller and show the quality-colored item. For a tie, put the roller at the left die and the other roller at the right die; highlight the confirmed winner. For larger ties, show “3-way tie at 100” (etc.) only when the count is verified. Don't invent an opponent name if it's unavailable. Keep the joke about the dice, not the player. A 1 is a bad roll, not necessarily a loss.

Start with these designs, then consider variants after a guild night. Use original layouts with the client’s built-in Need dice icon and fonts; don’t bundle Blizzard artwork or third-party audio. Anchor the banner near the top center with some padding and avoid full-screen flashes. Right-click dismisses it and stops its sound; other clicks pass through except on the item-link subtitle. Hovering holds the fully revealed banner so the item can be inspected; leaving resumes the countdown. Personal and guild celebration sounds have separate toggles, both on by default. Use built-in WoW cues at the reveal: a human male cry for either natural 1, the same victory cue for a personal tie win and the guild showdown, and the quest-abandon cue for a personal tie loss. No custom clips or downloads. For now, **Show my roll celebrations** and **My celebration sounds** are the live controls. Add a guild display option when guild delivery is ready. Display settings don't control what you publish; the existing guild sharing switch does. Preview all six locally from settings without recording rolls or sending messages.

## Capture and timing

- Use the existing own-roll capture in [Capture.lua](../Capture.lua) and confirmed outcomes in [Contests.lua](../Contests.lua). Hook accepted records in [Core.lua](../Core.lua), including outcome enrichment (`"updated"`). Reuse the loot history handle for matching, not item name or number. Keep stats and history unchanged.
- Prefer the Forever quality marker already used by [Stats.lua](../Stats.lua); if missing, try cached item info and allow a short lookup within the event's live window. Don't guess quality or show a delayed popup once the moment has passed.
- A 1 is ready as soon as its quality and number are known. For a 100 with a history handle, wait briefly for the final outcome so a tied result **replaces**, rather than follows, the generic 100 banner. Use a confirmed same-priority Need tie with winning roll 100 and a known winner. Never infer the winner from roll order or sort order.
- The initial deadline is 1.25 seconds; tune it against live Forever traces. If the result is still missing, show the generic 100 once. No follow-up popup on late enrichment and no replay after reload. A roll without a handle can get a number-only banner; don't match it to another notification by item and value alone.

## Local chat recaps

Each live celebration adds one line to the default chat window with the roller, the item, the result, and a **[Replay]** link. Clicking it restarts the banner on that client, using the existing display and sound settings. It doesn’t post another recap, record another roll, or send anything over the network. The last 100 recaps are replayable until reload. Previews don’t add chat lines.

## Guild delivery

- Add a compact, versioned live event to [Sync.lua](../Sync.lua), separate from the debounced stats snapshot. Send once after classification, when sharing is enabled and guild identity is confirmed. The roller sees their own banner independently; other online guildmates with a compatible addon see it when the message arrives. On each recipient, use the same local recap and replay path as personal celebrations. No guild chat posts, retries, relays, offline replay, or participant lists.
- Share a short event ID, event time, banner type, item ID and quality. For a named tie, decide whether to share one verified opponent name (never the roster); otherwise use an unnamed opponent label on the guild copy. Take the reporting player's display name from the guild message sender; resolve item text locally with a fallback if uncached. Validate message shape, bounds, freshness and guild roster membership. Suppress the sender's own echo and deduplicate by sender and event ID within a bounded live window. These are self-reported, not proof of a result.
- One visible banner and a short, expiring queue; rate-limit noisy senders. When two guildmates tie at 100, prefer one shared Showdown for spectators and keep the personal win/loss punchlines for the rollers. Verify a common drop ID before merging reports across clients. If that ID is unavailable, test publishing only from the confirmed winner instead; never merge based on item and roll alone.

## First playable slice

1. In a development checkout, open `/rollgod settings` and scroll to **Celebration previews** to try all six styles and the two sound toggles. The preview doesn't use live rolls or guild sync.
2. Replay chat-first, history-first, repeated events, late outcomes, and simultaneous drops of the same item. Test Rare and Epic boundaries, unknown quality, Need vs. Greed, a solo 1, and both sides of a two- or three-way 100 tie. Check that stats don't change and each accepted roll pops at most once.
3. Replay packets between two simulated guildmates. Check self-echo, stale or malformed events, switches for display and sharing, a guild change while a roll is pending, and a burst of simultaneous rolls. Then verify actual guild delivery and the 100 wait on live Forever.

**Open questions for the pilot:** Is Rare+ too noisy on loot-heavy raid nights? How long can we wait for a 100 tie before the joke feels late? Can we reliably identify and deliver a single showdown when two guildmates tie, including when only one of them shares?
