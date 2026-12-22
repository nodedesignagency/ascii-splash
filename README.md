# ascii-splash

A welcome screen for an invented investing app: a horse galloping, drawn live as small photo-coloured tiles with a character in each. "Palfrey" is a placeholder name.

- `prototype/index.html`: the look and the gallop, running live. Serve the folder (`python3 -m http.server`) and open it.
- `previews/gallop.mp4`: a recording of it.
- `tools/horse/`: how the horse was made, run in order from that folder (needs numpy, scipy, opencv-python-headless, pillow). The source is Eadweard Muybridge's 1880s plate of Annie G. galloping (public domain): the jockey, saddle and backdrop are cut out, the light on the coat is kept, and each of the 15 poses is stored as coverage, light, black points and tail.

The SwiftUI app comes next.
