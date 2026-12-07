# Instrument-Based Interactive Flight Simulator

Programming Fundamentals 1, Fall 2026 · Università della Svizzera italiana

Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

**Experimental branch — geographic 3D scenery**

An interactive fullscreen flight simulator written in Racket. Choose an aircraft and two geographic route endpoints, take off, navigate using cockpit instruments and land at the selected destination. The two branches share the flight model, controls, menu, navigation, weather and landing behavior; the experimental branch adds geographic scenery.

## Getting started

1. Install the full desktop distribution of Racket 9.3 (including DrRacket).
2. If the Sludges package is missing, run `raco pkg install --auto sludges` using the matching Racket installation.
3. Extract the archive, retaining `source/` and `resources/` in their original locations. Open `source/launcher.rkt` in DrRacket and click **Run**. The source files already specify their teaching-language levels.

Alternatively, launch from the project root in a desktop session with `racket source/launcher.rkt`. An internet connection is needed to retrieve live map tiles and terrain elevations; the physics itself does not depend on network access.

- [User guide](docs/Felix_Lorenzo_PF1_User.md): setup, controls, route selection, takeoff and landing.
- [Shakespeare — developer guide](Shakespear.md): program flow, data definitions and source-module responsibilities.
- [3D renderer guide](renderer-docs.md): geometry, camera mathematics, clipping, caching, parallel rendering and lake masks.

## Features and operation

- Eight aircraft based on real models and one experimental test plane. Each uses the same physics functions with different airframe parameters.
- Native fullscreen `big-bang` event loop, animated aircraft menu and independently navigable departure and arrival maps. Press **C** to change the active map, arrows to pan and **+ / -** to zoom. Click a loaded map to choose its endpoint; press **1–9** to start a flight.
- Ground roll, takeoff, banking, climb, descent and landing, with instruments for altitude, airspeed, vertical speed, heading, pitch, bank and throttle. Physics uses metres and seconds; the cockpit displays feet, knots and feet per minute.
- Live cockpit map with a heading marker and altitude-dependent zoom. The route endpoints use longitude and latitude; flight positions use local metres east and north of departure. Haversine distance validates arrival.
- Animated clouds, randomized clear/rainy weather, a toggleable windshield wiper, crash animation and sound, and a successful landing celebration with fireworks and music.

### Landing rules

The simulator uses a flat ground plane at altitude zero. A touchdown is safe when vertical speed is between −5 and 0 m/s, signed pitch is between −10° and +15°, and absolute signed bank is at most 15°. A safe touchdown within 500 metres of the arrival point completes the route. A safe touchdown elsewhere returns the aircraft to ground roll; an unsafe touchdown triggers the crash scene. Flying over the destination is not enough to complete the route. Escape returns to a fresh menu from a flight or either end scene; Escape in the menu exits.

### Branch-specific scenery

The experimental branch draws geographic terrain and regional Alpine lakes through the windshield. The terrain is downloaded asynchronously from the Mapzen/AWS Terrarium elevation service; lake masks are bundled offline. See [renderer-docs.md](renderer-docs.md) for the complete rendering pipeline, mathematical derivations, performance optimizations and data attribution.

## Changes since the milestone

The milestone prototype began in the air, connected basic keyboard input and cockpit instruments to the physics engine, and had an independent map prototype. The final implementation adds the ground/airborne transition, aircraft selection, integrated route and cockpit maps, weather, and distinct crash/completion scenes. The fullscreen implementation now uses the native universe display mode. Shared code is synchronized across branches; the renderer is isolated behind the terrain interface.

## Changes from the proposal and limitations

The proposed `WorldState` became `SimulatorWorld`, a choice between `Menu` and `FlightScene` (live `FlightView`, `Crash` or `Completion`). The project uses Advanced Student and Intermediate Student with Lambda, Sludges signatures and Racket library functions for GUI, image handling and asynchronous operations. The physics uses a simplified aerodynamic model with constant air density and a stall effect; it is not certified flight-training software. Mouse input selects route endpoints, rather than manipulating cockpit controls. Pause/resume, fuel management and terrain collision are not implemented. The local coordinate conversion is an approximation best suited to short routes. Water boundaries are generalized and regional, not worldwide; terrain can be flown through because scenery does not participate in collision detection.

## Tests

Run `source/test.rkt` in DrRacket, or from the project root:

```sh
raco test source/test.rkt
```

This snapshot contains 412 source-level check declarations, covering the aircraft model, physics, controls, instruments, independent map selection, geographic arrival and touchdown transitions as well as the camera, clipping, batching, and terrain/water geometry. These are declarations, not a new executed test count. An earlier documented experimental run passed 321 of 322 checks; a cruise check for the test aircraft reported `+nan.0` airspeed. The current revision has not been runtime-verified in the documentation preparation environment. Live network availability, audio playback and full interactive behavior should also be checked manually before submission.

## Attribution and AI assistance

Map imagery: © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Elevation: Mapzen / AWS. Lake data: GSHHG/GSHHS; see [terrain data notices](resources/terrain/NOTICE.md) and accompanying licenses.

OpenAI Codex assisted with implementation and debugging, including takeoff and fullscreen behavior, and drafting project documentation. ChatGPT assisted with later refactoring, branch synchronization, mapping integration, renderer development and documentation. The final team remains responsible for reviewing and validating the code.
