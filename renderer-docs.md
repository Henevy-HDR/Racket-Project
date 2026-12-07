# Geographic 3D renderer

This renderer belongs to the experimental branch of the Instrument-Based Interactive Flight Simulator. The main branch uses a no-op terrain interface and retains the standard sky and weather. Both branches share the same flight and arrival logic. The renderer is a visual extension, not a second flight simulation: it does not alter flight controls, aerodynamic forces, collision detection or landing conditions.

## Pipeline at a glance

```text
FlightView (aircraft + departure + weather)
    | update-terrain!                 | render-windshield
    v                                 v
terrain-data.rkt (elevation tiles, lake masks)
    | cached samples
    v
terrain.rkt (shared heights, indexed meshes, camera)
    | meshes + view + sky
    v
render-engine.rkt (transform -> cull -> clip/project -> fog -> sort -> draw)
    | rendered scenery
    v
render.rkt (rain, windshield, instruments, map, viewport)
```

The geographic position comes from the same `distance->degree-coord` function used by the cockpit map. The 500 m arrival check happens in `main.rkt` independently of this pipeline.

## Source organization

- `source/terrain-data.rkt`: asynchronous elevation download, Terrarium decoding, bounded elevation cache and offline lake masks.
- `source/terrain.rkt`: geographic coordinates, tile selection, shared edge elevations, static mesh geometry cache and terrain materials.
- `source/render-engine.rkt`: generic camera transforms, indexed meshes, clipping, projection, visibility, parallel processing and drawing. It has no aircraft or geographic dependencies.
- `source/test.rkt`: regression tests for all of these operations, alongside the shared simulator tests.
- `resources/terrain/`: offline water masks, original regional polygon coordinates, preprocessing script and dataset licenses.

## From geography to the screen

The aircraft's east/north position is converted into longitude/latitude using the same coordinate conversion as the cockpit map. Web Mercator at zoom 12 identifies a fractional tile position:

```
x = 2^12 * (longitude + 180) / 360
y = 2^12 * (1 - ln(tan(latitude) + sec(latitude)) / pi) / 2
```

Latitude is in radians in the second formula and is clamped at the Mercator limits. Tile x wraps across the date line. Local horizontal distances use approximately `2*pi*6378137*cos(latitude)/2^12` metres per tile. The renderer loads the departure tile and a radius of four tiles around the aircraft, subject to valid tile coordinates. Elevation downloads are asynchronous; a missing departure elevation produces the normal sky, and missing surrounding tiles are omitted.

Terrarium elevation is `256*red + green + blue/256 - 32768` metres. Each 256×256 PNG is sampled into a 17×17 grid. Adjacent tiles use the same boundary elevation where available, avoiding cracks. A tile has 16×16 cells, each divided into two triangles. Heights, indices and material colors are cached until an elevation vector in the tile's 3×3 neighborhood changes. Only aircraft-relative vertex positions are reconstructed per frame. The departure height remains fixed once determined; simulated aircraft altitude is relative to that datum, not terrain collision height.

## Camera transformation

Let `(x,y,z)` be a vertex minus the camera position, with x east, y north and z up. Let `ch,sh`, `cp,sp` and `cr,sr` denote cosine and sine of heading, pitch and roll. The previous three rotations were:

```
hx = ch*x - sh*y
hy = sh*x + ch*y
vz = cp*z - sp*hy
d  = sp*z + cp*hy
u  = cr*hx - sr*vz
v  = sr*hx + cr*vz
```

Substitution gives the combined matrix used by `camera-transform`:

```
[ u ]   [ cr*ch+sr*sp*sh   sr*sp*ch-cr*sh   -sr*cp ] [ x ]
[ v ] = [ sr*ch-cr*sp*sh  -sr*sh-cr*sp*ch    cr*cp ] [ y ]
[ d ]   [ cp*sh            cp*ch            sp    ] [ z ]
```

The coefficients are calculated once per frame; the transform uses three dot products per vertex, with no intermediate Posn allocations. The rotation order and axis conventions are unchanged. Floating-point rounding may differ slightly from the previous operation order.

## Visibility, clipping and perspective

The engine uses a pinhole camera, with focal length 150 pixels and a near plane at 3 metres. Screen coordinates are `screen-x = width/2 + focal-length*u/d` and `screen-y = horizon-y - focal-length*v/d`. Depth must be positive and at least the near-plane distance.

A mesh is rejected only when every vertex is outside the same viewing plane. For example, the left boundary is `focal-length*u < -width*d/2`. Multiplying by depth avoids dividing by zero for points behind the camera. Accepted meshes have a vector of transformed vertices and a second vector of their screen projections. Triangles entirely in front of the near plane reuse those points by index. Near-plane-crossing triangles instead use the original polygon clipping algorithm and project the resulting polygon, including any original vertices; this deliberately keeps the unusual case simple. Faces wholly behind the plane are discarded. Off-screen polygons are rejected conservatively; surviving pieces receive distance haze and are drawn from farthest to nearest by the painter's algorithm.

This is not a z-buffer. Intersecting geometry and certain steep or overlapping triangles can exhibit ordering artifacts.

## Parallel execution

A fixed native thread pool has eight workers. Instead of submitting a job for each mesh, `mesh-batches` divides meshes into contiguous groups of at most `ceil(n/8)` meshes. Each job processes its own group sequentially. All jobs start before waiting, and their results are collected in original order, preserving equal-depth face ordering. Workers handle numeric geometry only; the caller sorts the pieces and owns the bitmap drawing context. The serial path remains available with one configured worker. Equal-sized batches may have unequal rendering cost; real speedup depends on visibility, processor and allocation costs. The Racket version must support the existing native parallel thread-pool APIs.

## Lakes

The offline data is derived from the intermediate-resolution GSHHG/GSHHS lake boundaries distributed with `basemap-data` 2.0.0. The original intended Natural Earth download was inaccessible during preparation, so this locally available dataset was used instead. The regional selection includes polygons intersecting the bounding box 4–17° E, 43–49° N; full selected polygons are retained. Coverage is intentionally regional, generalized and incomplete. No global water or ocean mask is claimed. Lake Lugano, Lake Como, Lake Maggiore, Lake Garda and Lake Geneva have water cells. Some shorelines, narrow arms and small water bodies are missed at this resolution.

The polygons were projected into the exact Web Mercator terrain grid and sampled at each cell centre using the even-odd ray-crossing test. Level 2 polygons add water, level 3 islands subtract water and level 4 ponds add water. The generated file `water-masks.rktd` contains `(tile-x tile-y packed-integer)` rows, where bit `16*j+i` is the classification of cell `(i,j)`. Only nonempty masks are stored. The module loads the table once using a module-relative path. Missing tiles (or incompatible grid settings) return zero; missing/unreadable data falls back to land. A mask is looked up once when static tile geometry is built, and its bit selects the color of both existing faces of a cell. Water receives the same atmospheric haze as terrain and retains the underlying elevation geometry. There are no additional meshes, water physics, reflections, waves or network requests. Consequently it is not guaranteed to be geometrically flat, and shoreline detail is limited by the mesh resolution (approximately 425 metres per cell near Lugano).

The data may be regenerated offline with `node resources/terrain/build-water-masks.mjs`; Node is not a runtime dependency. The original polygon coordinates and generator are bundled so the transformation is reproducible. The water mask is compatible only with zoom 12 and 16 subdivisions. To change resolution, regenerate the masks and update the matching settings in the generator and Racket reader.

Source: Paul Wessel and Walter H. F. Smith, GSHHG/GSHHS, https://www.soest.hawaii.edu/pwessel/gshhg/ and https://www.ngdc.noaa.gov/mgg/shorelines/shorelines.html. Original distribution: `basemap-data` 2.0.0, `gshhs_i.dat` and `gshhsmeta_i.dat`. The regional coordinates and derived masks are redistributed under the GNU Lesser General Public License; the accompanying license texts are in `resources/terrain/`. The modifications consist of geographic selection, coordinate conversion and rasterization into packed masks.

## Reading the code for the first time

Start with `render-terrain`, which selects loaded meshes and calls `render-scene`. The latter creates one camera transform, collects visible pieces, sorts them by depth and draws them. Read `camera-transform`, `project` and `visible-piece` in that order. In `visible-piece` the three branches are explicit: reuse cached screen points if all vertices are in front of the near plane, clip if the face crosses the plane, or discard it. `polygon-piece` handles screen rejection, average depth and fog in both drawing paths. `face-values` reads three indexed coordinates from either cache, without duplicating index logic. `clip-edge` handles the four possible inside/outside endpoint combinations. `process-meshes` is the serial rendering operation; batching merely calls it on groups and waits in order.

In the geographic module, `grid-index` is the common row-major indexing formula. An `edge-sample` records a neighbour offset and its sample index, so `corner-height` can try the same candidates in the same order without opaque coordinate pairs. In the data module, `tile-needed?`, `start-download` and `request-scenery!` separate retry decisions, asynchronous I/O and cache maintenance. The readable implementation retains the same camera coefficients, cache policy, clipping, parallel batches, water masks and external interfaces.

## Workload and verification

At radius 4 there are at most 81 tiles, 23,409 shared vertices and 41,472 candidate triangles. A fully visible tile previously projected 1,536 triangle vertex references; it now projects 289 shared vertices, an 81.2% reduction in that operation count (excluding clipped faces). Job submissions decrease from up to 81 to at most eight. No reduction to resolution or coverage was made. The mask table contains 387 nonempty tiles and 19,836 classified water cells, and creates no new triangles. These are counts, not FPS measurements.

Run `source/test.rkt` in DrRacket with Advanced Student and Sludges (or `raco test source/test.rkt` in the configured environment). The renderer-specific tests cover combined rotation with a nonzero translation, cached projection and near-plane clipping, batch ordering and serial/parallel equality, bit indexing, representative water and land cells, and water material selection. No fresh Racket runtime execution or actual frame-rate benchmark was performed for this documentation update. Compare the previous and current experimental branches on the same Mac, route, altitude, weather and loaded terrain, preferably with multiple warm runs. Confirm cockpit rendering, bank and pitch orientation, shoreline visibility and landing behavior before submission.

[Return to README](README.md) · [Developer guide](Shakespear.md)
