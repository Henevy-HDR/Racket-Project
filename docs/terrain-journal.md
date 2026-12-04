# Terrain developer guide

The terrain renderer turns downloaded height samples and map features into a 960 × 540 image seen through the cockpit windshield. It follows the aircraft’s position, heading, pitch, and roll. The physics still uses a flat ground plane at zero simulated altitude. Terrain elevations affect the view, including the apparent height of the pilot’s eye.

[Architecture](#1-architecture-and-frame-flow) · [Coordinates and tiles](#2-coordinates-and-tile-selection) · [Downloads and decoding](#3-downloading-and-decoding-tiles) · [Terrain mesh](#4-building-the-terrain-mesh) · [Camera and drawing](#5-from-world-coordinates-to-the-windshield) · [Debugging and checks](#6-debugging-and-checking-changes) · [Original development journal](#terrain-development-journal)

## 1. Architecture and frame flow

| File | Responsibility | Entry points used here |
| --- | --- | --- |
| [`main.rkt`](../source/main.rkt) | Supplies the latest aircraft and departure point to terrain. | `advance-flight-scene`, `draw-flight` |
| [`terrain.rkt`](../source/terrain.rkt) | Chooses tiles, builds and projects terrain geometry, and paints the result. | `update-terrain!`, `render-terrain`, `terrain-ready?` |
| [`terrain-data.rkt`](../source/terrain-data.rkt) | Downloads two tile formats, decodes them, and stores the data available to draw. | `request-scenery!`, `scenery-ref`, `read-elevation`, `read-features` |
| [`render.rkt`](../source/render.rkt) | Assembles the windshield and cockpit image and adds the scenery credits. | `render-windshield`, `render-cockpit-over-to-fit`, `render-scenery-credit` |
| [`model.rkt`](../source/model.rkt) | Defines the shared aircraft, local position, and geographic departure coordinate. | `Aircraft`, `Position`, `DegreeCoordinate` |

```mermaid
flowchart TD
    T["Flight tick: updated aircraft and departure"] --> U["update-terrain!: ordered tile keys"]
    U --> W["request-scenery!: background worker"]
    W --> C["In-memory elevation grids and features"]
    D["Draw callback: current aircraft, departure, and sky"] --> R["render-terrain"]
    C --> R
    R --> P["Mesh → camera → clipped geometry → bitmap"]
    P --> F["Windshield effects → instruments → fullscreen image"]
```

A live flight tick first computes the next aircraft. If the scene continues, `advance-flight-scene` calls `update-terrain!` with that aircraft. The call passes tile priorities to the loader and can start the next request if the worker is idle. The same tick also updates the cockpit map, which uses a ready-made PNG and marker. The windshield uses elevation samples and vector geometry to build its image. [Flight tick and cockpit map](../source/main.rkt#L134-L198)

The draw callback builds the sky with its cloud layer and passes it into `render-terrain(plane, departure, sky)`. The renderer reads whichever scenery tiles have arrived and overlays a terrain bitmap on that background. It returns the supplied background while the departure height is missing. `render-windshield` then draws rain streaks and water effects, after which the cockpit frame and gauges are composited and fit to the fullscreen viewport. `terrain-ready?` checks for a numeric departure height and controls whether the combined scenery attribution is shown. A true result means there is a camera height reference. Other tiles can still be loading. [Windshield and attribution](../source/render.rkt#L68-L100) · [Terrain entry points](../source/terrain.rkt#L441-L459)

## 2. Coordinates and tile selection

The renderer crosses several coordinate systems. Checking which one a value belongs to makes the code easier to trace.

| Representation | Units and direction | Where it is used |
| --- | --- | --- |
| Aircraft `Position` | Metres east and north of departure. | Input to `plane-location`. |
| `DegreeCoordinate` | Longitude and latitude in degrees. | Geographic departure. |
| `location(x, y)` | Normalized Web Mercator world coordinates. X increases east and Y increases south. | `departure-location`, `tile-at`, `make-camera`. |
| `tile(zoom, x, y)` | Integer zoom, column, and row. | Tile selection and cache keys. |
| Point within a tile | Fraction across and down the tile, measured from its northwest corner. Vector paths may extend slightly beyond the tile. | Height lookups and feature geometry. |
| `vertex(x, y, depth)` | Metres to the right, up, and ahead of the pilot’s eye. | Camera transformation and near-plane clipping. |
| Screen point | Pixel coordinates from the top-left, with positive Y down. | Projected triangle and road drawing. |

`departure-location` converts longitude linearly to world X and uses the Web Mercator formula to calculate Y from latitude. `map-scale` approximates metres per world unit around that latitude using the equatorial circumference times the cosine of the departure latitude. This factor stays fixed throughout the flight. `plane-location` divides the plane’s local offsets by that factor, adds the east offset to departure X, and subtracts the north offset from departure Y. The approximation is useful around departure. On a long flight, it does not adjust the scale as latitude changes. [Map projection and aircraft position](../source/terrain.rkt#L93-L124)

At zoom `z`, there are `2^z` columns and rows. `tile-at` takes `floor(world-x × 2^z)` and `floor(world-y × 2^z)`. `tile-point` does the reverse for a fractional point `(u, v)` in that tile, returning `((column + u) / 2^z, (row + v) / 2^z)`. `tiles-around` finds the current tile and enumerates a square neighbourhood. Reach 1 selects 9 tiles and reach 2 selects 25. The centre tile appears first. The remaining order comes from the row and column offsets, each sorted by absolute value. [Tile conversion and neighbourhood](../source/terrain.rkt#L127-L153)

The detailed layer uses zoom 12 around the plane. The coarse layer uses zoom 10 so each tile covers four times the width and height of a detailed tile. Both currently use a 3 × 3 neighbourhood. Only the coarse layer’s drawing reach is controlled by `render-distance`. `update-terrain!` orders requests like this:

1. Zoom-12 elevation at the departure, which supplies the camera’s reference height.
2. The central 3 × 3 block of zoom-10 elevation around the aircraft.
3. Zoom-12 elevation around the aircraft.
4. Zoom-12 water and road features around the aircraft.
5. Coarse elevation out to `render-distance`. With reach 1, these are duplicate keys from step 2.

The list expresses priorities on each flight tick. A request already running finishes or times out before another starts. [Tile constants](../source/terrain.rkt#L43-L62) · [Request order](../source/terrain.rkt#L155-L173)

## 3. Downloading and decoding tiles

### Requests and cache state

A request key is a pair `(layer . tile)` whose layer is `'elevation` or `'features`. One tile can therefore have a loaded elevation grid and still be waiting for water and roads. The `tiles` hash stores either a completed result or a retry timestamp for that key. The `loading` variable holds the one request in progress, or false when the worker is idle.

`request-scenery!` discards entries outside the desired set, then finds the first desired key that is missing or eligible for retry. If no request is running, it gives that key to a new thread. The thread stores the result and clears `loading`. `fetch-tile` bounds download and decoding work to eight seconds. It converts an exception into a retry timestamp 30 seconds after the failure. `scenery-ref` returns false for a missing key or a retry timestamp, which keeps those bookkeeping values out of the drawing code. The cache is process-local, and a request still in flight can finish after the aircraft has moved away. The next update removes its entry if the key is outside the current view. [Worker and cache](../source/terrain-data.rkt#L284-L329)

`load-tile` chooses the format by layer. Elevation uses the Mapzen Terrarium PNG paths on S3. Features use Shortbread vector tile paths, defaulting to `vector.openstreetmap.org` with the `/shortbread_v1/` prefix. `RACKET_FLIGHT_VECTOR_HOST` and `RACKET_FLIGHT_VECTOR_PATH` override that hostname and path prefix. `download` uses HTTPS certificate verification, sends the simulator’s User-Agent, and requires an HTTP 200 response. Current-view retention is a memory policy. The loader does not use HTTP expiry headers to implement a persistent provider cache. [Download configuration](../source/terrain-data.rkt#L256-L282)

### Elevation PNG → height grid

`read-elevation` opens the PNG bytes as a bitmap and uses `bitmap-samples` to read its ARGB pixel values in row-major order. The Terrarium format stores the elevation in its colour channels:

```text
elevation in metres = 256 × red + green + blue / 256 − 32768

RGB (128, 100, 128) → 100.5 m
```

The mesh uses 16 cells on each axis. The decoder samples pixel positions `0, 16, 32, …, 240, 255` along both axes, giving a vector of 17 × 17 corner heights in metres above sea level. Alpha plays no role in the height calculation. `grid-ref(grid, i, j)` later reads corner column `i`, row `j` at offset `i + 17j`. Pixel 255 is the last sample inside the tile, which is why the eastern and southern mesh boundaries sometimes take a neighbouring tile’s sample. [PNG decoding](../source/terrain-data.rkt#L65-L92) · [Grid lookup](../source/terrain.rkt#L176-L183)

### Vector tile → paths and water coverage

`read-features` reads the tile’s protobuf messages and visits the supported layers. `varint` decodes integers in successive seven-bit chunks, and `fields` extracts the field number, wire type, and stored value. `layer-shapes` visits `ocean`, `water_polygons`, `streets`, and `street_polygons`. It reads each layer’s feature records, tag dictionaries, and coordinate extent, using 4096 for an omitted extent. The geometry decoder follows move and line commands, applying signed zigzag-decoded deltas to a running cursor. It divides each coordinate by the layer extent to put the result in the same tile-relative coordinates used by the height grid. Polygon contours are closed when filled or when converted to an outline path. [Protobuf fields and geometry](../source/terrain-data.rkt#L114-L196) · [Layer and tag interpretation](../source/terrain-data.rkt#L198-L253)

The decoded `features` value contains two things:

- **Water mask.** Ocean and water polygons become filled paths on a 128 × 128 temporary bitmap. The odd-even fill rule allows holes, such as an island inside a lake. `water-cells` samples the centre of each mesh cell and marks it as water when the sampled alpha exceeds 127. This yields 256 boolean values, so the shoreline follows cell boundaries.
- **Road paths.** Supported major roads, ramps, runways, and taxiways become `road(points, runway?)` values. Tunnel features and glacier polygons are excluded in their respective layer filters. Runway paths receive a flag used later to draw them wider and darker.

Water affects the colour of the ground mesh. The height grid supplies the elevation for the water-coloured triangles as well as the land-coloured ones. [Water rasterization](../source/terrain-data.rkt#L94-L111) · [Feature selection](../source/terrain-data.rkt#L198-L253)

## 4. Building the terrain mesh

`draw-scenery` collects the loaded detailed and coarse elevation tiles. For each tile, `tile-pieces` creates its corner heights, projects the corners into camera space, and converts each retained mesh cell into two triangles. One full 16 × 16 tile starts with at most 512 ground triangles. Road segments are added where vector features are available. [Mesh and feature construction](../source/terrain.rkt#L374-L416) · [Tile collection](../source/terrain.rkt#L420-L437)

### Overlap and seams

- **Remove duplicate ground.** `covered?` checks the centre of a coarse cell. If a loaded detailed tile covers that point, the coarse cell is omitted. The grids align at these zoom levels, so the check works at the cell level. As detailed elevations arrive, they replace the coarse surface under them.
- **Join boundaries.** `vertex-height` keeps each tile’s own samples in the interior. Where detailed terrain meets coarse terrain, it asks for the interpolated coarse height at the edge. Other shared edges use the same-zoom tile that owns the boundary point. If that required data is missing, the function uses the tile’s own sample for now.
- **Identify corners correctly.** `inside-detail?` looks a tiny distance in each of four diagonal directions. A point exactly at a tile corner is considered fully inside the detailed coverage only if all touching detailed tiles are loaded. [Overlap and seam rules](../source/terrain.rkt#L224-L267)

### Place features on the ground

A cell with corners `a` northwest, `b` northeast, `c` southwest, and `d` southeast is split along `a–d`. For fractions `u` east and `v` south within the cell, `surface-height` uses the matching triangular plane:

```text
u ≥ v: height = (1 − u)a + (u − v)b + vd   [triangle a–b–d]
u < v: height = (1 − v)a + (v − u)c + ud   [triangle a–d–c]
```

The height lookup at departure uses this interpolation. For roads, `tile-pieces` uses it to lift each path vertex 1.5 m above the sampled surface and joins successive vertices with lines. Roads and taxiways are tan with a one-pixel pen. Runways are dark grey with a three-pixel pen. Road vertices use the original tile grid, so the height can differ slightly from the seam-adjusted mesh at an edge. Roads are drawn as lines across their source path vertices. There is no further subdivision at the mesh cell boundaries. [Height interpolation](../source/terrain.rkt#L185-L222) · [Road construction](../source/terrain.rkt#L401-L416)

## 5. From world coordinates to the windshield

### Camera transformation

`make-camera(plane, departure, ground)` returns a function that converts a normalized map point and its elevation into a camera-space `vertex`. The camera’s elevation is **departure ground height + aircraft altitude + 2 m**. For example, at a 400 m departure and a 100 m simulated altitude, the camera is 502 m above sea level. It subtracts the aircraft’s map position from the point, converts the difference to east and north metres, and subtracts the camera elevation from the point elevation.

The rotation helper turns a pair of axes using sine and cosine. The camera applies three such transformations, in order:

1. **Heading** turns `(east, north)` into `(right, ahead)`. At heading zero, north is forward. At heading 90°, east is forward.
2. **Pitch** turns `(height-relative-to-eye, ahead)` into `(up, depth)`.
3. **Roll** turns `(right, up)` into the final camera X and Y. Forward depth carries through from the pitch step. [Camera implementation](../source/terrain.rkt#L270-L299)

### Near-plane clipping, then perspective

`clip` walks the edges of each shape before dividing by depth. A vertex is in front if its depth is at least 3 m. If both ends of an edge are in front, it keeps the end vertex. If only one side is in front, it inserts the point where the edge crosses depth 3 and keeps the front portion. If both are behind, nothing from that edge survives. `crossing` calculates the intersection using the fractional distance along the edge:

```text
t = (3 − depth_a) / (depth_b − depth_a)
point on the plane = a + t × (b − a)
```

The remaining vertices go to `project`, which applies a focal length of 550 pixels, a horizontal centre of 480, and a level horizon row of 148:

```text
screen x = 480 + 550 × camera_x / depth
screen y = 148 − 550 × camera_y / depth
```

At camera position `(20, −10, 100)` the pixel is `(590, 203)`. At `(20, −10, 200)` it is `(535, 175.5)`. The offsets from the centre and horizon halve when depth doubles. `visible-piece` discards empty shapes and shapes lying entirely on one side of the viewport. It stores the projected points together with mean clipped depth, colour, and optional line width. [Clipping and projection](../source/terrain.rkt#L301-L357)

### Paint and composite

`draw-scenery` sorts by mean depth and paints the farthest pieces first. Filled ground pieces get an outline in the same colour to cover thin gaps at triangle edges. Land colour varies with the slope between opposite cell corners. Water uses a blue-grey base. Both ground colours blend toward a haze colour by `min(0.78, depth / 22000)`, reaching the cap at about 17.2 km. Roads use their fixed pen colours.

This painter’s algorithm compares whole pieces by mean depth, so pieces spanning overlapping depths can sometimes draw out of order. Each draw rebuilds the scenery bitmap from the loaded tiles and the current camera. The transparent bitmap goes over the cloud and sky image. [Shading and paint order](../source/terrain.rkt#L359-L438)

## 6. Debugging and checking changes

| What you see | Where to start |
| --- | --- |
| Sky and clouds, but no ground | Check `departure-height` and the departure’s zoom-12 elevation request. That height is the first gate in `render-terrain`. |
| Ground appears, but there are no roads or water | Check the separate zoom-12 features requests. Missing features leave the elevation mesh drawable. The coarse layer requests elevation only. |
| Cracks or changes in elevation where detail arrives | Trace `vertex-height` at the shared boundary and `covered?` for the coarse cell underneath. Check whether the required neighbouring tile is already loaded. |
| Roads hover near a seam | Compare the raw-tile interpolation in `road-pieces` with the edge height selected for the terrain triangles. |
| Geometry jumps through the camera | Check the input to `clip`. `project` assumes it receives vertices at or beyond the near plane. |
| Drawing gets slower after widening the view | `render-distance` grows coarse tile count quadratically. Reach 1, 2, and 3 give 9, 25, and 49 coarse tiles. Compare frame time before and after with the same aircraft position and loaded data. |

For a module load check, run this from the repository root:

```sh
raco test source/terrain-data.rkt source/terrain.rkt
```

That command checks that the terrain modules load. The offline results in the journal came from a separate temporary harness that supplied synthetic PNG, vector, and height-grid data. It exercised the decoders, interpolation, clipping, projection, and rendering without tile-service requests. The [journal](#terrain-development-journal) records the two implementation commits and what was checked.

---

# Terrain development journal

The terrain work landed in two commits on 4 December 2026. This is a retrospective from the commits and the current source, with a few small calculations checked against the code.

## First pass · Getting scenery into the cockpit

Commit `5a7c4cb` introduced the windshield terrain. The cockpit already had a square map with an aircraft marker. The new view needed hills seen at the right angle, roads lying on those hills, and distant ground shrinking as the aircraft moves or turns.

That work split across two files. [`terrain-data.rkt`](../source/terrain-data.rkt) fetches and decodes elevation and map features. [`terrain.rkt`](../source/terrain.rkt) decides which tiles are needed and turns the available data into something the pilot can see. On a normal flight tick, `main.rkt` calls `update-terrain!` with the new aircraft and its departure point. When drawing, `render.rkt` calls `render-terrain` with the current aircraft, departure, and sky image. The download worker and the image renderer can therefore make progress separately. [Flight tick](../source/main.rkt#L185-L198) · [Windshield composition](../source/render.rkt#L68-L76)

### The first problem was placing the aircraft on the map

The flight model measures position in metres east and north of departure. Tiles are indexed on a normalized Web Mercator map, so the renderer has to move between these two coordinate systems. `departure-location` projects the departure longitude and latitude onto that map. `map-scale` estimates how many metres one full map unit covers at the departure latitude. `plane-location` adds the aircraft’s east displacement divided by that scale and subtracts its north displacement divided by the same scale, because map rows increase toward the south. The scale stays fixed for the flight, so this is a local approximation.

At zoom `z`, the map has `2^z` tiles along each side. `tile-at` multiplies the normalized map coordinates by that count and takes the integer parts by flooring. `tile-point` goes back the other way. Given a tile and a fractional location inside it, it returns the corresponding point on the full map. Those fractional locations also let the renderer put a height sample, a road vertex, and a water cell in the same place. [Map coordinates and tile conversion](../source/terrain.rkt#L93-L153)

### The second problem was getting useful data early

The first height the renderer needs is the ground elevation at departure. The simulator starts at zero altitude, which here means zero above the departure elevation. If departure is 400 m above sea level and the aircraft is at 100 m in the simulation, the camera sits at `400 + 100 + 2 = 502 m` above sea level. The last two metres put the eye above the aircraft’s reference altitude. While departure elevation is missing, `render-terrain` returns the sky it was given. Once the height is available, it draws whichever surrounding tiles have loaded. [Camera height](../source/terrain.rkt#L280-L299) · [Render entry points](../source/terrain.rkt#L441-L459)

A request key pairs a tile with a layer, either elevation or features. `request-scenery!` keeps an in-memory table of the current view and starts one background download at a time. Each tick supplies a prioritised list. If a request fails or exceeds its eight-second limit, its table entry becomes a retry time 30 seconds in the future. `scenery-ref` returns false for missing or retrying tiles, so the drawing code can keep using the data it already has. Tiles outside the current request list are dropped, meaning a revisit can require another download. [Download and retry logic](../source/terrain-data.rkt#L256-L329)

### The two data formats needed different treatment

**Elevation.** A Mapzen Terrarium tile is a 256 × 256 PNG whose colours encode height. `read-elevation` decodes each selected pixel as `256 × red + green + blue / 256 − 32768` metres. For example, RGB `(128, 100, 128)` represents 100.5 m. The code samples pixel positions `0, 16, 32, …, 240, 255` on both axes. The result is a row-major vector of 289 heights, which supplies the 17 × 17 corners of a 16 × 16 cell mesh. Pixel 255 is the last available sample, so shared edges sometimes need a height from the neighbouring tile. [Elevation decoder](../source/terrain-data.rkt#L69-L92)

**Water and streets.** The Shortbread vector tile carries geometry and tags. `varint` reads integers stored across one or more bytes, and `fields` splits a protobuf message into numbered fields. `layer-shapes` reads only the layers the renderer uses. Its geometry decoder keeps a running cursor and adds each point’s signed delta. A move starts a new path, a line extends it, and area outlines are closed for drawing. Coordinates are divided by the layer extent, typically 4096, to express them as fractions of a tile. Water polygons are painted onto a small bitmap and sampled at each mesh cell’s centre. The output is a 16 × 16 boolean mask. Roads, taxiways, and runways stay as paths so the renderer can trace them across the ground. [Water mask](../source/terrain-data.rkt#L94-L111) · [Vector decoding and feature selection](../source/terrain-data.rkt#L114-L253)

### Turning a patch of heights into a surface

`tile-pieces` splits each grid cell into two triangles along the northwest-to-southeast diagonal. This gives each triangle one flat surface between its three sampled heights. `surface-height` uses the same diagonal when it looks up the height at any point within the cell. That matters for roads. If its interpolation used a different shape from the rendered mesh, a road could disappear into the ground or float above it.

Here is one cell with four corner heights in metres:

```text
a = 100 ───── b = 120
    │  ╲          │
    │     ╲       │
c = 110 ───── d = 140
```

At `u = 0.75` east and `v = 0.25` south within the cell, the point lies in triangle `a–b–d`. Its height is `(1 − u) × a + (u − v) × b + v × d`, or `25 + 60 + 35 = 120 m`. A point on the other side of the diagonal uses `a–d–c`. Road vertices are drawn 1.5 m above their interpolated heights, with ordinary road lines one pixel wide and runways three pixels wide. The road lookup uses the tile’s raw height grid. Near an edge where the ground mesh has been adjusted, a road and the rendered surface can therefore disagree slightly. [Height interpolation](../source/terrain.rkt#L178-L222) · [Triangle and road construction](../source/terrain.rkt#L374-L416)

### Tile edges were a separate problem

The terrain uses zoom 12 nearby and zoom 10 farther away. A coarse tile spans four detailed tiles in each direction, so drawing both meshes in the same place would overlap the ground. `covered?` checks the centre of each coarse cell and skips it if a loaded detailed tile covers that point. As detailed tiles arrive, they replace the corresponding coarse cells.

`vertex-height` handles the seams. Interior vertices keep their own samples. A boundary between detailed and coarse ground uses the interpolated coarse height when that data is available. Other edges look up the point in the same-zoom tile that owns it, so both sides can use the same height. If the required tile has yet to arrive, the renderer uses the local sample. One subtlety in `inside-detail?` is that a point can touch more than one tile at an edge or corner. It checks four tiny diagonal offsets to see whether all touching tiles are present. [Seam handling and overlap](../source/terrain.rkt#L224-L267)

### From a point on the ground to a pixel

`make-camera` starts with a map point and a height above sea level. It measures the point east and north of the aircraft and computes its height relative to the pilot’s eye. It then rotates in three steps. Heading turns east and north into right and forward. Pitch turns vertical offset and forward distance into camera up and depth. Roll rotates right and up together. The result is a `vertex(x, y, depth)` in metres relative to the camera.

Projection divides by depth, so there is a separate step before the divide. `clip` trims each shape at a plane three metres ahead of the eye. If an edge crosses that plane, `crossing` interpolates a replacement vertex exactly on it. A triangle entirely behind the plane disappears. A triangle straddling it can survive as a smaller polygon. Afterwards, `project` uses the centre column, a horizon row of 148, and a focal length of 550 pixels on a 960 × 540 image:

```text
screen x = 480 + 550 × right / depth
screen y = 148 − 550 × up    / depth
```

For a vertex 20 m right, 10 m below the eye, and 100 m in front, the screen position is `(590, 203)`. At 200 m depth the same lateral and vertical offsets give `(535, 175.5)`. Doubling depth halves the pixel offset from `(480, 148)`. After projection, `visible-piece` also discards shapes wholly beyond one side of the image. [Camera, clipping, and projection](../source/terrain.rkt#L272-L357)

### The last step was deciding what covers what

`draw-scenery` sorts each surviving triangle or road segment by the average depth of its clipped vertices. It paints the farthest pieces first onto a transparent bitmap, so nearer ground covers distant ground. This painter’s algorithm is simple to implement with `racket/draw`. Average depth is an approximation, so pieces with overlapping depth ranges can still sort incorrectly.

Water gets a blue-grey base colour. Land shading comes from the height difference between opposite corners of the cell, and distance blends the ground colour toward haze. The renderer uses a one-pixel outline in the same colour as each triangle to cover thin gaps between painted shapes. Back in the cockpit, the bitmap is overlaid on the cloud and sky background, rain effects are drawn over that view, and the cockpit frame and instruments go on top. [Colours and painting](../source/terrain.rkt#L359-L438) · [Windshield composition](../source/render.rkt#L68-L76)

## Second pass · Making the horizon reach adjustable

Commit `ddf2ec7` replaced the fixed tile neighbourhood in `tiles-around` with a `reach` argument. The near layer still uses reach 1, or a 3 × 3 block. The far layer uses `render-distance`, which also defaults to 1 in this checkout. Reach 2 would increase that layer to 25 tiles and reach 3 to 49. Each tile has up to 512 candidate ground triangles before removing covered or invisible cells. Extending the horizon increases geometry work as well as downloads, and the commit does not contain a frame-rate measurement.

The update also put requests in an explicit order. It asks for the departure elevation first, the central 3 × 3 coarse elevation block second, then nearby detailed elevations, followed by their water and road features. Additional coarse elevation tiles come last if the configured reach extends beyond the central block. At the current default, that last group repeats keys from the central block. The loader skips keys whose data is already available. The order matters because a broad patch of ground can appear before the details arrive. [Render distance](../source/terrain.rkt#L43-L61) · [Request priorities](../source/terrain.rkt#L144-L173)

## Follow-up check · What I could verify offline

I ran 19 targeted checks against the current Racket modules with synthetic data and no tile-service requests. They covered decoding a uniform 100.5 m PNG into 289 samples, decoding a small vector runway and a water mask, checking interpolation inside a triangle, testing perspective and clipping, and counting tile neighbourhoods. With a synthetic height grid in the cache, the renderer produced a 960 × 540 scene. With an empty cache, it returned the supplied sky. The temporary harness covered local decoding and rendering. Live tile availability and frame rate were outside that check.

The departure height places the camera in the scenery. The aircraft’s altitude still belongs to the flat-ground flight model. Ground contact after takeoff uses zero simulated altitude, even when the windshield shows a hillside or a runway. [Flight-end condition](../source/main.rkt#L179-L198)
