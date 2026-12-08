# Big Bang: the simulator event loop

Racket Fly Simulator — PF1 developer reference  
Scope: standard (non-3D) branch, based on `Racket-Project-main-design-recipe.zip`.

## 1. What `big-bang` does

The simulator is an event-driven application built with `2htdp/universe`. Instead of writing our own infinite loop, opening windows manually, polling the keyboard, or calling the renderer recursively, we give `big-bang` an initial world and functions that respond to events. The library owns the window, schedules callbacks, stores the current world and displays the images returned by our drawing function.

The fundamental idea is that a world is the data describing the program at a particular instant. A handler receives that world and returns its successor; the drawing handler receives a world and returns an image. The image is not the next world. This distinction separates the simulation's state from its presentation.

```text
                        INITIAL-MENU
                             |
                             v
                    +------------------+
                    |   Current world  |<------------------+
                    +------------------+                   |
                        |          |                       |
           tick / key / mouse      | draw                  |
                        |          v                       |
                        |     draw-simulator               |
                        |          |                       |
                        |          v                       |
                        |      Image -> window             |
                        v                                  |
                   Event handler                           |
                        |                                  |
                        +--------- Next world -------------+
```

This diagram describes the logical data flow, not a promise that precisely one drawing occurs after each tick. Events are scheduled by the library, and drawing and event delivery can be delayed by expensive computations.

## 2. The entry point: `source/launcher.rkt`

The following is the actual main event-loop declaration. The anonymous key and mouse handlers are part of the declaration itself.

```racket
(define FINAL-WORLD
  (big-bang INITIAL-MENU
    (name "Racket Fly Simulator")
    (display-mode 'fullscreen resize-simulator)
    (on-tick tick-simulator DT)
    ;; Escape goes back from a flight to the menu, and quits from the menu.
    (on-key (lambda (world key)
              (cond [(and (key=? key "escape") (menu? world)) (stop-with world)]
                    [(key=? key "escape") (back-to-menu world)]
                    [(menu? world) (choose-flight world key)]
                    [else (control-flight-scene world key)])))
    ;; Only button presses in the menu can select route points.
    (on-mouse (lambda (world x y event)
                (if (and (menu? world) (mouse=? event "button-down"))
                    (select-menu-point world x y)
                    world)))
    (to-draw draw-simulator)
    (close-on-stop #true)))
```

| Clause | Responsibility |
| --- | --- |
| `INITIAL-MENU` | Initial world; no aircraft is flying yet. |
| `name` | Sets the window title. |
| `display-mode` | Requests fullscreen mode and calls `resize-simulator` with the world and viewport dimensions. |
| `on-tick` | Schedules calls to `tick-simulator` at the interval `DT`. |
| `on-key` | Dispatches key presses to menu navigation, aircraft controls or termination. |
| `on-mouse` | Selects route points on menu button-down events; otherwise preserves the world. |
| `to-draw` | Registers the function that produces the current screen image. |
| `close-on-stop` | Closes the window when the world computation stops. |

`big-bang` is an expression: it returns the final world when the loop stops. Until then, the definition of `FINAL-WORLD` has not finished evaluating. The subsequent expression in `launcher.rkt` returns `#false` if the final world is a menu, or retrieves the final aircraft otherwise.

```racket
(if (menu? FINAL-WORLD) #false (flight-scene-aircraft FINAL-WORLD))
```

Normal keyboard-driven exit occurs from the menu, so the normal result of that expression is `#false`. Running `launcher.rkt` starts the application; importing a module containing this top-level declaration would also evaluate it. The ordinary test suite therefore tests supporting functions rather than importing the live launcher and opening a window.

## 3. One world, four possible states

Two mixed types describe the world. `launcher.rkt` defines the outer type and `main.rkt` defines the inner type:

```racket
(define-type SimulatorWorld (mixed Menu FlightScene))
(define-type FlightScene (mixed FlightView Crash Completion))
```

These types express alternatives, not nested wrapper structures: the actual value is a `Menu`, `FlightView`, `Crash` or `Completion`. Predicates such as `menu?`, `flight-view?` and `crash?` distinguish them at runtime.

```text
                    INITIAL-MENU
                         |
                         v
                    +---------+     Escape     +---------+
                    |  Menu   |--------------->|  Stop   |
                    +---------+                +---------+
                     |     ^
          number 1-9 |     | Escape from any flight scene
                     v     |
                  +------------+
                  | FlightView |<--- normal flight / safe landing elsewhere
                  +------------+
                   |          |
       unsafe      |          | safe touchdown at destination
       touchdown   |          |
                   v          v
               +-------+  +------------+
               | Crash |  | Completion |
               +-------+  +------------+
                   |          |
                   +----------+---- Escape -> Menu
```

The menu and the flight share the same fullscreen window and event loop. Starting a flight does not call another `big-bang`; it returns a different kind of world to the existing loop. The same applies to the crash and completion sequences.

### 3.1 `Menu` (`launcher-menu.rkt`)

The menu stores an animation tick, viewport width and height, scale, precomputed foreground image, `PickPoints`, and separate departure and arrival map requests. `PickPoints` contains selected departure/arrival coordinates, map centers, zoom levels and the active-map flag.

`INITIAL-MENU` begins at the nominal design dimensions of 1280 x 800. Both map requests initially contain `#false`, and both selected points and map centers start at `MAP-ORIGIN` with zoom 12. Fullscreen sizing is applied by `resize-menu`.

### 3.2 `FlightView` (`main.rkt`)

```racket
(define-struct flight-view ([aircraft Aircraft] [airframe Airframe]
                           [width Integer] [height Integer] [grounded? Boolean]
                           [map-request (mixed Boolean TileRequest)]
                           [map-image Image]
                           [departure DegreeCoordinate] [arrival DegreeCoordinate]
                           [clouds CloudWorld] [glass Windshield]))
```

`Aircraft` contains the changing physical state: local position, altitude, airspeed, heading, pitch, roll, vertical speed and throttle. `Airframe` contains the chosen aircraft's configuration (mass, maximum thrust, aerodynamic coefficients and other parameters). `FlightView` combines those values with the route and presentation state. Keeping aircraft configuration separate from its changing state allows the same physics functions to simulate different aircraft.

### 3.3 `Crash` and `Completion`

Each ending scene stores the aircraft at touchdown, a captured cockpit image, the starting timestamp and an animation tick. The physical simulation does not continue after the transition into either scene; only the animation advances. The captured image makes the background independent of subsequent aircraft updates.

## 4. Event dispatch and the fixed timestep

The shared tick and draw dispatchers are deliberately small:

```racket
(: tick-simulator (SimulatorWorld -> SimulatorWorld))
(define (tick-simulator world)
  (if (menu? world) (advance-menu world) (advance-flight-scene world)))

(: draw-simulator (SimulatorWorld -> Image))
(define (draw-simulator world)
  (if (menu? world) (render-menu world) (draw-flight-scene world)))
```

`DT` is defined in `main.rkt` as `(/ 1 30)`, approximately 0.03333 seconds. The loop requests 30 tick events per second. Each live-flight tick advances the physics by exactly `DT`, regardless of how much wall-clock time passed between callbacks.

After N live-flight ticks, the simulated duration is N/30 seconds. For example, 300 ticks represent 10 simulated seconds. If the machine can only process 15 such ticks per real second, the simulation advances at approximately half real time. There is no variable-delta or catch-up mechanism in this implementation. The nominal budget of 33.33 ms per tick must accommodate the application work and other event processing if we want to maintain the requested rate.

## 5. What happens when a key is pressed?

The anonymous `on-key` handler receives the current world and a `KeyEvent` (represented by a string). Its conditions are evaluated in order:

1. Escape in the menu returns `(stop-with world)`, ending the application.
2. Escape in any flight scene calls `back-to-menu`, returning a fresh `INITIAL-MENU` resized to match the current scene image. This resets the route and menu animation rather than recovering the previous menu selections.
3. Any other menu key calls `choose-flight`. Number keys 1–9 select an airframe from `MENU-OPTIONS`; other keys are passed to `browse-menu-map`.
4. Any other flight-scene key calls `control-flight-scene`. Only a live `FlightView` responds to ordinary flight controls; `Crash` and `Completion` remain unchanged.

When an aircraft is chosen, `initial-route-flight-view` receives the airframe, menu width and height, and the selected departure and arrival coordinates. It creates a grounded aircraft with zero altitude, airspeed and throttle, a map placeholder, initial clouds and randomly chosen clear or rainy weather (rain strength 0 or 2).

The controls in `controls.rkt` produce a replacement aircraft, preserving its position and velocity until the next physics tick. Up/down change pitch by 1 degree; left/right change roll by 2 degrees; W/S adjust throttle by 5 percentage points (clamped to 0–100); Space resets pitch and roll to zero. V toggles the windshield wipers. While grounded, `control-flight` enforces zero bank. There is no `on-release` handler: the settings persist after releasing a key, and holding a key depends on operating-system repeat.

Menu navigation uses C to switch the active map, arrow keys to pan and +/− to change zoom. The launcher normalizes uppercase C before calling the original picker. The route selections and the map's displayed centers are distinct: panning does not itself select a new departure or arrival.

## 6. What happens when the mouse is clicked?

Only `"button-down"` in a `Menu` is processed. `select-menu-point` obtains the two panel bounds using `menu-route-square`. The same bounds are used in drawing, which keeps hit detection aligned with fullscreen scaling.

For a loaded panel, it converts the screen point `(x, y)` to fractions across and down the map tile:

```text
u = (x - panel-left) / panel-side
v = (y - panel-top)  / panel-side
```

`handle-mouse` in `map_point_picker.rkt` converts these fractions and the integer tile coordinates into longitude and latitude using the inverse Web Mercator projection. The resulting `PickPoints` replaces the menu's previous points, preserving the current requests. A click outside the panels, or on an unloaded tile, leaves the menu unchanged. Mouse events during flight are ignored by the outer handler.

## 7. Anatomy of a live flight tick

The following call chain separates the world-level orchestration from the numerical engine:

```text
tick-simulator
  -> advance-flight-scene
       -> advance-flight
            -> step-ground-aircraft OR step-aircraft
            -> evaluate ground contact / safe landing
            -> update clouds (airborne only)
            -> windshield-tick
            -> with-flight-state
       -> determine resulting scene
            -> unsafe contact: make-crash + play-crash-sound
            -> safe arrival: start-completion
            -> otherwise: update-terrain! + update-flight-map
```

### 7.1 Physics

`advance-flight` chooses the appropriate physics step based on the previous `grounded?` flag. `step-aircraft` calculates the horizontal velocity component, flight-path angle, angle of attack, lift coefficient, lift, thrust and drag from the old aircraft state. The accelerations are calculated from the forces and airframe mass. The integration is semi-implicit Euler: velocities are updated first, then position and altitude using the new velocities.

For horizontal speed u, vertical speed w, heading h (clockwise from north), local coordinates x east and y north, the core update is:

```text
u_next = max(0, u + a_horizontal * DT)
w_next = w + a_vertical * DT
v_next = sqrt(u_next^2 + w_next^2)
alt_next = alt + w_next * DT
x_next = x + u_next * sin(h_next) * DT
y_next = y + u_next * cos(h_next) * DT
```

The trigonometric calculations convert the heading from degrees to radians. The turn-rate calculation updates the heading before the position step and suspends turning near zero horizontal speed. The control settings are carried forward unchanged. The result is a newly constructed `Aircraft`, not a modification of the old one.

On the ground, `step-ground-aircraft` uses the same physics engine. It permits takeoff when the normalized pitch is between 0 and 90 degrees (exclusive) and the computed altitude becomes positive. Otherwise `constrain-to-ground` sets altitude and vertical speed to zero while retaining horizontal motion.

### 7.2 Ground contact and route completion

The standard branch models ground as altitude zero. On a transition from airborne flight to altitude at or below zero, `safe-touchdown?` checks the following values (attitudes are converted to signed angles):

- Vertical speed from −5 to 0 m/s, inclusive.
- Pitch from −10 to +15 degrees, inclusive.
- Absolute roll no greater than 15 degrees.

A safe touchdown levels pitch and roll, constrains the aircraft to the ground and sets `grounded?` to true. An unsafe touchdown leaves it ungrounded at or below zero altitude; `flight-ended?` recognizes this and produces a `Crash`, with the previous cockpit frame captured and crash audio started once.

A safe landing becomes `Completion` only when the previous flight was airborne, the new flight is grounded and the aircraft is within `ARRIVAL-RADIUS` (500 m) of the selected destination. The local position is converted to geographical coordinates before the distance comparison. Flying over the destination or starting parked there does not complete the flight. Landing safely elsewhere returns to a ground roll.

### 7.3 Environment and map

The tick also advances the windshield animation; clouds advance only while airborne. The resulting `FlightView` retains the route, viewport and request state through `with-flight-state`.

On ordinary flight ticks, `advance-flight-scene` calls `update-terrain!`, followed by `update-flight-map`. In the main branch, the terrain function is intentionally a no-op: no 3D terrain or elevation data is used for collision or drawing. The experimental branch can supply another implementation through the same interface.

## 8. Asynchronous map downloads

Fetching a tile directly inside the event handler would make keyboard input, drawing and physics wait for network I/O. To avoid that, the menu and cockpit start background work with `delay/thread` from `racket/promise`.

The core pattern, simplified from both request implementations, is:

```racket
(local [(define image (box #false))]
  (delay/thread
    (set-box! image (deg_coordinates->tile position departure zoom))))
```

The real code stores **both** the promise and the box in a request structure. The cockpit also stores the tile URL as its key. A box is a mutable container: the background computation fills it once it obtains an image. The event loop does not use `force` to retrieve the promise, so it does not deliberately wait for network completion or re-raise a stored download exception. A missing result is represented by `#false`; a blank/placeholder tile is drawn instead. An image of width 1 or less is treated as invalid by the rendering logic.

The menu keeps one request for each map panel. `advance-menu` increments the animation tick and calls `ensure-download` on both panels. If a request is absent, the function starts one; otherwise it reuses the existing request. `menu-map-tile` checks `promise-forced?` before reading the box. `browse-menu-map` invalidates the affected request when a pan or zoom changes its tile; it defers that change while the affected panel has an unfinished request. Switching panels does not require a download to complete.

The cockpit has a single active `TileRequest`. `update-flight-map` computes a tile URL from the current geographical position and altitude-dependent zoom. It starts a request if none exists, or replaces a finished request when the URL changes. It reads the result box only for the matching URL and redraws the aircraft marker at the latest position, even if the underlying tile was loaded earlier.

This is a limited producer/consumer arrangement: the worker produces a tile, and the event loop consumes the published result. The aircraft and menu are still updated by returning new structures. The result box is the deliberate exception to the otherwise largely functional state flow.

Limitations: there is no explicit timeout, same-key automatic retry, or cancellation of old requests when leaving a scene. A slow request can delay pan/zoom on its panel. `delay/thread` avoids synchronous waiting on downloads but does not guarantee perfect scheduling or eliminate CPU and memory contention. The background operation can also return a placeholder instead of raising an exception, depending on the image library's failure behavior.

## 9. Rendering the current world

`to-draw` calls `draw-simulator`. The selected drawing function returns an image without advancing the simulated time or performing a physics step.

For the menu, `render-menu` starts with a black rectangle, uses `foldl` to compose the animated aircraft flybys, places the scaled static foreground (title, credits and aircraft cards), then places the departure and arrival panels. The flyby positions are calculated from the animation tick, their own cycle durations and start offsets.

For the flight, the chain is:

```text
draw-simulator -> draw-flight-scene -> draw-flight
  -> render-windshield
       -> choose clear/cloudy sky
       -> overlay cloud layer
       -> render-terrain (identity in main branch)
       -> draw-air-streaks and overlay windshield water
  -> render-cockpit-over-to-fit
       -> render-cockpit-over
            -> render instruments from the same Aircraft snapshot
            -> compose-cockpit-over
       -> scale and center the cockpit
  -> render-scenery-credit (identity in main branch)
```

The instruments use the same aircraft snapshot, avoiding a display that combines values from different physics steps. The physics uses SI units; `render.rkt` converts altitude to feet, airspeed to knots and vertical speed to feet/minute. The cockpit is scaled by `min(viewport-width / cockpit-width, viewport-height / cockpit-height)` to preserve aspect ratio, then centered on a viewport-sized background.

A `Crash` is rendered by `draw-crash`, using its stored cockpit as the background for impact effects and the game-over screen. A `Completion` is rendered by `draw-completion`, overlaying fireworks and a landing banner on its stored cockpit. Neither renderer needs to advance the aircraft.

## 10. Timing the final animations

Physics and most environmental animations are tick-driven, but crash and completion use elapsed wall-clock milliseconds. `advance-flight-scene` supplies `current-milliseconds` to `advance-crash` or `advance-completion` on every relevant tick.

```text
animation tick = min(final tick, floor(30 * elapsed-ms / 1000))
```

The implementation uses `quotient` with integer millisecond values and never moves the stored frame backwards. The crash is capped at tick 135 (4.5 seconds at 30 Hz); completion is capped at tick 360 (12 seconds). If rendering falls behind, the next tick can jump to a later animation frame instead of replaying every missing frame. This is intended to keep the visual sequence closer to its audio timing, not to guarantee exact synchronization.

The integrated launcher has no `stop-when` clause for either ending scene: it remains in that scene after the animation finishes until Escape returns to the menu. `run-completion` has its own separate preview `big-bang` with `stop-when`, and cloud and windshield modules also contain standalone preview loops. None of those preview loops is invoked by the integrated launcher.

## 11. Why use this architecture?

The event loop acts as the controller, `model.rkt` and the scene structures represent state, `physics.rkt` contains the numerical transition logic, and `render.rkt` and the instrument modules build images. This resembles a separation of model, view and controller responsibilities without introducing a separate framework.

The principal advantage is that individual transitions can be tested without opening the application. For instance, a test can construct a `FlightView`, apply a control or one physics step, and compare the returned structure or its fields. Drawing functions can be tested for image dimensions or expected composition. Time-dependent animation helpers accept a timestamp, allowing a test to supply a deterministic time. Download behavior can be tested with synthetic result boxes, without network access.

There is no user-written infinite recursion controlling the application. The library provides the event loop, and the top-level callbacks remain bounded by their own computations. The actual ordering and redraw frequency are controlled by `2htdp/universe`. Heavy physics, image construction or other synchronous callback work can still block event processing; the fixed timestep does not make the GUI a real-time system.

## 12. Where to read the source

| File | Main functions to examine |
| --- | --- |
| `launcher.rkt` | `choose-flight`, `back-to-menu`, `resize-simulator`, `tick-simulator`, `draw-simulator`, `FINAL-WORLD` |
| `launcher-menu.rkt` | `advance-menu`, `render-menu`, `browse-menu-map`, `select-menu-point`, `download-map`, `menu-map-tile` |
| `main.rkt` | `initial-route-flight-view`, `advance-flight`, `advance-flight-scene`, `control-flight`, `update-flight-map`, `draw-flight`, `completed-landing?` |
| `model.rkt` | `Position`, `DegreeCoordinate`, `Aircraft`, `Airframe`, their examples and configurations |
| `physics.rkt` | `step-aircraft`, `step-ground-aircraft`, `constrain-to-ground` |
| `controls.rkt` | `handle-key`, `handle-windshield-key`, `set-pitch`, `set-roll`, `set-throttle` |
| `mapping.rkt`, `map_point_picker.rkt` | Coordinate conversion, tile URLs, marker placement, map selection |
| `render.rkt`, `cockpit-instruments.rkt` | Windshield composition, instruments and viewport scaling |
| `cloud_animations.rkt`, `windshield_rain.rkt` | Tick-driven weather and windshield effects |
| `crash.rkt`, `completion.rkt` | Wall-clock-driven final scenes |
| `terrain.rkt` | Standard-branch compatibility interface (no 3D scenery) |
| `test.rkt` | Executable examples and regression tests |

## 13. Discussion summary

The simplest way to explain the program during the project discussion is: we give `big-bang` a menu as the initial world and register event handlers. Each event handler receives the current world and returns the next one. Number keys change the world from a menu to a flight; ticks advance its physics and effects; rendering produces an image from the current world; ground contact may change the world to a crash or completion scene; Escape returns to the menu or stops the loop. Network downloads run in the background, with result boxes used to pass the images to the main event loop. The whole integrated application runs inside one fullscreen world computation.

---

Documentation note: This is a supplemental internal reference, not the official PF1 developer guide (which has a 1,000-word limit). Prepared with AI assistance from the actual main design-recipe archive; the team should review and adapt it before submission. It does not certify the latest local checkout or runtime behavior, and does not cover the experimental 3D renderer internals. No source code was changed to create this document.
