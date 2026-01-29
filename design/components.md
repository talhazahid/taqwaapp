# TaqwaPath Mobile Component Library v1

## Foundations
- Layout: 16px horizontal padding, 8px spacing grid, 44px touch targets.
- Type: Use display for page titles, body for long text, numericLarge for prayer times.
- Elevation: Use shadow.card for cards, shadow.soft for bottom sheets and audio player.
- Color: Use canvas for app background, surfaceCard for cards, teal for primary actions, gold for next prayer.

## App Shell
- Purpose: App scaffold with top bar, content area, and bottom nav.
- Tokens: color.canvas, spacing.4, size.touch.
- Behavior: Top bar can collapse on scroll, bottom nav stays pinned.

## Top App Bar
- Purpose: Show section title, optional location, and actions.
- Variants: Standard, Compact, Search.
- Tokens: typography.textStyle.headline, color.ink, radius.md.

## Bottom Navigation
- Purpose: 4 to 5 primary tabs.
- Variants: Labeled, Icon only.
- Tokens: color.surfaceCard, color.teal for active, spacing.2.

## Date Strip
- Purpose: Surface showing Hijri and Gregorian date.
- Variants: Home only, compact.
- Tokens: color.tealTint, radius.pill, typography.textStyle.caption.

## Card
- Purpose: Primary container for content blocks.
- Variants: Default, Featured, NextPrayer, Outline.
- Tokens: color.surfaceCard, radius.lg, shadow.card, border.

## Section Header
- Purpose: Section title with optional action.
- Variants: With action, without action.
- Tokens: typography.textStyle.title, color.inkMuted for subtitle.

## Button
- Purpose: Primary actions.
- Variants: Primary, Secondary, Ghost.
- Tokens: color.teal, color.goldTint, radius.sm, size.touch.

## Icon Button
- Purpose: Compact action for nav and player.
- Variants: Outline, Filled.
- Tokens: size.iconLg, radius.md, border.

## Chip and Pill
- Purpose: Tagging, status, and short labels.
- Variants: Neutral, Accent, Next.
- Tokens: radius.pill, typography.textStyle.overline, color.goldTint.

## Input Field
- Purpose: Text entry with optional helper and error.
- Variants: Text, Search, Number.
- Tokens: radius.sm, border, focusRing.

## Segmented Control
- Purpose: Toggle between methods, madhab, language.
- Variants: 2 to 4 segments.
- Tokens: radius.pill, color.surfaceStrong, color.tealTint.

## Prayer Time Card
- Purpose: Shows prayer name, time, and next status.
- Variants: Default, NextPrayer.
- Tokens: typography.textStyle.numericLarge, color.goldTint, border.

## Prayer Countdown Bar
- Purpose: Countdown to next prayer with progress.
- Variants: Inline, Full width.
- Tokens: color.teal, radius.pill.

## Monthly Prayer List
- Purpose: Compact month overview with table rows.
- Variants: Table, List.
- Tokens: typography.textStyle.caption, border.

## Hadith Card
- Purpose: Daily hadith with source reference.
- Variants: Featured, Standard.
- Tokens: typography.textStyle.body, color.goldTint, radius.lg.

## Quran Surah Row
- Purpose: Surah list item with reciter and play.
- Variants: Compact, With duration.
- Tokens: list row layout, button.secondary.

## Audio Mini Player
- Purpose: Persistent audio controls and progress.
- Variants: Collapsed, Expanded.
- Tokens: shadow.soft, radius.xl, color.surfaceCard.

## Calendar Day Cell
- Purpose: Single day with Hijri and holiday.
- Variants: Default, Today, Highlight.
- Tokens: radius.md, color.goldTint, color.tealTint.

## Language Toggle
- Purpose: Switch between English, Urdu, Bangla.
- Variants: List, Segmented.
- Tokens: typography.textStyle.caption, radius.pill.

## Widget: Next Prayer
- Purpose: Home screen widget with next prayer and countdown.
- Variants: Small, Medium.
- Tokens: color.teal, color.gold, typography.textStyle.numericLarge.

## Widget: Hijri Date
- Purpose: Home screen widget with Hijri and Gregorian date.
- Variants: Small, Medium, Large.
- Tokens: color.tealTint, typography.textStyle.caption.