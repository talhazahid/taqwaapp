# TaqwaPath Mobile Screens v1

This spec translates the current web theme into high-fidelity mobile layouts for Home, Salah, and Quran.
Use `mobile-app/design/tokens.json` for all values. All sizes are in px.

## Base layout
- Viewports: 390x844 (iOS) and 360x800 (Android). Use fluid widths.
- Grid: 4px base spacing. Standard horizontal padding 16.
- Safe areas: Respect top/bottom safe area. Bottom nav sits above safe area.
- Surface: App background uses color.canvas + gradient.canvas.
- Cards: Use radius.lg, shadow.card, 1px border color.border.
- Touch targets: size.touch (44) minimum.
- Type: Use typography.textStyle.* and font families from tokens.

## App shell
- Top app bar: height 56, padding 16, background color.canvas with 90% opacity.
- Bottom nav: height 64, background color.surfaceCard, top border 1px color.border.
- Audio mini player: height 64, radius.xl, shadow.soft, sits 12px above bottom nav.

-----------------------------------------------------------------------

## Screen 1: Home

Purpose: Daily overview + quick access to core features.

Layout order (top to bottom)
1) Top App Bar
- Left: brand mark (32x32) with text "TaqwaPath" using textStyle.headline.
- Right: bell icon and search icon (iconLg). Icon buttons use outline style.

2) Date Strip
- Height 44.
- Left pill: Hijri date with icon, uses color.tealTint background and radius.pill.
- Right: Gregorian date in caption style (inkMuted).

3) Next Prayer Hero Card (Featured)
- Full width card, padding 16.
- Background: gradient.featuredCard.
- Header row: "Next prayer" (caption, overline) + location chip.
- Primary time: large time in numericLarge (e.g., 03:45 PM).
- Subtext: "Asr starts in 01:12:45" (body, inkMuted).
- Progress bar: height 6, radius.pill, teal fill.
- CTA row: Primary button "View all timings" + ghost "Settings".

4) Prayer Strip
- Horizontal scroll row of compact prayer chips (6 items).
- Each chip: name + time, radius.pill, surfaceCard.
- Next prayer chip uses goldTint background and goldStrong text.

5) Quick Actions Grid
- 2 rows x 3 tiles, gap 12.
- Tiles: Salah, Quran, Hadees, Calendar, Zakat, More.
- Each tile: icon (24), label (caption), subtle border.

6) Hadith of the Day Card
- Title: "Hadith of the day" (headline).
- Arabic snippet in arabicBody, right aligned.
- English summary in body.
- Reference row: chip + source text.
- Actions: ghost "Share" + secondary "Save".

7) Listen Quran Card
- Compact card with reciter name, surah suggestion.
- Right-side play icon button.

8) Bottom Navigation
- Tabs: Home, Salah, Quran, Calendar, More.
- Active: teal icon + label, inactive inkMuted.

Notes
- Keep vertical rhythm: 16 between major sections, 12 inside cards.
- Use subtle hero glow behind the first card.

-----------------------------------------------------------------------

## Screen 2: Salah

Purpose: Accurate timings, next prayer, and notifications.

Layout order
1) Top App Bar
- Title: "Salah Timings" (headline).
- Subtitle: city + country (caption, inkMuted).
- Actions: location icon + settings icon.

2) Segmented Control
- Options: "Today" and "Month".
- Active segment uses tealTint background.

3) Today View (default)

3.1) Next Prayer Card
- Same style as Home hero, but includes full countdown timer.
- Adds "Adhan in" label.

3.2) Prayer Grid
- 2 columns, 3 rows, gap 12.
- Each card: prayer name + time. Next prayer uses goldTint and goldStrong.

3.3) Settings Summary Card
- Row with method chip (e.g., "MWL"), madhab chip ("Hanafi"), and timezone.
- Button: "Adjust calculation" (ghost).

3.4) Notifications Panel
- List of prayer rows with toggle on right.
- Row details: prayer name, time, "Adhan" selection.
- Secondary row: pre-adhan reminder (e.g., 10 min) and vibration toggle.

4) Month View (when selected)

4.1) Month Header
- Month selector + year + download icon.

4.2) Monthly List
- Each row: date + Fajr/Dhuhr/Asr/ Maghrib/Isha in compact text.
- Use horizontal scroll if needed for small screens.

4.3) Export/Share
- Button row: "Share" and "Download PDF" (ghost).

Notes
- Notification controls need clear states (on/off).
- Add optional adhan audio selector in settings sheet.

-----------------------------------------------------------------------

## Screen 3: Quran

Purpose: Reciter selection + surah playback.

Layout order
1) Top App Bar
- Title: "Listen Quran".
- Right action: reciter switch icon.

2) Search Bar
- Full width input with search icon.
- Placeholder: "Search surah by name or number".

3) Filter Chips
- Chips: All, Makkah, Madinah, Juz, Favorites.
- Active chip: tealTint background.

4) Reciter Card
- Left: reciter name + style.
- Right: button "Change".
- Subtext: "Murattal" in caption style.

5) Surah List
- List rows with number pill, surah name, duration, play button.
- Play button uses secondary style.

6) Audio Mini Player (when playing)
- Row with play/pause, title, and progress bar.
- Uses shadow.soft and radius.xl.

Notes
- Keep list rows at 64 height with 12 inner padding.
- Duration text uses caption style, inkMuted.

-----------------------------------------------------------------------

## Screen 4: Hadith Library

Purpose: Browse collections, filter, and read hadith details with sharing.

Layout order
1) Top App Bar
- Title: "Hadith Library".
- Right action: filter icon.

2) Search Bar
- Full width input with search icon.
- Placeholder: "Search collections or narrators".

3) Filter Row
- Chips: Popular, Fiqh, Ethics, All.
- Active chip uses tealTint background.

4) Collection List
- Card list, 1 per row.
- Each card: collection title, compiler, short summary, chip row (count + reference).
- CTA: "Browse chapters" in primary button style.

5) Chapter List (drill down view)
- Section header: collection name + count.
- List rows: chapter number, title, and count.
- Tap opens hadith list.

6) Hadith Detail
- Header: chapter name, narrator.
- Arabic text block (arabicBody, right aligned).
- Translation block (body).
- Reference row with source and number.
- Actions: Save, Share, Copy.
- Optional bottom sheet: language toggle (English/Urdu/Bangla).

Notes
- Use featured card for "Hadith of the day" on the top of the library view.
- Provide a "Recent" row for quick return.

-----------------------------------------------------------------------

## Screen 5: Islamic Calendar

Purpose: Monthly Hijri and Gregorian overview with highlights.

Layout order
1) Top App Bar
- Title: "Islamic Calendar".
- Right action: settings icon.

2) Month Header
- Month name + year.
- Left/right chevrons for navigation.
- Adjustment control: small chip "Adjust: 0d".

3) Calendar Grid
- 7-column grid with day cells.
- Day cell shows Gregorian day + Hijri date.
- Today highlight uses tealTint and teal border.
- Holidays highlight uses goldTint and goldStrong label.

4) Highlights List
- Card with list rows of upcoming dates.
- Each row: label, Hijri date, Gregorian date.

5) Footer Actions
- Buttons: "Set reminders" (secondary) and "Share month" (ghost).

Notes
- Allow 0, +1, -1, +2, -2 day adjustments.
- Keep day cells at minimum 44 height for readability.

-----------------------------------------------------------------------

## Screen 6: Zakat Calculator

Purpose: Guided zakat calculation with live summary and nisab info.

Layout order
1) Top App Bar
- Title: "Zakat Calculator".
- Right action: info icon.

2) Language Toggle
- Segmented control: English, Urdu, Bangla.

3) Rates Card
- Gold rate, silver rate, currency selector.
- Use small caption for "Updated today".

4) Input Sections
- Cards for Cash, Investments, Gold/Silver, Trade Goods, Liabilities.
- Each card: title + inputs.
- Gold/Silver card includes unit switch (grams/tola).

5) Summary Panel (sticky within scroll)
- Total assets, liabilities, net, nisab, due.
- Note: "Nisab used: silver" with status.
- Hawl checkbox.
- Actions: Reset (secondary) and Copy amount (primary).

Notes
- Keep numeric inputs in a clear vertical list for mobile.
- Use warning state if net < nisab.

-----------------------------------------------------------------------

## Content tokens mapping
- Primary buttons: color.teal + inkInverse.
- Secondary buttons: color.goldTint + ink.
- Next prayer highlight: color.goldTint background + color.goldStrong text.
- Focus ring: color.focusRing.

## Accessibility
- Minimum contrast: use ink on surface and teal on white.
- All icon buttons have aria labels.
- Provide large text support by letting cards expand vertically.
