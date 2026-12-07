# Instrument-Based Interactive Flight Simulator

Programming Fundamentals 1, Fall 2026

Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

Open `source/launcher.rkt` in DrRacket 9.3 and click **Run**. The [user guide](docs/Felix_Lorenzo_PF1_User.md) covers setup and controls. The [developer guide](docs/Felix_Lorenzo_PF1_Developer.md) explains the code and tests.

## Milestone

- Connected keyboard controls, cockpit instruments, and simplified flight physics. The prototype started in the air and updated speed, altitude, heading, and position until it reached the ground.
- Built an altimeter, airspeed indicator, compass, artificial horizon, vertical speed indicator, throttle display, and a yoke that follows roll. The physics uses metric units and the instruments display feet, knots, and feet per minute.
- Started the OpenStreetMap tile prototype. At the milestone it was separate from the cockpit. Added checks for physics, controls, and instruments.

## Changes since the milestone

- Added a fullscreen aircraft menu with eight models based on real aircraft and a separate test plane. All aircraft share the same physics functions. Their mass, thrust, wing geometry, and aerodynamic coefficients come from the selected `Airframe`.
- Added ground roll, takeoff, and landing. Each flight starts parked at the selected departure. At zero altitude, a vertical speed between −5 and 0 m/s, pitch between −10° and 15°, and bank within ±15° qualify as a safe landing and start the completion animation. An unsafe touchdown starts the crash animation and sound.
- Integrated live OpenStreetMap tiles into the launcher and cockpit. The launcher lets users select a departure and an arrival point. In flight, the map shows the aircraft's heading and position within the current tile and changes zoom with altitude.
- Added animated clouds, flights that start in either clear or rainy weather, and a keyboard-operated wiper. The experimental windshield streams elevation tiles in the background and draws the ground as a shaded mesh. Escape returns from flight to the menu and exits from the menu.
- The automated checks cover aircraft differences, takeoff, touchdown, route selection, cockpit drawing, and terrain rendering. Before this revision, the documented run passed 321 of 322 checks; the experimental cruise-level check reported a `+nan.0` airspeed. Run `raco test source/test.rkt` to verify the revised checks. Live downloads are outside these checks.

## Changes from the proposal

- The interactive parts use a mixture of Advanced Student and Intermediate Student with Lambda. Advanced Student supports the sequencing needed by the fullscreen GUI and crash transition. The Advanced Student terrain modules use Racket libraries to download elevation tiles, build meshes, and draw the windshield scenery.
- The proposed `WorldState` became a choice of menu, flight, crash, or completion state. Each has different data to keep, such as route choices in the menu, the aircraft and weather in flight, and a frozen cockpit image during a crash. The local position stores east and north in metres with heading in degrees. Throttle uses integer percentages to match the display and the five-point keyboard steps.
- Flying uses keyboard controls. Banking changes heading through the lift model, and mouse input is used for the route picker. Cockpit dragging and pause/resume were left out of the implemented control scheme.
- The map uses live raster tiles with our own projection and marker placement. This gives the menu and cockpit a shared coordinate system and keeps the cockpit map inside the same image as the instruments, without a separate `map-widget` component. The arrival point stays in the flight state, but the cockpit map shows only the aircraft and the simulation has no arrival confirmation.
- The flight model includes a stall effect and a flat-ground landing rule. Terrain heights are used for scenery. The simulation handles touchdown at zero altitude and plays the bundled sound when the touchdown is unsafe. Stall alerts and terrain warnings were left out.

## AI assistance

OpenAI Codex assisted with implementing and debugging takeoff and fullscreen behavior and drafted the milestone README. It also inspected the current source, ran the documented checks, and drafted this README and both final guides.
