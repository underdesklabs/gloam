# Art direction

Independent of the Underdesk Labs studio brand (ink + Inter + terracotta). This product is warm, tactile and native-feeling.

## Look summary
| Axis | Choice |
|---|---|
| Metaphor | Dusk dial: one crescent cradling a small sun. Day and night are one state, and the app keeps it "on". |
| Palette | Pine #0F4C48 base, Moon cream #F6EAD2, Sun coral #F2603A |
| Display / body font | SF Pro (system) / SF Mono for times and numbers. No bundled fonts. |
| Shape rule | Continuous squircle, round caps, circles only inside glyphs; flat fills, one soft gradient on the icon body |
| Motion family | System springs (ease-in-out, 0.2 s), no overshoot |

## Pillars
1. Native first: looks like it shipped with macOS; follows light/dark and the system accent for controls.
2. One idea, two states: sun = kept awake, moon = normal sleep. Never rely on colour alone; the shapes differ.
Tie-breaker: legibility at menu bar size (18 pt, template image) wins.

## Palette tokens
| Token | Light | Dark | Use |
|---|---|---|---|
| bg | #F3F6F5 | #10201F | page / window background |
| surface | #FFFFFF | #172B29 | cards, popover |
| text | #14201F | #F2EBDC | body text |
| text-muted | #5B6B68 | #9DB0AB | secondary text (4.5:1+ on bg) |
| line | #D4DDD9 | #27403D | hairlines, 1 px |
| pine (brand) | #0F4C48 | #4FB3A8 | headings accents, links, icon body |
| sun (accent) | #D9481F | #FF7A52 | the "on" state, primary button, focus |
| moon | #F6EAD2 | #F6EAD2 | moon glyph, highlights on pine |
Rule: sun is the only warm accent and always means "awake / on". Pine carries "off / calm". Nothing else is coloured.

## Typography
SF Pro Text/Display for everything (`-apple-system, "SF Pro Text", system-ui`), SF Mono (`ui-monospace`) for schedule times. Web falls back to system-ui; no web fonts. Weights 400/500/600 only. Body 16+ px on web, 13 pt in the app.

## Icon construction (Resources/AppIcon.svg)
- 1024 canvas, superellipse body 824 px (margin 100), vertical gradient #17655F to #0B3A38, 3 px inner top highlight, soft shadow (blur 14, y +12, 32 %).
- Moon: disc R262 minus a bite circle R222; sun: disc r122 with radial gradient #FF9A5C to #F0572F, sitting inside the bite. Group is optically centred (bbox centre within 4 px of 512).
- No text, no laptop, eye, cup, bolt or ZZZ. Two shapes only.
- Small sizes (16, 32, 64 px) use a variant: body 904 px, no shadow, glyph 12 % larger, so the crescent keeps a 2 px stroke at 16 px. Regenerate through the same geometry; do not hand-tweak PNGs.
- Menu bar glyphs (template, monochrome, drawn separately from the app icon): sun = disc + 8 short rays; moon = the same crescent. Stroke 1.5 pt at 18 pt, round caps.

## Website page (`gloam.underdesklabs.com`, Astro)
- One calm page using the Dusk dial tokens with Apple-style Liquid Glass surfaces (pure CSS ambient aura, floating glass nav, translucent cards with specular rims; no JS/WebGL/web fonts). Follows `prefers-color-scheme`: cool mist `#F3F6F5` in light mode, deep pine `#10201F` in dark mode.
- Hero: floating icon with soft shadow, version badge, SF Pro headline, promise line, direct DMG download button (sun-coloured), `View source` glass button, optional `Buy me a coffee` slot (`GLOAM_COFFEE_URL` in `website/src/products/gloam/config.ts`).
- Below: unified glass showcase stage (menu bar moon/sun pills + real rendered popover in light/dark), bento highlights, three mode cards, split how-it-works & safety panel, unified requirements strip, FAQ accordion, and bottom support/source strip.
- No stock imagery, no external fonts, no trackers. It stays distinct from `underdesklabs.com` (pine + sun coral instead of ink + terracotta).

## Changelog
- 2026-11-29: first direction (pine, cream moon, coral sun). Rejected: amber on dark blue (competitor), dark ink minimal (studio brand).
- 2026-12-30: refined light-mode background from warm cream `#F7F3EA` / `#DDD5C4` to cool mist `#F3F6F5` / `#D4DDD9` to match Apple-style Liquid Glass surfaces on the website (dark mode stays `#10201F`).
