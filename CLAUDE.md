# ascii-splash: working notes

Read README.md first. This is a social-media piece to win clients, so how it looks is the point.

- **The look is the user's reference:** tiles about 2:3 with a hairline white gap, each filled with the photo's colour, a paler character on it (`#` on pale, `$ X % 8` on mid, `t ; :` on dark, `@` on black), a few odd-coloured tiles, loose `o` and `'` at the edges, square-dot shadows, scattered dashes, a white woven page, thin type. A first version made only of digits in different weights was wrong.
- Everything snaps to the grid. Never draw a tile between cells.
- The view holds the page and the answers; the engine is told them every frame and moves the horses there. Pages are one continuous shot: never cut or reset the horses between them.
- Orange (the embers) means one thing: a slider at its very end, the chart that answer leads to, and the held button with what it sets off. Nothing else is hot.
- Nothing made of tiles stands still: sliders and the chart change slowly at rest, faster where they burn (the user: static "feels off").
- The main button sits at the foot of every page and never moves between them. Progress is one thin line (the user disliked a row of tiles).
- Small dots mean "not yet": years past the finger, the slider's rest, the big horse behind the pony on day one.
- No betting: no finish line, winner or numbers on horses.
- The app is Foal (it was Palfrey until 22 December). In the app the logo is a small gold coin with a slot, the height of the word: no horse there, the pages have enough (the user). The 3D toy foal is the app icon only.
- Closing words say something of the user's own (dates, amounts), not centred generic lines (the user on the first Day one).
- No Magnific without asking the user first. Mobbin is fine.
- There is no Xcode in a cloud session. Before pushing: `swiftc -frontend -parse Foal/*/*.swift`, `python3 scripts/check-names.py`, `tools/engine/run.sh`, then look at `tools/engine/render.js`'s pictures. Say plainly what hasn't been compiled.
- The words and their timing are written twice, in `OnboardingView.swift` and `tools/engine/render.html`. Change both.
- End every reply that changes the app with the command that pulls and runs it.
