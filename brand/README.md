# Tinop brand kit

Everything needed to show Tinop the way it is meant to look and sound. The live version, with previews of every component, is the Tinop design system on claude.ai: https://claude.ai/artifact/9y3aB97PLcYKidZcbuR64h (private until shared from its Share menu).

**Name:** Tinop (capital T; never TINOP or tinop)
**Tagline:** Reminds you to stand up and move.
**Signature line:** "Time ketch, Tinop!" - only as the break screen's headline.

## What's here

| File | What it's for |
| --- | --- |
| `brand-book.md` | The rules: the idea behind the mark, logo use, colour roles, type, shape, motion, iconography. Start here. |
| `voice.md` | How Tinop talks, with real lines from the app. |
| `tokens.json` | Every colour (dark and light), text style, spacing step and corner radius, each with a note on where it goes. |
| `palette.css` | The same colours and sizes as CSS variables (`--tn-ink`, `--tn-surface-0`...), with Poppins, for web pages. Dark by default, light when the viewer prefers light. |
| `logo/tinop-mark.svg` | The mark on its navy tile - use this one anywhere you can use SVG. |
| `logo/tinop-mark-break-soon.svg`, `logo/tinop-mark-paused.svg` | The two tray states. Only for showing how the app behaves. |
| `logo/tinop-mark-16.png` ... `logo/tinop-mark-1024.png` | The mark as pictures, from 16 to 1024 pixels, drawn by Tinop's own logo code. |
| `logo/tinop.ico` | The Windows icon (all sizes in one file). |
| `social/tinop-social-preview.png` | 1280 x 640: the picture shown when the GitHub link is shared (GitHub: Settings > Social preview). |
| `../fonts/` | Poppins Regular and SemiBold, the brand font, with its licence (SIL Open Font License 1.1). Tinop uses this copy itself. |

## The essentials

- The mark always sits on its rounded navy tile. Keep a quarter of the tile clear around it; smallest size 16 px.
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
