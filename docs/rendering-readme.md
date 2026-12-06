# Rendering the cockpit and terrain

The simulator draws the windshield from a grid of real terrain elevations. `terrain-data.rkt` downloads and decodes the height samples. `terrain.rkt` turns those samples into triangles positioned around the aircraft. `render-engine.rkt` turns the triangles into a picture from the pilot's point of view. `render.rkt` combines that picture with the cockpit, instruments, map and weather.

This guide follows the current experiment checkout. The [terrain journal](terrain-journal.md) records an earlier implementation that used two terrain zoom levels and drew OpenStreetMap water, roads and runways in the windshield. The current windshield uses one elevation zoom and an illustrative colour palette. OpenStreetMap raster tiles still supply the separate cockpit map.

## 1. From a simulation tick to a cockpit frame

```mermaid
flowchart LR
    Tick["Flight tick"] --> Loader["Terrain data<br/>PNG → height grid"]
    Loader --> Terrain["Terrain<br/>Height grid → mesh"]
    Aircraft["Aircraft and departure"] --> Terrain
    Terrain --> Engine["Render engine<br/>Mesh and camera → bitmap"]
    Engine --> Frame["Cockpit frame<br/>Sky, terrain, weather and instruments"]
```

| Module | Main rendering responsibility |
| --- | --- |
| [launcher.rkt](../source/launcher.rkt) | Runs the fullscreen `big-bang` loop. `tick-simulator` advances the menu or flight scene. `draw-simulator` chooses the renderer for the current state. |
| [main.rkt](../source/main.rkt) | `advance-flight-scene` advances the aircraft and weather, then calls `update-terrain!` and `update-flight-map`. `draw-flight` uses the current aircraft, departure, viewport, map, clouds and windshield state to assemble the flight image. |
| [terrain-data.rkt](../source/terrain-data.rkt) | `request-scenery!` schedules an elevation download. `read-elevation` decodes the PNG into a numeric height grid, which `scenery-ref` makes available to terrain drawing. |
| [terrain.rkt](../source/terrain.rkt) | Chooses which tiles to request, computes the departure elevation, creates one mesh per loaded tile and passes the meshes and camera to `render-scene`. |
| [render-engine.rkt](../source/render-engine.rkt) | Transforms, clips, projects, shades and draws arbitrary indexed triangle meshes. Its inputs are Cartesian points, camera angles and a background image. |
| [render.rkt](../source/render.rkt) and [cockpit-instruments.rkt](../source/cockpit-instruments.rkt) | Build the windshield background, add weather and the cockpit, and fit the result to the window. |

The tick interval `DT` is 1/30 second. It sets the simulation timestep. Actual drawing speed depends on the work in the frame. On a normal tick, the scenery updater can start a download and return without waiting for the network. Drawing uses whichever tiles are available when it runs. If an airborne aircraft reaches the simulator's ground threshold, `main.rkt` captures the preceding flight image and [crash.rkt](../source/crash.rkt) renders the crash sequence over that snapshot.

## 2. Which tiles the aircraft needs

`Aircraft` stores its horizontal offset in metres east and north of the departure. Both the windshield and the cockpit map use `distance->degree-coord` to convert that offset to longitude and latitude. It approximates a degree of latitude as 111,320 m and scales the longitude divisor by the cosine of the departure latitude. This is a local approximation. [Coordinate conversion](../source/mapping.rkt)

`map-location` then converts longitude and latitude to **fractional Web Mercator tile coordinates**. Tile X increases eastward and tile Y increases southward. It wraps longitude over one world circumference and clamps latitude to about ±85.051128°. At zoom `z`, the grid has `2^z` tiles per side. `tile-at` uses the integer part of each coordinate as the tile address. The fractional part tells us where the aircraft or departure lies within the tile.

The current `zoom` is **12** and `render-radius` is **6**. Away from the north and south limits, `tiles-around` selects a **13 × 13** neighbourhood. The centre comes first, then offsets are visited in the order `0, -1, +1, -2, +2, …` on each axis. Heading affects the camera, while tile selection uses the full square around the aircraft. The updater requests the departure tile first so the camera can establish its altitude even if the aircraft has already moved away.

The cockpit map chooses its own zoom from the simulated altitude. Its background worker fetches a raster map image and adds a heading marker at the aircraft's position within that tile.

## 3. From a PNG to a height grid

`elevation-url` builds a Mapzen Terrarium URL in the form `…/terrarium/{zoom}/{x}/{y}.png`. The worker calls `bitmap/url` with certificate verification enabled and gives loading and decoding up to eight seconds. The decoder expects a 256 × 256 image and checks that each sampled pixel is opaque.

A Terrarium pixel encodes a height in metres as `256 × red + green + blue / 256 − 32768`. For instance, RGB `(128, 100, 128)` represents **100.5 m**. With `terrain-steps = 16`, the sample positions along each axis are `0, 16, 32, …, 240, 255`. `read-elevation` returns **289** samples, stored row by row. The index for sample column `i`, row `j` is `i + j × 17`.

The tile table holds decoded grids in memory, keyed by zoom, X and Y. While a request runs, the loader starts no second elevation request. On failure it stores a retry deadline 30 seconds in the future. `scenery-ref` returns `#false` for both missing and failed tiles. On each update the loader prunes entries outside the requested set, which includes the departure tile. An in-flight request can finish after its tile leaves that set, in which case the next update can prune the result. The loader has no persistent disk cache.

## 4. Building the terrain surface

### Tile borders and the departure elevation

A tile's last sampled pixel is 255, while its mathematical boundary is one full tile away from its start. If neighbouring meshes each used their own boundary samples, they could meet at different heights. `corner-height` makes both sides prefer the first sample of the east or south neighbour at a shared border. If that tile is unavailable, it tries the available sample on the other side. At an intersection, it applies the same preference on both axes. As neighbours load, an edge height may change to the preferred shared sample.

Each cell is split along the diagonal from its upper-left corner `a` to its lower-right corner `d`. If the other corners are `b` at upper right and `c` at lower left, the faces are `(a, b, d)` and `(a, d, c)`. `surface-height` uses this same split to interpolate inside the cell. Given the fractional position `(u, v)` within a cell, it uses the first triangle when `u ≥ v` and the second otherwise.

`departure-height` samples the surface at the selected departure once its tile becomes available. It keeps that reference by departure location, so late-arriving tiles do not shift the pilot's eye height. A different departure location resets the reference. Until an elevation reference is available, `render-terrain` returns the supplied sky image.

### Mesh geometry and colour

`make-world-position` converts each tile sample to a `Vec3`. Horizontal coordinates are local to the aircraft in east and north metres. The scale is approximately `2π × 6378137 × cos(latitude) / 2^zoom` metres per tile, evaluated at the aircraft. East/west distance takes the shortest route across the date line, and tile Y is reversed so north is positive. A vertex's Z coordinate is its decoded elevation.

`tile-mesh` creates one shared vector of vertices and a list of faces containing vertex indices. Each loaded tile contributes **289 vertices and 512 triangular faces** before clipping. Both triangles in a cell use one RGB colour based on the average of its four elevations. The palette blends between lowland, alpine, rock and snow colours, with transitions across 500, 1,800, 2,800 and 3,600 m. A signed height difference between corners `b` and `c` shifts the colour channels by up to 30 units for approximate slope shading. The colours represent elevation and slope, so green and white pixels should be read as palette choices.

## 5. From a triangle to screen pixels

1. **Place the eye.** `aircraft-camera` puts it at horizontal position `(0, 0)` and vertical position `departure elevation + simulated altitude + 2 m`. Heading, pitch and roll come from `Aircraft`. The simulator still uses its flat-ground rule for takeoff and crashes, so displayed hills do not affect collisions.
2. **Transform the vertices.** `camera-transform` subtracts the eye position, then applies heading in the horizontal plane, pitch in the vertical plane and roll around the view direction. The result is a point with screen-right X, screen-up Y and forward depth, all still in metres. At heading 0°, a point due north is in front. At heading 90°, a point due east is in front. `mesh-pieces` transforms each shared vertex once per mesh and then looks up the three vertices of each face.
3. **Clip against the near plane.** Points at depth **3 m** or farther are inside. A triangle entirely behind that plane is discarded. For an edge crossing the plane, `crossing` interpolates its position using `t = (3 − depthA) / (depthB − depthA)`. A triangle can become a four-vertex polygon. Clipping before projection avoids dividing by zero or projecting points from behind the camera.
4. **Project into the windshield image.** The engine uses a **960 × 540** image, focal length **300 px**, and projection centre **(480, 140)**. For a camera-space point `(x, y, depth)`, the pixel is `(480 + 300 × x / depth, 140 − 300 × y / depth)`. The minus sign converts camera-up to image rows that increase downward. A point 10 m right and 100 m ahead at eye height lands at `(510, 140)`. The engine drops polygons lying entirely beyond any one image edge.
5. **Apply haze and draw.** `visible-piece` assigns each projected polygon the average depth of its clipped vertices. `fog-color` blends its RGB colour toward `(175, 199, 208)` by `min(0.85, depth / fog-distance)`. The current `fog-distance` is **220,000 m**. Finally, `render-scene` sorts polygons from far to near and fills them into a transparent bitmap. This is the painter's algorithm. A single average depth can give the wrong order where polygons intersect or extend across large depth ranges.

## 6. What runs in parallel

The download worker and the rendering pool do different jobs. Downloads fill the elevation table in the background. For each frame, `terrain.rkt` constructs the loaded tiles’ meshes on the calling thread. With more than one mesh and a pool available, `collect-pieces` submits one job per mesh. The jobs transform, clip, project and shade faces. They return coordinates, depths and RGB values. The engine waits for their results in mesh order to preserve the order of equal-depth faces.

The current pool is configured for **64 workers**. Setting `render-workers` to `1` uses the serial path. Empty and single-mesh scenes also use the serial path. The calling thread does the global depth sort, owns the bitmap drawing context and paints the result. At a fully loaded radius of six, the engine receives up to **86,528 faces** before clipping. Increasing the radius raises the number of meshes, faces and downloads together. Increasing the zoom makes individual tiles cover fewer metres, so the same radius spans a smaller geographic area.

## 7. Compositing and checking the result

`render-windshield` chooses a clear or cloudy sky image, puts the animated clouds over it and passes that background to terrain rendering. The terrain bitmap covers the background where polygons were drawn. Rain streaks go over the outdoor image, followed by water on the glass and the wipers. `compose-cockpit-over` places the frame, gauges, yoke and map over that completed windshield. Then `render-cockpit-over-to-fit` scales and centres the cockpit as one image, preserving its aspect ratio. `render-scenery-credit` adds attribution at the bottom right when the departure elevation is available. [Windshield and viewport composition](../source/render.rkt)

Run the checks from the project root in a desktop session.

```sh
raco test source/test.rkt source/terrain-data.rkt source/terrain.rkt source/render-engine.rkt
```

The rendering checks exercise an embedded Terrarium PNG, tile selection and wrapping, projection, near-plane clipping, camera rotation, palette blending, rendering an isolated triangle and comparing serial and parallel results. This suite uses local fixtures for these checks. Live download behaviour and visual frame rate need a separate run through the launcher. The 6 December 2026 run passed the rendering checks and reported one failure out of 312 in the cruise-level physics check, which produced a `+nan.0` airspeed. [Rendering and physics checks](../source/test.rkt)

| What you see | Where to look first |
| --- | --- |
| Sky with no ground | Check whether `scenery-ref` has the departure tile and `departure-height` has a numeric reference. |
| Ground ends in a straight line | Check which tiles in `tiles-around` have finished loading and how much ground the current radius covers. |
| A seam between loaded tiles | Compare the border offsets in `edge-samples` and the sample chosen by `corner-height` from each side. |
| Ground tilts or moves in the wrong direction | Check the axes and angle order in `camera-transform` before changing tile coordinates. |
| Correct terrain behind a misplaced instrument | Check the anchor positions and scaling in `compose-cockpit-over` and `render-cockpit-over-to-fit`. |
