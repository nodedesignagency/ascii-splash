# ascii-splash

A SwiftUI welcome screen for an invented investing app (iOS 17+, iPhone, no dependencies). Two horses gallop in small photo-coloured tiles with a character in each. "Get started" turns them into what $200 a month becomes over 20 years: the grey horse is what you put in, the bay is what it grew. "Palfrey" is a placeholder name.

## Run it

```bash
./scripts/run.sh                      # the booted simulator, or the newest iPhone
PALFREY_OPEN=chart ./scripts/run.sh   # taps Get started by itself
```

- Drag a finger over the horses and they make room.
- Drag along the chart to read any year.
- Back, or the button under the chart, brings the horses back in, so a recording can loop.

## Where things are

| Path | What |
| --- | --- |
| `Palfrey/Engine/` | The animation as a function of time, in plain Swift: the horse's poses, the tiles' colours, the turn into the chart, the sums. No SwiftUI, so it runs on Linux. |
| `Palfrey/Welcome/` | The screen, and the page that draws the tiles. |
| `Palfrey/Resources/` | `horse.bin` (the 15 poses), Geist and Geist Mono (Open Font License). |
| `tools/engine/` | `run.sh` checks the engine and records a run; `render.js` draws it as pictures. |
| `tools/horse/` | How the horse was made from Muybridge's plate of Annie G. (public domain). Run the scripts in order from that folder. |
| `prototype/` | The first browser version of the look. |
| `previews/welcome.mp4` | The engine's own output, with the screen's words drawn round it in a browser. |

The chart's numbers are worked out in `Compounding`: 7% a year, compounded monthly, paid in at the end of each month.
