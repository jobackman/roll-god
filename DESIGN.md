# Roll God — visual design guide

**Make it look like Blizzard added a guild luck feature to WoW Forever.**
Opening Roll God after a raid should feel like reliving the night's best and
worst rolls with friends. The first thing you notice should be a story worth
telling, not a table you have to interpret.

Use this guide when building or reviewing a screen. [PLAN.md](PLAN.md) owns
scoring, scope and data rules. The visual principles below are shared across
views. Layouts, award names and charts are proposals to test in the simulator,
not a promise that every feature or asset is available.

## The visual reference: Forever Professions

Open **Professions** in the Forever client and look at the whole window before
designing a panel. Borrow its frame, spacing, hierarchy and materials. Notice
how the upper panels span the width, the smaller panels line up below, and the
illustrations fade into the brown background behind the useful information.

| Element | Roll God treatment |
| --- | --- |
| Window | Native gold-trimmed frame, dark textured brown interior, centered gold title, red close button. Keep dimensions and position stable across tabs. |
| Portrait | Circular upper-left medallion. Try a native dice, crown or treasure icon. Keep it legible at actual UI scale. |
| Navigation | Vertical icon tabs attached to the right edge. Use native borders, selected glow, distinct hover feedback and named tooltips. Anchor Settings separately at the bottom. |
| Panels | Inset borders and shared edges. Give the main story the largest area. Use a faint, thematic illustration in spare space, never behind text at full strength. |
| Type | Native Blizzard font objects. Gold for headings, light text for names and results, muted text for context. Use spacing and alignment before adding another font size. |
| Colour | Class colours for known classes; item-quality colours for actual items. Keep other accents scarce. Pair colour with text, icons or selection borders. |
| Controls | Reuse Forever dropdowns, scrollbars, buttons, status bars, item links and GameTooltip behaviour. Use the same control in the same place across views. |

Inspect the Forever UI sources and verify templates and artwork in the simulator
before depending on them. Prefer composing shipped assets to bundling art. If
an illustration is unavailable, a clean inset with a native icon is enough.

**Avoid:** flat web dashboards, rounded tiles, oversized numbers, a rainbow of
meter bars, generic chart skins, and decorative texture that competes with text.
The window should look at home beside Professions, not like an overlay on it.

## Navigation and layout

Start with five content tabs and a separate Settings tab. Icon descriptions
below are search targets, not verified asset names. Use shared native bottom
period tabs on Overview, Guild standings, Hall of Fame awards and My Luck. Keep the same selection across
Today, This Week and All Time. Explain UTC midnight and weekly reset boundaries in a tooltip.

### 1. Overview · crown

Keep the crown first, followed by two spotlight cards for the selected period.
Prefer earned feats over average-based champions. For the second card, prefer
another headline winner, then another award family (dice, quality, playstyle,
contest, or champion). Clicking a guild award opens Hall of Fame → Awards. Fill spare
slots with personal loot stories such as hitting both natural extremes or a cold
streak, falling back to basic loot stats; do not show unearned guild awards.

Follow the spotlight with **Your Roll Story**: the newest standout contest
among the last 20 eligible loot rolls in the selected period (a one-point
margin or a win after three contested losses), or an active hot streak if
there's no standout contest. Show up to five rolls oldest to newest, each
paired with the native Need dice or Greed coin, or a quiet empty state. All Time uses the last 30 days of retained detail. Link to the
All rolls in My Luck without changing the selected period.

```text
 (portrait)                 Roll God                         [X]
 ┌──────────────────────────────────────────────────────────┐
 │ THE ROLL GOD                                             │  [Crown]
 │ [portrait]  Player name                    faded crown   │  [Banner]
 │             Confirmed wins · No losses                  │  [Dice]
 └──────────────────────────────────────────────────────────┘  [Dungeon]
 ┌────────────────────────────┬─────────────────────────────┐  [Scroll]
 │ Guild or personal spotlight                             │
 │ Featured award             │ Featured award              │
 └────────────────────────────┴─────────────────────────────┘
 Your Roll Story                                   [My Luck]
 ┌──────────────────────────────────────────────────────────┐
 │ So Close!                                                │
 │ Rolled 96 (Need) and lost by 1 on [Item].                 │
 │ Latest loot rolls  •  [die] 18  [coin] 42  [die] 81        │
 └──────────────────────────────────────────────────────────┘
 Reporting guildmates · Loot rolls · Last update               [Cog]
 [Today] [This Week] [All Time]
```

Each award needs a recipient, the actual feat and enough
context to judge it: **“4 natural 100s in 47 loot rolls.”** Put eligibility and
a short joke in the tooltip. For example, *The Cursed: “Have you considered a
different set of dice?”* Aim the joke at the dice, never at someone's worth
as a player. Try a skull, coins or a crown as subdued background art.

### 2. Guild · banner

Borrow the guild roster's selectable rows and the PvP scoreboard's aligned
columns. On the left: rank, player, loot roll count, raw average and crown
record, with sortable headers, subtle medal accents and a mark for your own
character. On the right: the selected player's Need/Greed split, raw average
and crown status. Keep the selected row distinct from your own row.

Separate players with an eligible win from those who don't qualify.
Show the latest known standings, including cached contributors, with
freshness available per player. Raw averages don't determine the crown.

### 3. Hall of Fame · crown

Keep period-based Awards separate from persistent Records, Rivalries and
Champions. Records link to retained evidence in Epic Loot or the personal
contest inspector. Rivalries compare actual awards, never two losing dice.
Champions preserves the last observed weekly titles including shared crowns.
Keep these archives local and never imply coverage of unobserved weeks.

### 4. My Luck · dice

- **Distribution:** All counts each die once. Need, Greed, Roll-off and Manual
  are filters; Roll-off is a subset of Manual. Compare the selected average
  against equally sized sets of fair dice. Ten bars start at zero with a line
  at total ÷ 10. Show range, count and percentage on hover, streaks below.
- **Odds:** compare actual wins with the sum of 1/field size for confirmed
  equal-chance contests. Filter the entire page. Show rates by opponent count
  and up to three distinct highlights, favoring Need and roll-offs.
- **Loot:** show numeric rolls and confirmed contests separately by quality
  and type. Always show Uncommon through Epic. Click through to retained rolls
  and then individual contests without changing History filters.
- On All Time, highlights and drill-downs use the last 30 days. Archived
  results never infer missing competitor counts, winners or streak order.
- **Luck timeline:** rolling average against 50.5. Label the window size and
  restrict the chart to available history. Missing observations are not zeroes.

### 5. Roll History · scroll

Use a compact native loot-history list: item icon and link when known, roll
type, value, instance and timestamp. Support filtering and search. Manual rolls
and missing item links must still make sense as rows. Explain that individual
history is local and retained for 30 days, unlike lifetime totals.

### Settings · cog

Keep preferences out of the storytelling panels. Make guild sharing, sync
status and what is shared easy to find. Explain that turning sharing off
doesn't remove summaries already cached by other players.

## Design for the data we actually have

- **This Week:** Highest positive score with a contested win earns Roll God.
  Lowest negative score after five eligible contests earns The Cursed. Ties share titles.
- **Today and All Time — Crown:** Most confirmed contested Need or verified roll-off wins on Rare or
  better loot. One win qualifies; equal win totals share the crown, and losses
  don't affect rank.
- **Today and All Time — The Cursed:** Most confirmed contested Rare+ Need losses (at least three).
  Equal loss totals share the spotlight.
- **Small or empty guild:** show personal highlights and distinguish no guild,
  sync off, no crown report, and no confirmed contests. Use “—” for unknown values.
- **Evidence:** guild standings share numeric summaries and confirmed outcome
  counts, not history. Gate awards on actual data; never infer a win from a
  high roll or a loss from a low one.
- **Ties and long names:** allow full Forever names including surnames. Show
  all tied winners or provide an obvious way to inspect the full list. Reflow
  panels rather than shrinking text. Keep essential context visible on hover.
- **Scope:** keep manual rolls separate from loot luck. Match every heading,
  denominator, filter and tooltip to the same period and population.

## Build and review loop

1. Build the frame, portrait, tabs and one Overview before the other views.
   Start with the guild-first sketch. Do not lock dimensions until reviewed
   at normal game scale.
2. Seed a deterministic **simulator-only** guild. Include long names, ties,
   a player just below eligibility, an offline player, an empty guild and
   repeated dungeon runs. Keep fixture data out of live saves and sync.
3. Compare screenshots against Forever Professions. Check the populated,
   sparse and empty layouts, tab selection, hover states, text clipping,
   tooltips and scroll behaviour. Verify assets again in the live client.
4. Review screenshots together before expanding the UI. Record settled
   decisions here so later views use the same visual language.

**Review test:** Can you tell whose moment it was, what happened and how many
rolls it took at a glance? Does it still look like Forever with the numbers
and names removed?
