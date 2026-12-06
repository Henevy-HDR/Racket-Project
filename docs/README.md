# Instrument-Based Interactive Flight Simulator

**Group members:** Leonida Ilijoska, Lorenzo Felix, and Edoardo Fiorini

The [user guide](Felix_Lorenzo_PF1_User.md) covers setup, flight controls, and landing.

## Milestone (25 November 2026)

- Implemented a simplified flight model for thrust, drag, lift, gravity, and stall. The first interactive version started in the air and stopped updating at ground level.
- Built a keyboard-controlled cockpit with an altimeter, airspeed indicator, compass, artificial horizon, vertical speed indicator, and throttle display. The yoke rotates with the aircraft's roll. The physics uses metric units, and the cockpit displays feet, knots, and feet per minute.
- Stored heading with the local east and north coordinates for navigation. Used an integer percentage for throttle so the keyboard increments and cockpit display use the same scale.
- Started an OpenStreetMap tile prototype and added design-recipe examples and tests. The milestone physics suite passed 94 checks. The tile prototype had an unresolved position accessor error, and GUI-dependent checks were blocked in the command-line environment used at the time.

## Changes since the milestone

- Added a fullscreen launcher with eight selectable aircraft: Northrop B-2 Spirit, Boeing 737-800, Supermarine Spitfire Mk IX, Cessna 172 Skyhawk, Quicksilver MX Sprint, Piper J-3 Cub, Lockheed SR-71 Blackbird, and Bell X-2. The proposal used one aircraft. Each preset now supplies its own mass, thrust, wing area, and aerodynamic coefficients through an `Airframe` value, so all eight aircraft can use the same flight model.
- Added takeoff and landing on flat ground. At zero altitude, a vertical speed between −5 and 0 m/s returns the aircraft to the ground roll and levels its pitch and bank. The aircraft can take off again. An unsafe touchdown triggers the crash animation, sound, and game-over screen.
- Integrated the OpenStreetMap prototype into the launcher and cockpit. The menu lets the player pan and zoom the map and select departure and arrival points. The selected departure anchors the cockpit map, which follows the aircraft with a rotating marker and altitude-based zoom. The simulator stores the selected arrival as part of the route. Arrival detection remains unimplemented.
- Added animated clouds, randomly selected clear or rainy weather, and working windshield wipers. The cockpit uses keyboard controls, with mouse input used for route selection in the launcher. The main simulator has no pause or resume controls.
- Consolidated the automated checks in [`source/test.rkt`](../source/test.rkt) and expanded the design-recipe documentation. `raco test source/test.rkt` passed 280 of 282 checks in a macOS desktop session. Two touchdown expectations still disagree with the implemented landing rule. The route tests use locally generated tiles.

## Running the final version

- Install Racket and the `sludges` package (`raco pkg install sludges`). Keep the `source/` and `resources/` folders in their original locations.
- Open [`source/launcher.rkt`](../source/launcher.rkt) in DrRacket and click **Run**. In the menu, use the arrow keys to pan and `+` or `-` to zoom. Click the two panels to choose route points and press **1–8** to choose an aircraft. Loading live tiles requires an internet connection.
- In flight, use **W/S** for throttle, **Up/Down** for pitch, **Left/Right** for bank, **Space** to reset pitch and roll, **V** for the wipers, and **Esc** to exit. To take off, build speed with **W** and raise the nose with **Up**.

## AI assistance

OpenAI Codex was used to generate the airplanes silhouettes.png under resources/images/ and helped update this README and the user guide.
