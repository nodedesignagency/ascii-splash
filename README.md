# ascii-splash

A SwiftUI onboarding for an invented investing app (iOS 17+, iPhone, no dependencies), told by five horses drawn in small photo-coloured tiles with a character in each. Foal is a made-up name, with no trademark check behind it.

1. **Let it run.** The pack.
2. **Pick your pace.** Steady, Balanced and Bold are three of the horses. The one you pick grows and takes the front.
3. **How much a month?** Your horse grows with the amount, $5 to $500.
4. **For how long?** Closer still, year posts going by. At 5 years the pack is in sight; the longer you give it, the further they drop behind.
5. **The chart.** Your horse turns into what your own answers add up to. Hold the button and it fills with embers, the chart with it.
6. **Day one.** The chart bursts and lands as a tiny pony: what you start with today. The big horse it could become runs behind it in dots.

There's no finish line, no winner and no numbers on the horses, on purpose: a race to bet on is the wrong idea for an investing app.

## Run it

```bash
./scripts/run.sh                      # the booted simulator, or the newest iPhone
FOAL_OPEN=years ./scripts/run.sh   # opens on a page: pace, amount, years, chart or dayOne
```

- Drag a finger over the horses and they make room.
- Drag along the chart to read any year.
- Tap a horse on the second page to pick it.
- Take either slider to its very end: embers catch from the handle back, the horse throws sparks and runs harder.
- Open Foal on the last page brings the pack back in, so a recording can loop.

## Where things are

| Path | What |
| --- | --- |
| `Foal/Engine/` | The animation as a function of time, in plain Swift: the answers (`Plan`), where each horse goes on each page (`TileEngine.target`), the tiles' colours, the turn into the chart, the sums. No SwiftUI, so it runs on Linux. |
| `Foal/Onboarding/` | The pages, the slider, and the view that draws the tiles. |
| `design/` | The coin beside the name, and the foal money box on the app icon, at full size. Made with Magnific for this project; the app's copies are cut from them. |
| `Foal/Resources/` | `horse.bin` (the 15 poses), Geist and Geist Mono (Open Font License). |
| `tools/engine/` | `run.sh` checks the engine and records a run; `render.js` draws it as pictures. |
| `tools/horse/` | How the horse was made from Muybridge's plate of Annie G. (public domain). Run the scripts in order from that folder. |
| `prototype/` | The first browser version of the look. |
| `previews/onboarding.mp4` | The engine's own output, with the screen's words drawn round it in a browser. |

The chart's numbers are worked out in `Compounding`: 4%, 6% or 8% a year by pace, round numbers for the drawing, compounded monthly, paid in at the end of each month.
