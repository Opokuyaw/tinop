# Tinop brand kit

Everything needed to show Tinop the way it is meant to look and sound. The live version, with previews of every component, is the Tinop design system on claude.ai: https://claude.ai/artifact/9y3aB97PLcYKidZcbuR64h (private until shared from its Share menu).

**Name:** Tinop (capital T; never TINOP or tinop)
**Tagline:** Reminds you to stand up and move.
**Signature line:** "Time ketch, Tinop!" - only as the break screen's headline.

## What's here

| File | What it's for |
| --- | --- |
| `tinop-brand-guidelines.pdf` | The whole identity in one 20-page document: platform, logo, colour, type, voice, illustration, pattern and examples in use. Hand this to anyone making something for Tinop. |
| `strategy.md` | The brand platform: purpose, promise, audience, positioning, personality, values, key messages and ready-made descriptions. |
| `brand-book.md` | The rules: the idea behind the mark, logo use, colour roles, type, shape, motion, illustration, pattern, applications. |
| `voice.md` | How Tinop talks, with real lines from the app. |
| `tokens.json` | Every colour (dark and light), text style, spacing step and corner radius, each with a note on where it goes. |
| `palette.css` | The same colours and sizes as CSS variables (`--tn-ink`, `--tn-surface-0`...), with Poppins, for web pages. Dark by default, light when the viewer prefers light. |
| `logo/tinop-mark.svg` | The mark on its navy tile - use this one anywhere you can use SVG. |
| `logo/tinop-mark-break-soon.svg`, `logo/tinop-mark-paused.svg` | The two tray states. Only for showing how the app behaves. |
| `logo/tinop-mark-16.png` ... `logo/tinop-mark-1024.png` | The mark as pictures, from 16 to 1024 pixels. 16, 24 and 32 use the small-size version. |
| `logo/tinop-mark-small.svg` | The mark for 32 px and smaller: the shapes on whole pixels, wider gaps, no glow. |
| `logo/tinop-mark-flat.svg` | One navy, one gold, no gradients or glow: for print, stickers and embroidery. |
| `logo/tinop-mark-onecolour-navy/black/white.svg` | The tile in one colour with the shapes cut out: single-ink print, stamps, watermarks. |
| `logo/tinop-glyph-gold/navy/black/white.svg` | The shapes alone in one colour, no tile: only where a tile can't work. |
| `logo/tinop-lockup-horizontal-*.svg`, `logo/tinop-lockup-stacked-*.svg` | The mark with the name (outlined, so no font needed), for dark and light grounds. PNGs beside them. |
| `logo/*-512.png` | Every flat, one-colour and glyph version as a 512 px picture with a transparent background. |
| `logo/tinop.ico` | The Windows icon (all sizes in one file). |
| `make-logos.ps1` | Makes the flat, one-colour, glyph, small and lockup files from one set of shapes (drawn to PNG by Edge). Run it after any change to the shapes. |
| `illustration/` | The Tinop figure doing eight moves from the breaks, for dark and light grounds (SVG). For brand material; the app doesn't show it. |
| `pattern/` | The rising-chevron pattern: seamless tiles in gold, navy and white, and previews. |
| `social/` | Profile pictures, banners (X, LinkedIn, YouTube), posts, stories, and `tinop-social-preview.png`, the 1280 x 640 picture shown when the GitHub link is shared (GitHub: Settings > Social preview). |
| `web/` | Favicons, home-screen icons, `site.webmanifest`, and `head.html` with the lines to paste into a web page. |
| `store/` | Microsoft Store box, poster and hero art, and a 300 px logo. Check the sizes Partner Center asks for when you submit. |
| `print/` | Business card (85 x 55 mm, 3 mm bleed), A4 letterhead and A4 stickers as PDFs for the printer, with preview pictures. |
| `email/` | The email signature: open the HTML file, copy the signature, paste it into your email program. Its logo loads from GitHub, so it appears once the brand folder is pushed. |
| `templates/` | The editable pages behind every picture and PDF above (words, names, post text). Change one, then run `make-identity.ps1`. |
| `make-identity.ps1` | Builds the illustration, pattern, social, web, store, print and email files and the guidelines PDF from the templates (drawn by Edge). Run it after `make-logos.ps1` or after editing a template. |
| `../fonts/` | Poppins Regular and SemiBold, the brand font, with its licence (SIL Open Font License 1.1). Tinop uses this copy itself. |

## The essentials

- The full-colour mark always sits on its rounded navy tile (one-colour versions follow the brand book). Keep a quarter of the tile clear around it; smallest size 16 px.
- Gold (`gold-sun`, `gold-amber`) belongs to the mark. The one action colour is green (`action`), always with dark text (`on-action`), never white.
- Dark is home: `surface-0` grounds, `surface-1` panels, `ink` text, `ink-muted` hints.
- Poppins, 400 for reading and 600 (SemiBold) for anything bold. Sentence case.
- Calm, kind, specific; no emoji; one playful touch per screen at most.

## Decisions on record (27 November 2026)

1. Text on green buttons is dark (`on-action`, 8.3:1), not white (2.2:1). Done in the app from 1.0.1.
2. Tinop carries its own Poppins and loads it for itself, so it looks the same on every PC without installing anything.
3. The tagline stays "Reminds you to stand up and move."
4. Break screens keep rotating between six accent colours, so breaks don't blur together.
5. "Time ketch, Tinop!" is used only on the break screen.
