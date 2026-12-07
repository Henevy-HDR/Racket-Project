# Shakespeare

This guide follows the flight simulator from the launcher to the cockpit and crash screen. Each section explains one source file and the functions that connect it to the rest of the program.

## Program flow

1. Run `source/launcher.rkt`. It opens a fullscreen `big-bang` loop with the aircraft menu as its initial state.
2. The menu loads a map tile. The arrow keys and +/− browse the map, and clicks select departure and arrival points. Pressing an aircraft number creates a flight with that airframe, parked at the selected departure.
3. Keyboard input changes pitch, roll, throttle, or the wiper switch. On each tick, the simulator advances the aircraft by 1/30 of a simulated second. The ground step holds the aircraft at zero altitude until it lifts off. The airborne step allows it to climb, descend, and turn.
4. The cockpit is drawn from the current aircraft and flight state. The gauges use the latest readings, while the map and scenery are fetched in the background. Clouds and rain are animated independently of the flight physics.
5. If the aircraft reaches zero altitude or below after takeoff, the simulator freezes the previous cockpit image, plays a sound, and starts the crash animation. Escape returns to the aircraft menu. Escape again closes the program.

## Main data types

| Type | What it stores |
| --- | --- |
| `Aircraft` | Position, altitude, airspeed, heading, pitch, roll, vertical speed, and throttle. |
| `Position` and `DegreeCoordinate` | `Position` stores metres east and north of departure, plus heading. `DegreeCoordinate` stores longitude and latitude. |
| `Airframe` | The values that distinguish one plane from another, including mass, thrust, wing area, and aerodynamic coefficients. |
| `PickPoints` and `Menu` | `PickPoints` stores the two route points, map centre, and zoom. `Menu` adds viewport information, the menu animation tick, pre-rendered artwork, and the shared tile request. |
| `FlightView` | The aircraft and its airframe, viewport, route, grounded flag, cockpit map request and image, clouds, and windshield state. |
| `Crash` | The aircraft at ground contact, the frozen cockpit image, the time of impact, and the current animation frame. |
| `SimulatorWorld` | The state held by `big-bang`. It is a `Menu` or a `FlightScene`, and a `      ` is a `FlightView` or a `Crash`. |

The physics uses metres, seconds, and degrees for aircraft state, with throttle stored as an integer percentage. Aerodynamic calculations convert angles to radians as needed. The cockpit converts readings to feet, knots, and feet per minute for display.

## How the files work together

`launcher.rkt` owns the event loop. It calls `launcher-menu.rkt` while the aircraft menu is open and `main.rkt` once a flight starts. `main.rkt` coordinates the other flight files and returns the next world to the same loop.

| Handoff | What passes between the files |
| --- | --- |
| **Menu → flight** | `launcher-menu.rkt` uses `map_point_picker.rkt` to turn clicks into departure and arrival coordinates. When the user chooses an aircraft, `launcher.rkt` passes those coordinates, the selected `Airframe`, and the viewport size to `main.rkt`. Both screens use `mapping.rkt` for map tiles. |
| **Controls → physics → instruments** | `main.rkt` sends key events to `controls.rkt` and stores the updated `Aircraft` or `Windshield`. On the next tick, it sends that aircraft and its `Airframe` to `physics.rkt`. It stores the returned aircraft and passes it to `render.rkt`, which converts its readings to display units and calls the gauges in `cockpit-instruments.rkt`. |
| **Flight → cockpit map** | `main.rkt` passes the aircraft’s local position and departure coordinate to `mapping.rkt`. The map code calculates the tile and marker position. `main.rkt` passes the finished map image to `render.rkt` for placement on the instrument panel. |
| **Flight → windshield** | `main.rkt` advances the states from `cloud_animations.rkt` and `windshield_rain.rkt`. It also asks `terrain.rkt` for scenery around the plane. `terrain-data.rkt` supplies the height samples and road and water features that `terrain.rkt` uses to draw from the pilot’s viewpoint. `render.rkt` assembles the resulting layers behind the instruments. |
| **Ground contact → crash** | `main.rkt` creates a `Crash` with the aircraft at impact and the previous cockpit image. It calls `crash-audio.rkt` once to start the sound. Later ticks and draws use `crash.rkt` to advance and display the animation. |

`model.rkt` supplies the shared aircraft and coordinate types used by the menu, physics, map, and rendering code. `test.rkt` imports those modules and the flight handlers in `main.rkt` directly, so tests can construct a flight, step it, and inspect the result without opening the launcher.

## Files and functions

### `launcher.rkt` · The entry point

The program starts with the `big-bang` expression that initializes `FINAL-WORLD`. Inside that loop, **`choose-flight(menu, key)`** handles keys pressed in the menu. It calls `airframe-for-key` to interpret the key. If it gets an airframe, it takes the two route points and viewport dimensions from the menu and passes them to `initial-route-flight-view`. The returned `FlightView` replaces the menu as the world. If there is no matching aircraft, it passes the key to `browse-menu-map` and returns a menu. For example, **4** starts a Cessna flight, while **Left** browses the map.

`tick-simulator` and `draw-simulator` choose the appropriate handler based on the world type. The key callback handles Escape directly. In flight it calls `back-to-menu` to restore the initial menu, and in the menu it ends the loop. The mouse callback accepts clicks only in the menu.

### `launcher-menu.rkt` · The aircraft menu

**`render-menu(menu)`** returns an image the size of the viewport. It draws the animated flybys on black, places the pre-rendered title and aircraft grid over them, then adds the departure and arrival panels. Both panels use the same downloaded tile. Each shows its own red marker if the selected point is inside that tile. Until an image is ready, the panels show a dark placeholder.

`advance-menu` increments the animation tick and starts the download when the menu has no request. `browse-menu-map` keeps the old view while a request is pending. When a browse key changes the view, it clears the request so the next tick can fetch the new tile. `select-menu-point` accepts a click only inside a panel with a loaded map and passes the click’s relative position to the picker. `airframe-for-key` uses the displayed number to look up an airframe in `MENU-OPTIONS`.

### `map_point_picker.rkt` · Choosing the route

**`handle-mouse(points, departure?, x, y)`** takes the current `PickPoints` and a click expressed as fractions of the visible tile. For example, `x = 0.5` and `y = 0.5` mean the centre of that tile. It identifies the tile for the current centre and zoom and calls `tile-point` to convert the fractional position back to longitude and latitude. It returns new picker state with only the selected endpoint replaced. The map view and the other endpoint are copied across.

`handle-key` calls `move-view` to pan by a tile or change zoom. Panning wraps east and west and stops at the north and south edges. Browsing preserves both selections. The departure sets the origin of the flight. The arrival is stored in the flight state for later use.

### `model.rkt` · Shared aircraft data

The core operations here are the constructors and accessors generated by the data definitions. **`make-aircraft`** takes position, altitude, airspeed, heading, pitch, roll, vertical speed, and throttle, in that order. It returns the aircraft value read by the physics and cockpit. For example, `aircraft-altitude` reads a height in metres, which the cockpit later converts to feet. The local `Position` also stores heading, so the physics step keeps it in agreement with the heading on the aircraft.

**`make-airframe`** builds a separate value for the type of plane. It holds the name, mass, maximum thrust, wing area, drag and lift coefficients, stall threshold, and nominal cruise speed. The launcher keeps one of these values for the whole flight. The physics reads its parameters while creating a new `Aircraft` on each step. This lets the same code fly eight real-aircraft models and the separate test plane.

### `main.rkt` · Connecting the flight systems

**`advance-flight-scene(scene)`** returns the next live flight or crash value. It is the main tick handler after the menu.

1. If the scene is already a `Crash`, it advances the animation using the current time.
2. Otherwise, it calls `advance-flight` to get the next aircraft and weather state. That function picks the ground or airborne physics step and clears the grounded flag on liftoff. The windshield advances on every live flight tick. Cloud motion begins on liftoff.
3. If the new aircraft has reached the ground after takeoff, it creates a `Crash` with the **new** aircraft and the **previous** cockpit image. It plays the audio during this transition.
4. If the flight continues, it asks for terrain around the new position and returns the flight after `update-flight-map` has processed its tile request. The map uses a placeholder until an image for the current position and zoom is ready.

`initial-route-flight-view` creates the parked flight and chooses clear or rainy weather. `control-flight` applies each key to the aircraft and wiper and holds bank at zero while grounded. `draw-flight-scene` selects the live cockpit or crash drawing function. `configure-fullscreen-canvas` installs the borderless view and forwards input to the original universe handlers.

### `controls.rkt` · Applying key presses

**`handle-key(aircraft, key)`** reads the current aircraft and returns one with updated controls. The arrow keys add or subtract one degree of pitch or two degrees of roll. W/S add or subtract five percentage points of throttle, and Space sets pitch and roll to zero. Unknown keys return the aircraft unchanged. For example, W at 98% throttle produces 100%, because `set-throttle` clamps the result.

`with-controls` is shared by the setters. It copies the aircraft’s position and motion fields and replaces the requested controls. The aircraft starts reacting to those controls on the next physics tick. `handle-windshield-key` handles V separately by returning an updated windshield.

### `physics.rkt` · Moving the aircraft

**`step-aircraft(airframe, aircraft, dt)`** takes the aircraft at the start of a step and returns its state after `dt` seconds. It reads the aircraft’s speed and vertical speed to determine how fast it is travelling horizontally and the angle of its flight path. `calculate-angle-of-attack` subtracts that path angle from pitch. `calculate-lift-coefficient` uses the result and the airframe’s parameters. Past the stall threshold, it fades the coefficient as the angle increases.

The step then computes thrust from throttle, drag from speed and lift, and lift from speed and the lift coefficient. The acceleration functions resolve those forces horizontally and vertically, using the aircraft’s pitch and bank and subtracting gravity from vertical acceleration. `calculate-turn-rate` uses sideways lift from banking, with a low-speed cutoff. The update functions apply the changes to speed, altitude, heading, and position. Pitch, roll, and throttle carry through from the input aircraft.

**`step-ground-aircraft`** calls the same step and examines the result. If altitude became positive, it returns the airborne result. Otherwise, it keeps the horizontal motion and resets altitude and vertical speed to zero. That is how the aircraft can accelerate along the ground before lifting off.

### `mapping.rkt` · The cockpit map

**`deg_coordinates->tile(position, origin, zoom)`** turns an aircraft position and geographic departure into a map image. `distance->degree-coord` converts the position’s local east and north distances into offsets in longitude and latitude. `coordinates->tile-columns` projects the result into integer Web Mercator tile coordinates. The function then builds the OpenStreetMap PNG URL and loads its image. `position->tile-url` computes the same URL for the caller to use as a request key.

After the tile loads, `get-tile-pixel-remainder` uses the fractional part of the projected position to find the pixel within the tile. `add_marker_to_map` places the rotated aircraft image at that pixel. `altitude->zoom` uses approximately twice the current altitude as the target width on the ground, so climbing generally shows a wider area.

### `render.rkt` · Putting the cockpit together

**`render-cockpit-over(aircraft, map-image, background)`** returns the complete cockpit image from a single aircraft snapshot. It converts altitude, airspeed, and vertical speed to display units, then calls the corresponding gauge renderers. It passes their images, the map, and the windshield background to `compose-cockpit-over`. The display conversions happen here so the physics can keep its metric state.

`render-windshield` builds the background before that step. It chooses a sky based on rain strength, adds the clouds and terrain, then draws streaks and water over the scenery. `render-cockpit-over-to-fit` sizes the assembled cockpit proportionally to the viewport. `render-scenery-credit` adds attribution when terrain data is ready at departure.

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

**`request-scenery!(keys)`** takes a priority-ordered list of scenery requests. A key pairs a tile’s zoom, column, and row with a layer such as elevation. The function removes cached entries for tiles the view no longer needs. If a download is already running, no new one starts. Otherwise, it starts a background download for the first missing tile or failed tile whose retry time has passed. The worker stores decoded data on success or a retry time on failure. The renderer can call `scenery-ref` to get the available data.

`read-elevation` decodes height samples from the colours in a Terrarium PNG. `read-features` decodes vector tiles into water coverage and road or runway paths. The resulting height grids and features are used by the scenery renderer.

### `terrain.rkt` · Drawing scenery

**`render-terrain(aircraft, departure, sky)`** returns the sky with terrain drawn over it. If the departure elevation is unavailable, it returns the sky as it is. Once that elevation is known, it uses it as the reference height for the camera and calls `draw-scenery`.

`draw-scenery` gathers available nearby tiles at two levels of detail. `tile-pieces` builds two triangles per visible ground cell and line segments for roads and runways. It skips coarse cells already covered by detailed tiles. `make-camera` turns geographic positions and heights into points relative to the pilot’s eye using the plane’s heading, pitch, and roll. `clip` cuts pieces close to or behind the eye before `project` turns them into screen coordinates. Painting from far to near lets foreground ground cover distant pieces. `update-terrain!` requests the next tiles while the aircraft moves. These heights affect the picture. Ground contact still uses zero altitude in the flight model.

### `crash.rkt` · Ending a flight

**`draw-crash(crash)`** takes a crash state and returns a frame the same size as the stored cockpit image. Before animation tick 120, it calls `draw-impact` to shake and flash the cockpit, add explosions and flames, and fade to black. From tick 120 onward, it calls `draw-game-over` to fade in the title.

`advance-crash` sets the frame number from time elapsed since impact, at 30 frames per second up to tick 135. The animation can skip ahead if rendering runs slowly. It keeps the aircraft and frozen cockpit image from the original crash state.

### `crash-audio.rkt` · Playing the crash sound

**`play-crash-sound()`** takes no arguments. It calls Racket’s `play-sound` with the path to the bundled `kaboom.mp3` and requests asynchronous playback. It returns whether playback started. `advance-flight-scene` calls it once when a live flight becomes a crash, so advancing the animation does not restart the audio.

### `test.rkt` · Automated checks

The entry point here is the set of executable check expressions. `check-expect` compares a result with an exact expected value. `check-within` allows a tolerance for numerical calculations. For example, a parked-aircraft check verifies that pressing Right leaves the grounded aircraft unchanged, and a takeoff check advances an aircraft already travelling at rotation speed and verifies that its grounded flag clears.

The file also checks forces, airborne motion, instruments, the route picker, the cockpit map, and the crash and wiper sequences. Its map test supplies a fixture tile, then checks the resulting image without a download. Run the suite with `raco test source/test.rkt` from the project root in a desktop session.
