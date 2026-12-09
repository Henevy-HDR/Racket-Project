# Developer Docs

**Instrument-Based Interactive Flight Simulator**  
Programming Fundamentals 1  Fall 2026  Università della Svizzera italiana  
**Authors:** Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

## 1. Overview and architecture

The simulator is launched by `launcher.rkt` to select initial settings and operated by `main.rkt` during flight. The source files separate application logic, aircraft physics, geographical mapping, graphics and animations. Modules exchange shared data and images.

A single fullscreen `big-bang` loop starts with a `Menu`. Selecting an aircraft creates a `FlightView`. Each tick advances the current world at a nominal 30 Hz; keyboard and mouse handlers update state, while drawing functions return images. An unsafe touchdown creates a `Crash`; a safe touchdown within 500 metres of the destination creates a `Completion`. Escape returns to the menu or exits the application.

## 2. Application logic

### `launcher.rkt` and `simulator.rkt`

`launcher.rkt` is the entry point and only declares `big-bang`; its handlers live in `simulator.rkt` so they can be tested. `tick-simulator` and `draw-simulator` dispatch events to the appropriate scene. Mouse clicks call `select-menu-point` in `launcher-menu.rkt`. Number keys invoke `choose-flight`, which uses `airframe-for-key` and `initial-route-flight-view` to select an aircraft and start the flight.

### `launcher-menu.rkt`

Manages aircraft selection, animated flybys and two map panels. `select-menu-point` converts screen coordinates into tile fractions and calls the picker's `handle-mouse`. `browse-menu-map` delegates navigation; `advance-menu` updates animations and map requests; `render-menu` draws the interface.

### `main.rkt`

Defines `FlightView`, containing aircraft, airframe, viewport, grounded status, map request, map image, route and weather states. `advance-flight-scene` calls `advance-flight` to apply physics and handle touchdown, then selects normal flight, crash or completion. `update-flight-map` prepares the cockpit map; `draw-flight` passes the current aircraft, weather and map to `render.rkt`.

### `model.rkt`

Defines shared data types. `Aircraft` holds changing flight state, including position, altitude, airspeed, heading, attitude, vertical speed and throttle. `Airframe` holds aircraft parameters such as mass, maximum thrust and wing area. `Position` stores local offsets in metres; `DegreeCoordinate` stores longitude and latitude.

### `physics.rkt`

`step-aircraft` calculates thrust, drag, lift and gravity, then uses the resulting accelerations to update velocity, altitude, heading and position. `step-ground-aircraft` constrains the aircraft to ground level until it gains altitude with the nose raised. The simulator assumes flat ground.

### `controls.rkt`

`handle-key` adjusts pitch, roll and throttle; `with-controls` constructs an updated aircraft while preserving its motion. `handle-windshield-key` toggles the wipers with **V**.

## 3. Mapping and route selection

### `mapping.rkt`

`distance->degree-coord` converts local displacement into geographical coordinates. `coordinates->tile-columns` identifies a Web Mercator tile; `get-url` assembles its OpenStreetMap URL. `deg-coordinates->tile` downloads the image, `get-tile-pixel-remainder` calculates a point's offset within the 256 × 256 pixel tile, and `add-marker-to-map` places the rotated aircraft marker. `altitude->zoom` adjusts zoom using simulated altitude. `distance-to-point` calculates great-circle distance in metres; `has-aircraft-arrived?` checks whether a point lies within the destination radius.

### `map-point-picker.rkt`

Manages independent departure and destination selections, map centers and zoom levels. `handle-mouse` converts a clicked tile position into geographical coordinates. `handle-key` uses `move-view` and `shift-point` to pan with the arrow keys and change zoom with **+/-** (0–19). The center can move without changing the selected endpoint. Pressing **C** switches the map controlled by the keyboard.

### Asynchronous map downloads

Both menu and cockpit download tiles using `delay/thread` so network requests do not deliberately block the event loop. The menu tracks separate promises, checking `promise-forced?` before `force`; failed requests yield `#false`. The cockpit tracks a tile URL and a result box populated by `set-box!`, read with `unbox`. Tiles are reused until location or zoom requires another tile. Unavailable images display placeholders.

## 4. Graphics and animations

### `render.rkt`

Combines sky, clouds, rain streaks and windshield effects through `render-windshield`. `render-cockpit-over` renders instruments and the prepared map over this background. `render-cockpit-over-to-fit` scales the 960 × 540 cockpit uniformly to fit the viewport. Physics retains SI units; rendering converts readings to aviation display units.

### `cockpit-instruments.rkt`

Defines cockpit artwork and functions drawing instruments from current flight values. `render-yoke` rotates the wheel; `render-throttle` positions its handle. `render-compass`, `render-altimeter`, `render-airspeed` and `render-vspeed` update readings; `render-horizon` displays pitch and roll. `compose-cockpit-over` positions instrument images, cockpit frame and supplied map. Rendering does not modify aircraft state.

### `cloud-animations.rkt`

`start-cloud-world` initializes the animation state. `cloud-animation-tick` advances existing clouds and spawns groups at random intervals. Groups contain one cloud or two matching clouds, growing as they move outward. `draw-cloud-layer` produces the cloud image; `run-cloud-animation` starts a standalone preview.

### `windshield-rain.rkt`

`start-windshield` initializes rain state. `windshield-tick` moves, creates and removes droplets and applies wiper clearing. `windshield-key` handles controls. `draw-windshield-and-drop` draws droplets and wipers; `draw-windshield` adds the cloudy sky and rain streaks for the standalone preview started by `run-windshield`.

### Ending scenes

- `crash.rkt`: `advance-crash` and `draw-crash` animate impact over the frozen cockpit and display game over.
- `completion.rkt`: `start-completion`, `advance-completion` and `draw-completion` manage the successful-landing celebration and fireworks.
- `crash-audio.rkt` and `completion-audio.rkt`: start bundled crash and victory audio asynchronously on scene transitions.
- `terrain.rkt`: placeholder interface for 3D scenery; returns the sky unchanged and performs no elevation downloads.

## 5. Testing

`test.rkt` collects automated checks for physics, controls, mapping, landing, rendering and scene transitions. `windshield-rain.rkt` and `map-point-picker.rkt` also keep a few local examples. `check-expect` compares expected results; `check-within` permits numerical tolerances. Offline map fixtures support repeatable checks without network downloads. Run `raco test source/test.rkt` from the repository root.

## 6. Libraries and language

| Library | Purpose |
| --- | --- |
| `2htdp/image` | Image construction, rotation, scaling, composition and tile loading (`bitmap/url`). |
| `2htdp/universe` | `big-bang`, keyboard and mouse events, fullscreen display. |
| `math`, `math/base` | Aerodynamic and geographical calculations. |
| `sludges` | Course support library for typed signatures and data definitions. |
| `racket/promise` | Asynchronous tile downloads. |
| `racket/gui/base`, `racket/runtime-path` | Audio playback and resource paths. |
| `racket/base` (only `with-handlers`, `exn:fail?`, `getenv`, `displayln`) | Catching failed menu downloads; optional live-map tests. |
| `racket/private/reqprov`, `rackunit` | Selective imports and access to private functions for testing. |

The project uses Racket 9.3 [CS], primarily Advanced Student Language (ASL). `physics.rkt` and `render.rkt` use Intermediate Student with Lambda (ISL+). Both use the course Sludges support library.
