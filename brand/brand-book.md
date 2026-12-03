# Tinop brand book

Tinop is a small Windows app that reminds people to stand up and move. It lives by the clock in the tray, stays quiet while you work, and when it is time it takes the whole screen for a minute or two, then gets out of the way. The brand should feel the same: **calm, kind and a little playful, never nagging**.

Tagline: **Reminds you to stand up and move.** Use it under the name wherever the name stands alone (covers, GitHub, the setup, the website).
Signature line: **"Time ketch, Tinop!"** (time's up, in the playful pidgin of its maker). Use it **only as the break screen's headline**, so it stays special; not on GitHub, the setup or notes. Keep it exactly as written, with the capital T and the comma.

## The idea

The mark is a **T drawn as an arrow pointing up**: a chevron for the head, a dot, and a short stem. Read it as "stand up". Everything else follows from that: warm gold on deep navy, rounded shapes, and motion that rises (the mark hops: head, then dot, then stem).

## Logo

- Use `tinop-mark.svg` (Logos). The full-colour mark ALWAYS sits on its rounded navy tile (`tile-navy` to `tile-plum`); never place the gold gradient shapes straight onto a page.
- Keep clear space of a quarter of the tile's width on every side.
- Smallest size: 16px (the tray icon). At 32px and below use `tinop-mark-small.svg`: the same shapes on whole pixels, with wider gaps and no glow (the app draws this version itself at those sizes).
- Pick the version by what the medium can reproduce, best first:
  1. **Full colour** `tinop-mark.svg`: screens, the app, the web, anything printed in full colour.
  2. **Flat** `tinop-mark-flat.svg`: one navy and one gold (`gold-flat`), no gradients or glow. For print, stickers, embroidery and anywhere effects smear.
  3. **One colour** `tinop-mark-onecolour-navy/black/white.svg`: the tile in one ink with the shapes cut out, so the ground shows through. For single-ink print, stamps, watermarks.
  4. **Glyph** `tinop-glyph-gold/navy/black/white.svg`: the shapes alone, in one solid colour, with no tile. Only where a tile can't work (engraving, a small mark on a sleeve, a favicon on a navy page). Gold only on navy or dark grounds; never the gradient without the tile.
- **Lockups** (mark and name together): `tinop-lockup-horizontal-on-dark/on-light.svg` for headers and documents, `tinop-lockup-stacked-on-dark/on-light.svg` for covers and square spaces. The name is already turned into outlines, so no font is needed. Choose the file for the ground it sits on (`on-light`: dark name; `on-dark`: light name). Don't rebuild a lockup by typing the name next to the mark.
- All these files are made by `brand\make-logos.ps1` from one set of shapes; change the shapes there and run it again, so every version stays the same.
- The tile's corner is `radius-tile` at 64px, a quarter of the side: scale the radius with the tile.
- Do not recolour, outline, rotate, stretch, add shadows, or put the mark on a photo.
- Three states, and only these: **on** (gold, `gold-sun` to `gold-amber`), **break soon** (`signal-coral` to `signal-red`, when the next break is under 5 minutes away), **paused** (`paused-light` to `paused-dark`, when Tinop is off or outside active hours). The tile stays navy in every state.
- Lockup: the tile, then the word **Tinop** in Poppins SemiBold, cap height about half the tile, gap of a quarter tile. Write it "Tinop": capital T, never "TINOP" or "tinop".
- For app stores and installers use `tinop-mark-256.png` (or `tinop-mark-512.png` / `tinop-mark-1024.png` where a store asks for more).

## Colour

- **Dark is home.** The app is dark: grounds are `surface-0` (screens) and `surface-1` (panels), text is `ink`, secondary text `ink-soft`, hints and captions `ink-muted`. The light theme exists for documents, the website and GitHub; keep the same roles.
- **Gold belongs to the mark.** Use `gold-sun` and `gold-amber` for the logo, brand blocks and focus rings, not for buttons, text or charts. Data uses `amber-deep`.
- **One action colour.** `action` (green) marks the single main thing to do: "Stand up now", "Keep going". Text on it is always `on-action` (dark, 8.3:1); never white (2.2:1). The app does this from 1.0.1.
- **Break accents rotate** (a deliberate choice: fresh breaks are harder to tune out). Each break picks one of `break-green`, `break-blue`, `break-amber`, `break-purple`, `break-pink`, `break-cyan` for its kicker, ring and glow, so breaks don't blur together. Only on `surface-0` dark. Never use them elsewhere.
- **Warnings say it in words.** `signal-text` for warnings, always with words ("Break waiting - your mic or camera is in use"). Colour is never the only signal; a status needs a word.
- Contrast: body text at least 4.5:1 on its ground in both themes; every text token's note says which grounds it is for. Focus rings: `gold-sun` on dark grounds, `tile-navy` on light, 2px, solid.

## Type

- One family: **Poppins**. Tinop carries its own copy (the `fonts` folder, under the SIL Open Font Licence) and loads it for itself, so it looks the same on every PC without installing anything; Segoe UI is only the fallback. On the web, load Poppins from Google Fonts. Weights: 400 for reading, **600 (SemiBold) for anything bold**: it is softer than 700 and is what Tinop uses everywhere.
- Break screen: `clock` for the countdown, `title` for the headline, `activity` for what to do, `kicker` for the small label above, `status` for lines under the ring.
- Panels: `panel-title`, `stat` for big numbers, `note-title`, `body`, `caption`, `small`.
- Sentence case for everything except the `kicker`, which is small capitals with 0.08em tracking ("STAND-UP BREAK", "LONGER BREAK - 10 MIN", "HEALTH TIP").
- Numbers: digits, a colon for time ("1:42", "Stand-up in 0:42"), "min" for minutes ("Next stand-up in 13 min"), tabular figures where they count down.

## Shape, space and depth

- Rounded, never sharp: panels `radius-window`, buttons `radius-button`, tiles and tip boxes `radius-tile`, chart bars `radius-bar` on the top only, pills `radius-pill`.
- Flat: no drop shadows on panels or buttons. Depth comes from surface steps (`surface-0` under `surface-1` under `surface-2`) and from glow, which belongs only to the mark and the break ring.
- Spacing steps: `space-1` to `space-8`. Panels pad `space-5`; the corner note pads `space-4` and sits `space-4` from the screen edge, bottom-right, above the taskbar.
- Panels are about 380px wide. The break screen centres everything in one column.

## Motion

- Ease out (cubic). Things arrive quickly and settle: panels slide up 40px and fade in over 340ms; the break screen fades in over 450ms.
- The mark **hops** when it arrives: head, then dot, then stem, 6px up and back, staggered by about 90-160ms. On the break screen it repeats every 4.5s.
- Breathing: the glow behind the ring grows for 4 seconds and shrinks for 4 ("BREATHE IN", "BREATHE OUT").
- Celebrate once: confetti and a drawn check when a break is done, nothing more.
- Motion that never stops must stop when its window closes. Keep everything still for people who ask for reduced motion.

## Illustration

- The Tinop figure is the brand's only illustration (`illustration\tinop-figure-<pose>-on-dark/on-light.svg`): someone doing one of the moves a break asks for. Its head is the gold dot from the mark. It is for brand material only; the app itself doesn't show it.
- Round strokes of one width, a solid round head; no faces, hands, clothes or outlines, so anyone can be the figure.
- Every pose is a real move from a break: stand, reach, march, squat, open, balance, look, lunge. Show what the words say.
- On dark: `ink` body, `gold-flat` head. On light: dark `ink` body, `gold-amber` head. A soft glow underfoot in the head's colour.
- No photography in brand material: the figure does that job.

## Pattern and brand block

- The **pattern** is the head of the mark (the chevron) repeated in offset rows that climb (`pattern\tinop-pattern-tile-gold/navy/white.svg`, seamless 64 px tiles). Gold at 16% on navy, navy at 8% on light. Repeat the tile and scale it as a whole; don't recolour, strengthen or rotate it, and never put it inside the logo's tile.
- The **brand block** is the tile's gradient (`tile-navy` top right to `tile-plum` bottom left) with the warm `gold-amber` glow rising from below, usually with the pattern faded away where words sit. It is the ground for covers, banners, posts and the front of the business card.

## Applications

Ready-made files, all built from the pages in `templates` by `make-identity.ps1`:

- **Social:** profile pictures (`tinop-avatar-dark/light.png`, survive a circle crop), banners for X, LinkedIn and YouTube (everything inside the area each site never crops), the GitHub link preview, posts (1080 x 1080) and stories (1080 x 1920). A post is a kicker, a short title, one line of detail and a figure doing the move.
- **Web:** `favicon.ico`, `favicon.svg`, `apple-touch-icon.png`, `icon-192/512.png`, a maskable icon, `site.webmanifest` and `head.html` with the lines to paste.
- **Store:** Microsoft Store box art (1:1), poster art (2:3) and hero art (16:9, no words or logo), plus a 300 px logo.
- **Print:** business card (85 x 55 mm, PDF with 3 mm bleed), A4 letterhead and an A4 sticker sheet with cut lines. Print from the PDFs; ask the printer for a proof.
- **Email:** `tinop-email-signature.html`: open it, copy the signature, paste it into your email program.
- To change the words (a name, a post, the letterhead text), edit the page in `templates` and run `make-identity.ps1` again.

The whole system is collected in **`tinop-brand-guidelines.pdf`**, the document to hand to anyone making something for Tinop. Why Tinop exists, who it is for and how it describes itself are in `strategy.md`.

## Iconography

- There is no icon set. The mark carries identity; words carry meaning. Use plain text buttons ("Snooze 5 min (2 left)", "Skip this break").
- The only glyph is the close cross (U+2715) on flyouts.
- No emoji in the product.

## Components

Button, Corner note, Heads-up, Break screen, Your week and the logo states have guidelines and live previews in the online design system (link in README.md).
