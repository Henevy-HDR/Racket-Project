# Instrument-Based Interactive Flight Simulator

**Programming Fundamentals 1; Fall 2026; Università della Svizzera italiana**

**Group members:** Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

**Main branch — standard 2D windshield**

An interactive fullscreen flight simulator developed in Racket using the teaching languages and Sludges. Select an aircraft and two geographic route endpoints, take off, navigate using cockpit instruments, and land at the destination. The project combines a simplified aerodynamic model, event-driven programming, geographic mapping and animated cockpit graphics.

## Getting started

1. Install the full desktop distribution of Racket 9.3, including DrRacket.
2. If Sludges is not installed, run `raco pkg install --auto sludges` with the corresponding Racket installation.
3. Keep `source/` and `resources/` together in the project directory. Open `source/launcher.rkt` in DrRacket and press **Run**. The source files already specify their teaching-language levels.
4. Select Language -> Choose Language, and underneath `output syntax` disable `enable tracing` 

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
| `launcher.rkt` | Entry point, fullscreen `big-bang`, event dispatch and world transitions |
| `launcher-menu.rkt` | Aircraft selection, independent route maps and menu animation |
| `model.rkt` | Aircraft, airframe and geographic data definitions |
| `physics.rkt` | Aerodynamic forces, numerical integration and ground/airborne motion |
| `controls.rkt` | Keyboard input and aircraft control updates |
| `main.rkt` | Flight state, map requests, touchdown and end-scene transitions |
| `mapping.rkt`, `map_point_picker.rkt` | Geographic conversion, map imagery, route selection and arrival distance |
| `render.rkt`, `cockpit-instruments.rkt` | Cockpit and instrument rendering |
| `cloud_animations.rkt`, `windshield_rain.rkt`, `terrain.rkt` | Windshield scenery and weather |
| `crash.rkt`, `completion.rkt`, audio modules | End-scene animations and sound |
| `test.rkt` | Centralized executable examples and regression tests |

The world is represented by `SimulatorWorld`, which is either a `Menu` or a `FlightScene`. A flight scene can be a live `FlightView`, a `Crash` or a `Completion`. Tick and input handlers return successor states, while drawing handlers return images. Physics uses a fixed timestep of 1/30 second; map downloads execute in background promises and publish successful results through boxes, avoiding a blocking `force` in the GUI loop.

## Changes since the milestone

The milestone prototype began in the air and connected basic keyboard input and cockpit instruments to the physics engine. It also included an independent map prototype. Since then, the project has gained the aircraft selection menu, integrated route selection and cockpit navigation, ground and airborne movement, safe touchdown and destination validation, weather, and dedicated crash and completion scenes.

The original mapping and point-picker implementations by Edoardo Fiorini were restored to preserve the original contribution. The mapping tests and fixtures were relocated to `test.rkt`; the longitude calculation was corrected for latitude, the distance function's return signature was corrected, and an existing map-picker accessor was exported for integration. The launcher adapts to the original picker interface rather than replacing its navigation algorithms.

Menu map downloads were revised to follow the cockpit's asynchronous request pattern, eliminating the menu's explicit exception handler. The main branch also received a design-recipe review: missing top-level function signatures, purpose statements, representative data examples, documentation of state changes and termination arguments, and additional regression tests were added while preserving existing function bodies.

## Changes from the proposal and limitations

The proposed `WorldState` evolved into the separate menu and flight-scene data types to simplify the event loop and transitions. Mouse input is used for geographic route selection instead of cockpit manipulation. Pause/resume, fuel management and terrain collision were not implemented. These features were deprioritized in favour of the core takeoff, navigation and landing sequence.

The submitted main branch uses the standard 2D sky and weather renderer; an experimental branch explores geographically based 3D scenery behind the terrain interface. The main branch deliberately avoids the experimental terrain renderer and elevation downloads to keep the submission simpler and more predictable.

The flight model assumes constant air density and simplified aerodynamic coefficients. Geographic displacement is a local approximation suited to short routes, and touchdown is evaluated against a flat ground plane rather than actual airport elevations or runway geometry. A failed map request may leave its panel blank; there is no guarantee of automatic retry. The fictional test aircraft is intended for numerical stress testing, not realistic flight. This is an educational simulator, not certified flight-training or navigation software.

### Testing and Validation

The final implementation successfully compiles under DrRacket 9.3 using Advanced Student Language (ASL) and Sludges. All 500 executed automated tests pass.

The test suite covers aircraft physics, flight controls, navigation, geographical calculations, cockpit instruments, weather effects, animations, world-state transitions and asynchronous map downloads. 

Due to the length and complexity of the code, all tests are centralized in source/test.rkt to improve the readability and maintainability of the individual source files. By separating testing from implementation, each module remains concise and focused on its intended functionality, while providing a single entry point for executing and validating the entire test suite.

Live network tests remain optional to ensure reproducible offline testing.

## Documentation

- [User guide](docs/Felix_Lorenzo_PF1_User.md): installation, controls and flight operation.
- [Shakespear.md](Shakespear.md): detailed internal developer reference and source-module responsibilities.
- [bigbang.md](bigbang.md): supplemental explanation of the event loop, state transitions, timing, rendering and asynchronous requests.

The extended internal references supplement, rather than replace, the separate PF1 developer guide (maximum 1,000 words).

## Attribution

Map imagery: © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

## AI Assistance Declaration

In accordance with the Programming Fundamentals 1 project guidelines, we declare the use of artificial intelligence tools during the development, testing and documentation of this project. The following sections describe their use by each group member.

### Lorenzo Felix

**Tools used:** OpenAI ChatGPT and OpenAI Codex.

- Learning and understanding advanced Racket concepts, particularly asynchronous programming, promises, threads and mutable boxes.
- Understanding Git, version control, branching, merging and collaborative development to resolve git problems. 
- Reviewing mathematical models, debugging code and understanding implementation errors.
- Improving technical documentation.
- Generating aircraft silhouettes and removing the background from the project logo.


### Edoardo Fiorini

**Tools used:** Anthropic Claude Pro and OpenAI ChatGPT.

AI assistance was used in the development of `mapping.rkt` and `map_point_picker.rkt` for the following purposes:

- Automating repetitive tasks, such as writing multiple test statements for already specified values.
- Independently performing mathematical calculations for test expectations using the formulas developed by Edoardo.
- Investigating issues affecting five groups of tests during the later stages of development.
- Providing guidance on the implementation of mathematical mapping models, using the existing source code as context.
- Investigating the zooming bug affecting the geographical coordinates of the map centre.
- Debugging functions in `map_point_picker.rkt` and determining whether problems originated in the point picker or `launcher-menu.rkt`.
- Collecting and relocating tests into `test.rkt`.

Leonida Ilijoska

Tools used: OpenAI ChatGPT

Used ChatGPT while developing cockpit-instruments.rkt, cloud_animations.rkt and windshield_rain.rkt. Its assistance included:

Exploring suitable Racket image functions for the cockpit graphics.
Generating simple draft code for the cloud and rain animations.
Exploring suitable functions for the animations and understand how animation is made using Racket.
Helping identify errors and understand why parts of the animations behaved unexpectedly.
Helped review tests for cloud_animations.rkt and windshield_rain.rkt.
Polishing documentation.
Providing step-by-step guidance for Git operations, including staging selected changes, handling merge conflicts and pushing commits.


### Responsibility and verification

Each group member is responsible for reviewing, understanding and validating the implementation associated with their contributions, including AI-assisted code, mathematical calculations, tests and documentation. AI assistance does not replace the responsibility of the group members for the correctness of the submitted project.
