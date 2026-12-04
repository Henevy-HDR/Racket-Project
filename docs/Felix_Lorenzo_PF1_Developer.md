# Developer guide

**Instrument-Based Interactive Flight Simulator**

Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

## Entry point and world state

Run `source/launcher.rkt` with Racket 9.3 and `sludges` installed. Keep the `source/` and `resources/` folders together. The launcher owns one fullscreen `big-bang` loop. Its world is a `Menu`, a `FlightView`, or a `Crash`. `tick-simulator` advances the current state every 1/30 second, and `draw-simulator` chooses its renderer. A number key calls `choose-flight` with the selected airframe and route. Escape returns to a fresh menu from flight or stops the loop from the menu.

`launcher-menu.rkt` draws the aircraft cards, map panels, and animated flybys. `advance-menu` starts the map tile download in the background. `select-menu-point` translates a click into a fraction across and down the tile. `map_point_picker.rkt` stores the two endpoints, map centre, and zoom in `PickPoints`. It converts clicks back to geographic coordinates and handles tile movement and zoom.

## Flight model and controls

`model.rkt` defines the data shared by the simulator. `Aircraft` stores the current motion and control values, and `Airframe` stores parameters for one aircraft type. Local `Position` uses metres east and north of departure. `DegreeCoordinate` stores longitude and latitude. Altitude is in metres, speeds are in metres per second, angles are in degrees, and throttle is an integer percentage.

`main.rkt` joins the subsystems. `initial-route-flight-view` creates a parked aircraft and stores its airframe, viewport, map, route, clouds, and windshield. `control-flight` applies the keyboard commands in `controls.rkt`. These functions return updated aircraft or windshield values. On the ground, `control-flight` also holds bank at zero.

`advance-flight` calls `step-ground-aircraft` or `step-aircraft` in `physics.rkt`. The airborne step computes thrust, drag, lift, and gravity, applies the stall model to lift, and integrates speed, altitude, heading, and position. The ground step keeps altitude and vertical speed at zero until the airborne calculation yields positive altitude. `advance-flight-scene` then updates scenery and the map, or switches to a `Crash` if an airborne aircraft reaches zero altitude. `crash.rkt` draws the timed animation over a frozen cockpit image. `crash-audio.rkt` starts playback once on that transition.

## Drawing and map data

- `render.rkt` composes the cockpit and windshield, converts metric readings to the display units, and scales the result to the viewport. `cockpit-instruments.rkt` draws the individual gauges, throttle, and yoke. `cloud_animations.rkt` advances and draws clouds. `windshield_rain.rkt` advances and draws water, rain streaks, and the wiper.
- `mapping.rkt` converts local distances to geographic coordinates, projects them onto Web Mercator tiles, and loads the raster image. `update-flight-map` in `main.rkt` chooses the tile and zoom, requests it in a background thread, and places the rotated aircraft marker once the image is ready. The selected arrival stays in `FlightView` for future use.
- `terrain.rkt` requests and projects near and far terrain tiles for the windshield. It projects elevation samples into triangles and draws distant geometry first. `terrain-data.rkt` decodes Mapzen Terrarium elevation PNGs and Shortbread vector features, with one background request at a time. Its in-memory tile state serves the current view and drops tiles that leave it. Terrain has no influence on flight physics. [Mapzen elevation data](https://registry.opendata.aws/terrain-tiles/) · [Elevation credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md) · [OpenStreetMap attribution](https://www.openstreetmap.org/copyright)

## Libraries and checks

- `sludges` provides signatures and typed data definitions. `2htdp/universe` runs the event loop, and `2htdp/image` builds the interface and loads raster tiles. `math`, `math/base`, and `racket/math` supply numerical helpers.
- `racket/gui/base` and `racket/class` support the fullscreen canvas and audio. `racket/promise` lets map downloads run outside the event loop. Terrain uses `net/http-client` and `openssl` for HTTPS, `racket/sandbox` to bound request time, and `racket/draw` for bitmap decoding and drawing.
- To use another Shortbread service, set `RACKET_FLIGHT_VECTOR_HOST` to its HTTPS hostname and `RACKET_FLIGHT_VECTOR_PATH` to its path prefix, with a trailing slash. The vector loader retains tiles only for the current view. The public OpenStreetMap vector service requires a local cache that honours expiry headers or keeps tiles for at least seven days. The raster service also has caching and client identification requirements. [Vector tile policy](https://operations.osmfoundation.org/policies/vector/) · [Raster tile policy](https://operations.osmfoundation.org/policies/tiles/)

Run this from the project root in a desktop session:

```sh
raco test source/test.rkt source/terrain-data.rkt source/terrain.rkt
```

`test.rkt` exercises forces, motion, controls, rendering, navigation, takeoff, crash timing, and windshield state. It uses a fixture tile to test cockpit map integration without a network request. The command also loads both terrain modules. Live downloads and crash audio playback can be checked through the launcher.
