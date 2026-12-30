# Roll God — visual design guide

**Make it look like Blizzard added a guild luck feature to WoW Forever.**
Opening Roll God after a raid should feel like reliving the night's best and
worst rolls with friends. The first thing you notice should be a story worth
telling, not a table you have to interpret.

Use the [gallery](README.md) as the current visual reference and the
[development guide](DEVELOPMENT.md) to reproduce screens with demo data.

## The visual reference: Forever Professions

Open **Professions** in the Forever client and look at the whole window before
designing a panel. Borrow its frame, spacing, hierarchy and materials. Notice
how the upper panels span the width, the smaller panels line up below, and the
illustrations fade into the brown background behind the useful information.

| Element | Roll God treatment |
| --- | --- |
| Window | Native gold-trimmed frame, dark textured brown interior, centered gold title, red close button. Keep dimensions and position stable across tabs. |
| Portrait | Keep the die legible inside the upper-left medallion at normal UI scale. |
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

Keep the five content tabs on the right, with Settings anchored separately below.
Overview, Guild standings, Hall of Fame awards and My Luck share a period:
Today, This Week or All Time. Explain UTC midnight and regional weekly reset
in tooltips. Roll History has its own period and filters.

### Overview

Keep the crown first, followed by two spotlight cards for the selected period.
Prefer earned feats over average-based champions. For the second card, prefer
another headline winner, then another award family (dice, quality, playstyle,
contest, or champion). Clicking a guild award opens Hall of Fame → Awards. Fill spare
slots with personal loot stories such as hitting both natural extremes or a cold
streak, falling back to basic loot stats; do not show unearned guild awards.

Keep **Your Roll Story** personal. Pair each recent die with the Need or Greed
icon and preserve the period when opening My Luck.

Each award needs a recipient, the actual feat and enough
context to judge it: **“4 natural 100s in 47 loot rolls.”** Put eligibility and
a short joke in the tooltip. For example, *The Cursed: “Have you considered a
different set of dice?”* Aim the joke at the dice, never at someone's worth
as a player.

### Guild

- **Standings:** Align sortable columns, distinguish the selected player from
  the current character and explain provisional scores. Show the selected
  player's breakdown and report age. Don't confuse raw averages with points.
- **Epic Loot:** Pair the selected award with its reported dice. Distinguish
  missing dice from an uncontested award. Keep the lockout boundary visible.

### Hall of Fame

Keep period-based Awards separate from persistent Records, Rivalries and
Champions. Records link to retained evidence in Epic Loot or the personal
contest inspector. Rivalries compare actual awards, never two losing dice.
Champions preserves the last observed weekly titles including shared crowns.
Keep these archives local and never imply coverage of unobserved weeks.

### My Luck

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

### Roll History

Use a compact native loot-history list: item icon and link when known, roll
type, value, instance and timestamp. Support filtering and search. Manual rolls
and missing item links must still make sense as rows. Explain that individual
history is local and retained for 30 days, unlike lifetime totals.

### Settings

Keep preferences out of the storytelling panels. Make guild sharing, sync
status and what is shared easy to find. Explain that turning sharing off
doesn't remove summaries already cached by other players.

## Review checklist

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
- **In the simulator:** check full, tied, unqualified and empty demo states.
  Test scrolling, hover, selection and clipping at normal scale.
- **In Forever:** compare the frame against Professions and verify textures,
  fonts and tooltips in the client.

**Review test:** Can you tell whose moment it was, what happened and how many
rolls it took at a glance? Does it still look like Forever with the numbers
and names removed?
