# Pegboard hook generator

Make 3D-printable hooks, tool holders and shelves for IKEA Skådis and pegboard. Choose a shape and a board, set the
sizes with sliders, watch the 3D preview, and download the STL. Everything runs in the browser: the holders are written
in Swift with [Cadova](https://cadova.org) and compiled to WebAssembly, so there is no server and nothing is uploaded.

## Layout

| Path | What it is |
|---|---|
| `Web/index.html` | The page: shape picker, 3D preview with the board behind the holder, and the settings |
| `Web/apps.js` | The menu that links the generators (the same file is in each generator's repo) |
| `Sources/Pegboard/Board.swift` | The boards: Skådis and 1/4" and 1/8" pegboard |
| `Sources/Pegboard/Mount.swift` | The part every holder hangs by: plate, locking tab and anti-tip peg |
| `Sources/Pegboard/Holders.swift` | The shapes: hook, tool holder, shelf and the fit test |
| `Sources/Customizer` | One model per shape, with its settings, for the page |
| `Scripts/build-site.sh` | Builds the static site into `Site/` |
| `Scripts/finish-site.sh` | Adds our page to a built customizer (run by `build-site.sh` and the publish workflow) |
| `.github/workflows/publish.yml` | Builds, tests and publishes the site to GitHub Pages on every push to `main` |

## Adding a shape

1. Write it in `Sources/Pegboard/Holders.swift` as a `Holder` that starts with `mount.plate(width:)` and puts its
   item on the plate's front face, from `mount.front` outwards, between `mount.bottom` and `mount.top`, drawn as it
   hangs. The mount puts the tabs in every column the width covers. Hook, tool holder and shelf are examples.
2. Add a `Model` for it in `Sources/Customizer/main.swift`, with its settings as `@Parameter`s, and stand it up to
   print with `.standingUp()`.
3. Add it to the tests in `Tests/PegboardTests`: they hang every shape on a model of each board.

The page lists the models and builds their controls from their parameters, so it needs no change.

## Build and run

The holders are compiled to WebAssembly, which needs the Swift 6.4.0 toolchain from swift.org (the Swift that comes
with Xcode cannot do it). See the Cadova documentation, "Publishing a Web Customizer".

```
./Scripts/build-site.sh
python3 -m http.server --directory Site 8030
```

Then open http://localhost:8030. Serve it over HTTP: opening the file directly does not work.

## Test

```
swift test      # the holders, hung on a model of each board
npm install     # once, for the page tests
npm test        # the page in a simulated browser, wired to the real model
```

The page tests need the built site and are skipped without it.

## Printing and fitting

Holders print standing up, as they are in the file and as they hang, so a shelf or a hook's arm lies flat on the bed.
They hang by a tab in every column of holes they cover, centred on them, each with an anti-tip peg one hole below. On
Skådis the tabs overhang the back of the plate, so turn on supports, on the build plate only; pegboard pegs need none.

Print the **fit test** first: it is only the part that hangs on the board. Skådis tabs go in at the top of the slot
and drop; pegboard pegs go in tilted and swing down. If the fit is loose, lower the clearance; if the tab won't go in,
raise it. The Skådis sizes are the ones the community has measured, as IKEA publishes none.

## Licence

MIT, see `LICENSE`. The built site includes `licenses.html` with the licences of Cadova and what it is built from.
