# TaqwaPath Mobile UI Kit v1

This UI kit translates the current TaqwaPath theme into reusable mobile components.
All values come from `design/tokens.json`. Layout usage references `design/screens.md`.

## Foundations
- Grid: 4px base, 8px rhythm. Standard horizontal padding 16.
- Touch: 44px minimum target.
- Typography: use textStyle.* and fontFamily.* from tokens.
- Color: canvas for app background, surfaceCard for cards, teal for primary, gold for highlight.
- Radius: sm 10, md 14, lg 20, xl 24, pill 999.
- Shadows: card for cards, soft for overlays and players, lift for primary CTAs.
- Motion: duration.base 180ms, easing.standard.

## Layout Rules
- Section spacing: 16 between major blocks, 12 inside cards, 8 between inline items, 4 for micro spacing.
- Safe areas: top and bottom respected; bottom nav sits above safe area.
- Scroll: keep one main scroll region per screen. Use sticky header only when needed.

## Components

### App Bar
- Anatomy: left (back/brand), center (title), right (actions).
- Size: 56 height, padding 16.
- Type: headline for title, caption for subtitle.
- States: default, scrolled (slight shadow, 90% canvas opacity).
- Tokens: color.canvas, typography.textStyle.headline, shadow.card.

### Bottom Navigation
- Anatomy: icon + label per tab (4-5 tabs).
- Size: 64 height, label caption.
- States: active (teal), inactive (inkMuted).
- Tokens: color.surfaceCard, color.border, color.teal.

### Card
- Anatomy: container with optional header, body, actions.
- Variants: default, featured, nextPrayer, outline.
- Padding: 16.
- Tokens: color.surfaceCard, radius.lg, shadow.card, color.border.

### Section Header
- Anatomy: title + optional action button.
- Tokens: textStyle.title, color.inkMuted for subtitle.

### Button
- Anatomy: icon optional + label.
- Size: height 44, horizontal padding 20-24.
- Variants: primary, secondary, ghost.
- States: default, pressed, disabled.
- Tokens: color.teal, color.goldTint, color.border, shadow.lift.

### Icon Button
- Size: 40-44 square, radius.md.
- Variants: outline, filled.
- Tokens: color.surfaceCard, color.border, color.tealTint.

### Chip / Pill
- Use: tags, status, filters.
- Size: height 28-32, padding 8-12.
- Variants: neutral, accent, next.
- Tokens: radius.pill, color.goldTint, textStyle.overline.

### Input Field
- Anatomy: label, input, helper text.
- Size: height 44, padding 12.
- States: default, focused, error, disabled.
- Tokens: color.border, color.focusRing, textStyle.body.

### Segmented Control
- Use: view switch, language, method.
- Size: height 36-40.
- States: active segment uses tealTint.
- Tokens: radius.pill, color.surfaceStrong, color.tealTint.

### List Row
- Use: surah list, chapter list, settings rows.
- Size: min height 64, padding 12.
- Anatomy: left icon/number, title, meta, right action.
- Tokens: radius.md, border, textStyle.body.

### Prayer Time Card
- Use: daily prayer grid and widgets.
- Size: min height 88.
- Anatomy: name, time, next tag, countdown bar.
- Variants: default, nextPrayer.
- Tokens: textStyle.numericLarge, color.goldTint.

### Countdown / Progress Bar
- Height: 6.
- Use teal fill, muted track.
- Tokens: color.teal, radius.pill.

### Date Strip
- Use: home and calendar summary.
- Height: 44.
- Tokens: color.tealTint, radius.pill, textStyle.caption.

### Audio Mini Player
- Anatomy: play/pause, title, progress, time.
- Size: height 64, radius.xl.
- States: collapsed, expanded.
- Tokens: shadow.soft, color.surfaceCard.

### Calendar Cell
- Anatomy: gregorian day, hijri day, optional label.
- States: default, today, holiday.
- Tokens: color.tealTint for today, color.goldTint for holiday.

### Toggle and Checkbox
- Use: notifications, hawl, reminders.
- Size: 32-36 height.
- Tokens: color.teal, color.border.

### Bottom Sheet
- Use: settings, language switch, adhan selection.
- Size: 70-90% height max.
- Tokens: shadow.soft, radius.xl, overlay.

## Component Spacing
- Card to card: 16.
- Row to row inside lists: 8.
- Label to input: 6.
- Header to content: 12.

## States and Feedback
- Loading: skeleton blocks in surfaceStrong.
- Empty: card with icon + message + action.
- Error: inline message in goldStrong + retry button.
- Success: inline message in teal.

## Widgets
- Next Prayer: time in numericLarge, label in caption, background teal or gold gradient.
- Hijri Date: date pill + Gregorian subtitle.
- Use compact spacing and 2-3 lines max.

## Accessibility
- Contrast: ink on surface, teal on white, gold only for accents.
- Text scaling: allow vertical expansion in cards and lists.
- Motion: respect reduced motion; avoid parallax.