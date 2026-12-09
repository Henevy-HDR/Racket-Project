# Instrument-Based Interactive Flight Simulator

**Programming Fundamentals 1; Fall 2026; Università della Svizzera italiana**

**Group members:** Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

An interactive fullscreen flight simulator developed in Racket using the teaching languages and Sludges. Select an aircraft and two geographic route endpoints, take off, navigate using cockpit instruments, and land at the destination. The project combines a simplified aerodynamic model, event-driven programming, geographic mapping and animated cockpit graphics.

## Getting started

1. Install the full desktop distribution of Racket 9.3, including DrRacket.
2. If Sludges is not installed, run `raco pkg install --auto sludges` with the corresponding Racket installation.
3. Keep `source/` and `resources/` together in the project directory and open `source/launcher.rkt` in DrRacket. The source files already specify their teaching-language levels.
4. In **Language → Choose Language… → Show Details**, under *Output Syntax*, untick **Enable tracing**.
5. Press **Run**.

Alternatively, from the project root in a desktop session:

```sh
racket source/launcher.rkt
```

An internet connection is needed for live map imagery, but the flight physics does not depend on network access.

## Implemented features

- Nine selectable aircraft: B-2 Spirit, Boeing 737, Spitfire, Cessna 172, Quicksilver MX, Piper Cub, SR-71 Blackbird, Bell X-2 and a fictional experimental test aircraft. All use the same physics engine with different airframe parameters.
- Independent departure and arrival map panels, with geographic point selection, panning and zooming. The cockpit displays the aircraft's geographic position and heading on a map with altitude-dependent zoom.
- Ground roll, takeoff, pitch and bank controls, throttle adjustment, climbing, descending, turning, stall effects and touchdown.
- Cockpit instruments for airspeed, altitude, vertical speed, heading, pitch, bank and throttle. The physics operates in metres and seconds; instrument readings use aviation units where appropriate.
- Animated aircraft selection menu, clouds, randomized clear or rainy weather, windshield wipers, crash animation and sound, and a successful-arrival celebration with fireworks and music.
- One native fullscreen `big-bang` event loop coordinating the launcher menu, live flight, crash and completion scenes.

### Controls

| Input | Menu | Flight |
| --- | --- | --- |
| Arrow keys | Pan the active map | Adjust pitch and bank |
| C | Switch the active map | — |
| + / − | Zoom the active map | — |
| Mouse click | Select a geographic endpoint | — |
| 1–9 | Select aircraft and begin flight | — |
| W / S | — | Increase / decrease throttle |
| Space | — | Reset pitch and bank |
| V | — | Toggle windshield wiper |
| Esc | Quit | Return to menu |

### Landing and route completion

The simulation uses a flat ground plane at altitude zero. A safe touchdown requires vertical speed between −5 and 0 m/s, pitch between −10° and +15°, and bank within ±15°. A safe touchdown within 500 metres of the selected destination completes the route. A safe landing elsewhere returns the aircraft to ground roll; an unsafe landing triggers the crash scene. Flying over the destination alone does not complete the route.

## Project architecture

| Source module | Responsibility |
| --- | --- |
| `launcher.rkt` | Entry point: the fullscreen `big-bang` declaration |
| `simulator.rkt` | `SimulatorWorld` type and the tick, draw, resize and menu-key handlers |
| `launcher-menu.rkt` | Aircraft selection, independent route maps and menu animation |
| `model.rkt` | Aircraft, airframe and geographic data definitions |
| `physics.rkt` | Aerodynamic forces, numerical integration and ground/airborne motion |
| `controls.rkt` | Keyboard input and aircraft control updates |
| `main.rkt` | Flight state, map requests, touchdown and end-scene transitions |
| `mapping.rkt`, `map-point-picker.rkt` | Geographic conversion, map imagery, route selection and arrival distance |
| `render.rkt`, `cockpit-instruments.rkt` | Cockpit and instrument rendering |
| `cloud-animations.rkt`, `windshield-rain.rkt`, `terrain.rkt` | Windshield scenery and weather |
| `crash.rkt`, `completion.rkt`, audio modules | End-scene animations and sound |
| `test.rkt` | Centralized executable examples and regression tests |

The world is represented by `SimulatorWorld`, which is either a `Menu` or a `FlightScene`. A flight scene can be a live `FlightView`, a `Crash` or a `Completion`. Tick and input handlers return successor states, while drawing handlers return images. Physics uses a fixed timestep of 1/30 second; map downloads execute in background promises and publish successful results through boxes, avoiding a blocking `force` in the GUI loop.

## Changes since the milestone

The milestone prototype began in the air and connected basic keyboard input and cockpit instruments to the physics engine. It also included an independent map prototype. Since then, the project has gained the aircraft selection menu, integrated route selection and cockpit navigation, ground and airborne movement, safe touchdown and destination validation, weather, and dedicated crash and completion scenes.

The original mapping and point-picker implementations by Edoardo Fiorini were restored to preserve the original contribution. The mapping tests and fixtures were relocated to `test.rkt`; the longitude calculation was corrected for latitude, the distance function's return signature was corrected, and an existing map-picker accessor was exported for integration. The launcher adapts to the original picker interface rather than replacing its navigation algorithms.

Menu map downloads were revised to follow the cockpit's asynchronous request pattern: each panel's tile is fetched in a background promise, so the menu never blocks. A failed menu download is caught and yields `#false`, which leaves that panel empty. The project also received a design-recipe review: missing top-level function signatures, purpose statements, representative data examples, documentation of state changes and termination arguments, and additional regression tests were added while preserving existing function bodies.

Final clean-up: identifiers and file names were converted to Racket's kebab-case convention (for example `add_marker_to_map` → `add-marker-to-map`, `map_point_picker.rkt` → `map-point-picker.rkt`), a misplaced signature in `mapping.rkt` was moved next to its function, and leftover debug output was removed from `test.rkt`. The `big-bang` handlers moved from `launcher.rkt` into `simulator.rkt` so they can be tested without opening the window, and tests were added for every top-level function that had none, except the audio functions and `download-map`, whose only job is a side effect (sound or a network request).

## Changes from the proposal and limitations

- **World state.** The proposed `WorldState` and `FlightStatus` (`"flying"` / `"crashed"`) became the `Menu` and `FlightScene` data types. A `FlightScene` is a live `FlightView`, a `Crash` or a `Completion`; the crash and completion structs carry their own animation data, which plain status strings could not.
- **Instruments.** The proposed `Instrument` / `InstrumentType` structs were not needed: the cockpit has a fixed layout, so each instrument is drawn by its own rendering function and placed at a fixed position by `compose-cockpit-over` in `cockpit-instruments.rkt`.
- **Language level.** The proposal named ISL+. Most files use ASL because the background map downloads need `begin`, boxes and `set-box!`; `physics.rkt` and `render.rkt` stay in ISL+.
- **Libraries.** `map-widget` was not used. Map tiles are fetched directly from OpenStreetMap with `bitmap/url`, as the proposal's "if time allows" plan described, which keeps the Web Mercator projection in our own code.
- **Mouse input.** The mouse selects route endpoints on the maps instead of dragging cockpit controls; all flight controls use the keyboard.
- **Heading.** Heading is not set directly: it changes by banking, as in a real aircraft.
- **Destination.** Destinations are picked by clicking a map; typing coordinates is not supported. The cockpit map shows a single tile around the aircraft, so the destination is not drawn on it.
- **Takeoff and landing.** Proposed as optional; implemented, including ground roll and safe-touchdown checks.
- **Not implemented.** Pause/resume, terrain collision, terrain-proximity warnings and the "stall" / "terrain" audio warnings. They were deprioritized in favour of the core takeoff, navigation and landing sequence. Audio is used for the crash and arrival scenes instead.
- **3D scenery.** Geographic 3D scenery was explored during development but left out of the submission to keep it simpler and more predictable. `terrain.rkt` keeps the same interface as a no-op, so the rest of the code does not depend on it.

The flight model assumes constant air density and simplified aerodynamic coefficients. Geographic displacement is a local approximation suited to short routes, and touchdown is evaluated against a flat ground plane rather than actual airport elevations or runway geometry. A failed map request may leave its panel blank; there is no guarantee of automatic retry. The fictional test aircraft is intended for numerical stress testing, not realistic flight. This is an educational simulator, not certified flight-training or navigation software.

### Testing and Validation

The final implementation successfully compiles under DrRacket 9.3 using Advanced Student Language (ASL) and Sludges. All 577 automated tests in `source/test.rkt` pass (`raco test source/test.rkt`).

The test suite covers aircraft physics, flight controls, navigation, geographical calculations, cockpit instruments, weather effects, animations, world-state transitions and asynchronous map downloads. 

Due to the length and complexity of the code, the tests are centralized in `source/test.rkt` to improve the readability and maintainability of the individual source files. By separating testing from implementation, each module remains concise and focused on its intended functionality, while providing a single entry point for executing and validating the entire test suite. The only exceptions are `windshield-rain.rkt` and `map-point-picker.rkt`, which keep a few examples next to the functions they illustrate; these run when the module itself is run.

Live network tests remain optional to ensure reproducible offline testing.

## Documentation

- [User guide](docs/Felix_Lorenzo_PF1_User.md): installation, controls and flight operation.
- [Developer guide](docs/Felix_Lorenzo_PF1_Developer.md): source files, main functions and libraries.
- [Shakespear.md](Shakespear.md): detailed internal developer reference and source-module responsibilities.
- [bigbang.md](docs/bigbang.md): supplemental explanation of the event loop, state transitions, timing, rendering and asynchronous requests.

The extended internal references supplement, rather than replace, the separate PF1 developer guide (maximum 1,000 words).

## Attribution

Map imagery: © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

## AI Assistance Declaration

In accordance with the Programming Fundamentals 1 project guidelines, we declare the use of artificial intelligence tools during the development, testing and documentation of this project. The following sections describe their use by each group member.

### Lorenzo Felix

**Tools used:** OpenAI ChatGPT and OpenAI Codex.

- Learning and understanding advanced Racket concepts, regarding asynchronous programming, promises, threads and mutable boxes.
- Understanding Git, version control, branching, merging and collaborative development to resolve git problems. 
- Reviewing Euler and fluid dynamics mathematical models, debugging code and understanding implementation errors.
- Improving technical documentation.
- Generating aircraft silhouettes and removing the background from the project logo.


### Edoardo Fiorini

**Tools used:** Anthropic Claude Pro and OpenAI ChatGPT.

AI assistance was used in the development of `mapping.rkt` and `map-point-picker.rkt` for the following purposes:

- Automating repetitive tasks, such as writing multiple test statements for already specified values.
- Independently performing mathematical calculations for test expectations using the formulas developed by Edoardo.
- Investigating issues affecting five groups of tests during the later stages of development.
- Providing guidance on the implementation of mathematical mapping models, using the existing source code as context.
- Investigating the zooming bug affecting the geographical coordinates of the map centre.
- Debugging functions in `map-point-picker.rkt` and determining whether problems originated in the point picker or `launcher-menu.rkt`.
- Collecting and relocating tests into `test.rkt`.

### Leonida Ilijoska

**Tools used:** OpenAI ChatGPT.

ChatGPT was used while developing `cockpit-instruments.rkt`, `cloud-animations.rkt` and `windshield-rain.rkt`. Its assistance included:

- Exploring suitable Racket image functions for the cockpit graphics.
- Generating simple draft code for the cloud and rain animations.
- Exploring suitable functions for the animations and understanding how animation is made in Racket.
- Helping identify errors and understand why parts of the animations behaved unexpectedly.
- Reviewing tests for `cloud-animations.rkt` and `windshield-rain.rkt`.
- Polishing documentation.
- Providing step-by-step guidance for Git operations, including staging selected changes, handling merge conflicts and pushing commits.


### Responsibility and verification

Each group member is responsible for reviewing, understanding and validating the implementation associated with their contributions, including AI-assisted code, mathematical calculations, tests and documentation. AI assistance does not replace the responsibility of the group members for the correctness of the submitted project.
