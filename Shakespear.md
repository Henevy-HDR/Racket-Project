# Shakespeare

Developer guide · Experimental branch — geographic 3D scenery

This guide follows the simulator from the launcher to the cockpit and the two landing outcomes. Each section explains one source file and the functions that connect it to the rest of the program. Read it alongside the [user guide](docs/Felix_Lorenzo_PF1_User.md).

## Program flow

1. Run `source/launcher.rkt`. A native fullscreen `big-bang` loop begins with `INITIAL-MENU`.
2. The menu starts two independent asynchronous map downloads. C switches the active panel; arrows and +/− browse it, and clicks select the route endpoints. An aircraft number creates a parked `FlightView` at the chosen departure.
3. Key events update controls; each tick advances physics by `DT = 1/30` second. Ground roll constrains altitude until takeoff, then airborne physics updates the aircraft.
4. `main.rkt` advances weather and requests the cockpit map and scenery. `render.rkt` composes the windshield and instruments from the current state.
5. Unsafe ground contact creates a crash scene. Safe touchdown inside the 500 m arrival radius starts a completion scene. Safe touchdown elsewhere returns to ground roll. Escape returns to a fresh menu; Escape there closes the loop.

## Main data types

| Type | What it stores |
| --- | --- |
| `Aircraft` | Local position, altitude, airspeed, heading, pitch, roll, vertical speed and throttle. |
| `Position` / `DegreeCoordinate` | Local east/north metres plus heading / geographic longitude (x) and latitude (y) in degrees. |
| `Airframe` | Mass, thrust, wing area, lift/drag parameters, stall threshold and nominal cruise speed. |
| `PickPoints` | Two selected endpoints, two geographic centers, an active-panel Boolean and a Posn containing the two zoom levels. |
| `Menu` | Animation tick, viewport, scaled foreground, picker state and two independent map download promises. |
| `FlightView` | Aircraft, airframe, viewport, grounded flag, cockpit map request and image, departure, arrival, clouds and windshield state. |
| `Crash` / `Completion` | Final aircraft, frozen cockpit image, start time and animation tick. |
| `FlightScene` | One of `FlightView`, `Crash` or `Completion`. |
| `SimulatorWorld` | One of `Menu` or `FlightScene`, the state of the single `big-bang` loop. |

Aircraft motion uses metres, seconds and degrees; throttle is an integer percentage. Aerodynamic trigonometry uses radians internally. Cockpit drawing converts readings to feet, knots and feet per minute.

## How the files work together

| Handoff | Data and responsibility |
| --- | --- |
| Menu → flight | `launcher-menu.rkt` uses `map_point_picker.rkt` and `mapping.rkt`; `launcher.rkt` passes selected airframe, viewport and endpoints to `initial-route-flight-view`. |
| Controls → physics | `main.rkt` calls `controls.rkt`, then selects `step-ground-aircraft` or `step-aircraft` from `physics.rkt`. The returned aircraft becomes the next state. |
| Flight → map | `main.rkt` converts local position through `mapping.rkt`, requests the tile and places its heading marker. |
| Flight → cockpit | `render.rkt` combines weather, terrain and gauges from `cockpit-instruments.rkt`; drawing does not advance the flight physics. |
| Touchdown → outcome | `main.rkt` evaluates attitude and descent, then uses `has_aircraft_arrived?` to distinguish completion from a safe landing elsewhere. Crash/completion modules own animations and one-time audio triggers. |

`model.rkt` supplies shared types. `test.rkt` checks the handlers directly without importing the launcher event loop.

## Files and functions

### `launcher.rkt` · The entry point

`choose-flight(menu, key)` looks up an `Airframe` with `airframe-for-key`. A matching number starts `initial-route-flight-view` with both selected endpoints and the current viewport. Other keys go to `browse-menu-map`. `tick-simulator` and `draw-simulator` dispatch according to the world type. `resize-simulator` is the callback for `(display-mode 'fullscreen resize-simulator)`; no custom GUI canvas is needed. Escape is handled before other keys: `back-to-menu` creates a fresh menu at the same size, while Escape in the menu calls `stop-with`. Mouse clicks are handled only in the menu.

### `launcher-menu.rkt` · The aircraft menu

`render-menu` draws the animated flybys, pre-rendered foreground and two route panels. `render-route-tile` scales a map tile and adds the selected endpoint marker if it belongs to that tile. `place-route-square` adds the panel and label. `menu-route-square` supplies the same geometry for drawing and click detection, so the displayed map and selected geographic coordinates agree.

`advance-menu` increments the animation tick and calls `ensure-download` for each panel. `download-map` uses `delay/thread` to keep network work out of the drawing loop. `menu-map-tile` only reads a completed promise and treats an invalid image as missing. `browse-menu-map` compares the selected map's old and new view, preserves a pending request, and invalidates only the changed panel's download. C can switch panels even while a request is pending. `with-menu-map` preserves unrelated fields when updating route state. `select-menu-point` converts a click inside a loaded square to normalized tile fractions. `airframe-for-key` indexes `MENU-OPTIONS`. The flybys use a repeating tick-based interpolation rather than flight physics.

### `map_point_picker.rkt` · Choosing the route

`PickPoints` keeps independent departure and arrival views. `pick-points-center(points, departure?)` and `pick-points-zoom(points, departure?)` choose the relevant fields. `handle-mouse(points, departure?, x, y)` uses the clicked panel's tile and zoom, and `tile-point` applies the inverse Web Mercator projection to turn fractional tile coordinates into longitude/latitude. It changes only the clicked endpoint.

`handle-key` dispatches to `change-editing-point` (C) or `move-view`. Panning moves by a tile at the old zoom, wraps east/west and clamps north/south. Zoom is limited to 0–19 and retains the geographic center. Browsing preserves both selected endpoints.

### `model.rkt` · Shared aircraft data

The core operations here are the constructors and accessors generated by the data definitions. **`make-aircraft`** takes position, altitude, airspeed, heading, pitch, roll, vertical speed, and throttle, in that order. It returns the aircraft value read by the physics and cockpit. For example, `aircraft-altitude` reads a height in metres, which the cockpit later converts to feet. The local `Position` also stores heading, so the physics step keeps it in agreement with the heading on the aircraft.

**`make-airframe`** builds a separate value for the type of plane. It holds the name, mass, maximum thrust, wing area, drag and lift coefficients, stall threshold, and nominal cruise speed. The launcher keeps one of these values for the whole flight. The physics reads its parameters while creating a new `Aircraft` on each step. This lets the same code fly eight real-aircraft models and the separate test plane.

### `main.rkt` · Connecting the flight systems

`initial-route-flight-view` creates a parked aircraft at local position (0,0) and selects clear or rainy weather. `control-flight` changes controls and wiper state; grounded aircraft keep zero bank. `advance-flight` selects ground or airborne physics. Its `landed?` local value requires previously airborne flight, altitude at or below zero, and `safe-touchdown?`. Safe touchdown normalizes the attitude for comparison (`signed-angle`), then resets pitch and roll and uses `constrain-to-ground` to remove vertical motion. The grounded flag records whether the resulting state is on the ground. Clouds advance in the air and the windshield advances each live tick.

`safe-touchdown?` requires vertical speed in [−5,0] m/s, pitch in [−10,15] degrees and absolute bank no more than 15 degrees. `flight-ended?` detects ground contact that did not safely become ground roll. `at-destination?` converts the aircraft's local position to geographic coordinates and calls `has_aircraft_arrived?` with `ARRIVAL-RADIUS = 500`. `completed-landing?` requires a transition from airborne to grounded as well as arrival; merely passing overhead cannot complete a route.

`advance-flight-scene` first advances existing animation scenes. For a live flight it computes `next`, checks unsafe ground contact first (creating a `Crash` with the previous cockpit image and new aircraft), then checks successful arrival (starting `Completion` with the new cockpit). Otherwise, it updates the terrain request and calls `update-flight-map`. This separation keeps arrival logic out of the aerodynamic equations.

`update-flight-map` derives the current tile URL from local position, departure and altitude-dependent zoom. It starts one asynchronous request at a time and draws a placeholder while waiting. `draw-flight` combines the current windshield, map and instruments; `draw-flight-scene` dispatches to cockpit, crash or completion drawing. `control-flight-scene` ignores controls in terminal animation scenes.

### `controls.rkt` · Applying key presses

**`handle-key(aircraft, key)`** reads the current aircraft and returns one with updated controls. The arrow keys add or subtract one degree of pitch or two degrees of roll. W/S add or subtract five percentage points of throttle, and Space sets pitch and roll to zero. Unknown keys return the aircraft unchanged. For example, W at 98% throttle produces 100%, because `set-throttle` clamps the result.

`with-controls` is shared by the setters. It copies the aircraft’s position and motion fields and replaces the requested controls. The aircraft starts reacting to those controls on the next physics tick. `handle-windshield-key` handles V separately by returning an updated windshield.

### `physics.rkt` · Moving the aircraft

**`step-aircraft(airframe, aircraft, dt)`** takes the aircraft at the start of a step and returns its state after `dt` seconds. It reads the aircraft’s speed and vertical speed to determine how fast it is travelling horizontally and the angle of its flight path. `calculate-angle-of-attack` subtracts that path angle from pitch. `calculate-lift-coefficient` uses the result and the airframe’s parameters. Past the stall threshold, it fades the coefficient as the angle increases.

The step then computes thrust from throttle, drag from speed and lift, and lift from speed and the lift coefficient. The acceleration functions resolve those forces horizontally and vertically, using the aircraft’s pitch and bank and subtracting gravity from vertical acceleration. `calculate-turn-rate` uses sideways lift from banking, with a low-speed cutoff. The update functions apply the changes to speed, altitude, heading, and position. Pitch, roll, and throttle carry through from the input aircraft.

**`step-ground-aircraft`** calls the same step and examines the result. If the input pitch is positive and below 90° after normalization, and the new altitude is positive, it returns the airborne result. Otherwise, it keeps the horizontal motion and resets altitude and vertical speed to zero. That is how the aircraft can accelerate along the ground before lifting off.

### `mapping.rkt` · Geography and cockpit maps

`distance->degree-coord` converts local east/north distances to longitude/latitude relative to departure. Longitude divides by `111320*cos(latitude)` (latitude in radians), latitude by `111320`. This is a local approximation, not a global geodesic trajectory model. `coordinates->tile-columns-raw` applies Web Mercator, wrapping longitude and clamping latitude. The integer parts identify a tile (`coordinates->tile-columns`), while the fractional parts multiplied by 256 give the marker pixel position (`get-tile-pixel-remainder`). `position->tile-url` constructs the request key; `deg_coordinates->tile` fetches the OpenStreetMap raster tile. `add_marker_to_map` rotates and positions the aircraft image. `altitude->zoom` estimates the desired tile width from twice the altitude using the starting latitude and clamps zoom to 0–19.

`distance-to-point` computes the great-circle Haversine distance. With latitudes φ₁, φ₂ and longitude difference Δλ in radians, `a = sin²(Δφ/2) + cos(φ₁) cos(φ₂) sin²(Δλ/2)` and `d = 2R asin(sqrt(a))`, using R = 6,371,000 m. The code clamps a to [0,1] to avoid roundoff errors. `has_aircraft_arrived?(a,b,r)` is simply the test that the distance is at most r metres. It does not check altitude or touchdown; `main.rkt` supplies those conditions. No test tiles are downloaded on module initialization.

### `render.rkt` · Putting the cockpit together

`render-cockpit-over(aircraft, map-image, background)` converts altitude, speed and vertical speed into display units and calls the instrument functions. It passes their images and the windshield to `compose-cockpit-over`. `render-windshield` chooses the sky from rain strength, overlays the cloud layer, calls `render-terrain`, then draws rain streaks, droplets and wipers. `render-cockpit-over-to-fit` scales the cockpit proportionally and centers it in the viewport. `render-scenery-credit` adds scenery attribution when the terrain is ready (only possible in the experimental branch).

### `cockpit-instruments.rkt` · Drawing the gauges

**`compose-cockpit-over`** takes a windshield background and the separate instrument and map images. It scales the smaller gauges, then uses fixed positions in the cockpit layout to place them over the background and cockpit frame. It returns the composed image for `render.rkt` to fit to the window.

The instrument functions turn a reading into an image using a static face and dynamic parts. For example, `render-airspeed` moves the needle across a 0–400 knot scale and prints the rounded actual speed. Above 400 knots the needle stays at the end while the readout can continue increasing. `render-altimeter`, `render-vspeed`, and `render-compass` follow the same pattern with their own scales. `render-throttle` moves the handle, and `render-yoke` rotates with roll. `render-horizon` moves its sky and ground with pitch and rotates them with bank, including when the aircraft passes vertical.

### `cloud_animations.rkt` · Moving clouds

**`cloud-animation-tick(world)`** returns the next `CloudWorld`. If a group is visible, it increments each cloud’s age and drops clouds that have moved off screen. When the last cloud leaves, it chooses how long to wait before the next group. With an empty world, it counts down that wait, then creates a random group of one or two clouds. The paused and stopped states used by the demo are returned unchanged.

A cloud’s age drives both its size and its travel from near the centre toward the edge of the screen. `draw-cloud-layer` draws the current group onto a transparent image using those positions and sizes. The cockpit places this layer over the sky. `run-cloud-animation` starts the separate cloud demo with its own controls.

### `windshield_rain.rkt` · Droplets and wipers

**`windshield-tick(world)`** returns a new `Windshield` for the next frame. It ages and moves existing `glass-bead` values, removes expired beads, and adds droplets based on rain strength. Each bead can store a short trail of its recent positions. When the wipers are moving, the function advances the sweep and removes beads whose heads were crossed. It clears a surviving bead’s trail if the sweep crossed any point in that trail.

`toggle-wipers` flips the switch while preserving the blade phase. Switching off partway through a sweep lets the blades return to their parked position. `draw-air-streaks` draws the rain outside the glass. `draw-windshield-water` draws the slower beads and trails on the glass, along with the wipers. `run-windshield` is the separate rain demo.

### `terrain-data.rkt` · Loading scenery

`request-scenery!` maintains a bounded tile cache and one active asynchronous elevation download; it prunes unneeded entries and retries failed tiles after their delay. `read-elevation` decodes Terrarium PNG pixels into an elevation grid. `lake-mask` loads a packed offline water classification for each tile; `water-cell?` reads a cell bit. No water network request is needed.

### `terrain.rkt` · Constructing geographic meshes

`update-terrain!` requests the departure and surrounding zoom-12 tiles. `render-terrain` returns the original sky until the departure height is available. `build-tile-geometry` constructs shared edge heights, indexed triangles and elevation/slope or water colors, caching them until nearby elevation vectors change. `tile-mesh` positions the cached geometry relative to the aircraft. `aircraft-camera` constructs the view; `render-scene` draws the meshes. The fixed departure datum and visual terrain do not change ground collision rules.

### `render-engine.rkt` · Generic 3D rendering

`camera-transform` calculates a combined heading/pitch/roll matrix once per frame. `mesh-pieces` transforms shared vertices, rejects off-view meshes, and caches each eligible vertex projection. `visible-piece` reuses the projections for triangles in front of the near plane, clips crossing triangles, or discards those behind it. `polygon-piece` applies screen rejection, depth and haze. `collect-pieces` batches meshes across at most eight native workers and preserves result order. `render-scene` sorts far-to-near and draws on a single bitmap context. See [renderer-docs.md](renderer-docs.md) for derivations, diagrams in text, water data and performance counts.


### `crash.rkt` · Ending a flight

**`draw-crash(crash)`** takes a crash state and returns a frame the same size as the stored cockpit image. Before animation tick 120, it calls `draw-impact` to shake and flash the cockpit, add explosions and flames, and fade to black. From tick 120 onward, it calls `draw-game-over` to fade in the title.

`advance-crash` sets the frame number from time elapsed since impact, at 30 frames per second up to tick 135. The animation can skip ahead if rendering runs slowly. It keeps the aircraft and frozen cockpit image from the original crash state.

### `crash-audio.rkt` · Playing the crash sound

**`play-crash-sound()`** takes no arguments. It calls Racket’s `play-sound` with the path to the bundled `kaboom.mp3` and requests asynchronous playback. It returns whether playback started. `advance-flight-scene` calls it once when a live flight becomes a crash, so advancing the animation does not restart the audio.

### `completion.rkt` · Successful arrival

`start-completion` freezes the landed aircraft and cockpit, records the start time and plays the celebration music once. `advance-completion` computes an animation tick from elapsed milliseconds, capped at the animation's end. `draw-completion` overlays a darkened cockpit, fireworks and the landing banner. The last frame remains until Escape returns to the launcher.

### `completion-audio.rkt` · Playing the celebration music

`play-completion-sound` uses a module-relative path to `resources/audio/win.mp3` and calls `play-sound` asynchronously. Animation ticks do not restart playback.

### `test.rkt` · Automated checks

The suite uses `check-expect` and `check-within` for exact results and numerical tolerances. It tests forces, motion, ground roll, touchdown attitude, map coordinate conversion, independent picker state, geographic arrival, cockpit drawing and animation logic. Representative map fixtures avoid relying on live tile downloads. The experimental version also tests camera rotation, projection, clipping, serial/parallel results, shared terrain geometry and water masks. There are 412 check declarations in this archive; no fresh runtime results are claimed. Run `raco test source/test.rkt` from the project root in the configured desktop environment.

[Return to README](README.md)
