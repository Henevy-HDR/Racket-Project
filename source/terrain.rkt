#lang racket/base

; Filename: terrain.rkt
; Date: 4.12.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: draws the ground seen through the cockpit windshield (hills,
;          water, roads and runways) from the tiles that terrain-data.rkt
;          downloads.

(require racket/class racket/draw racket/list racket/math racket/match
         (only-in 2htdp/image overlay)
         "model.rkt" "terrain-data.rkt")

(provide update-terrain! render-terrain terrain-ready?)

#|
HOW THE TERRAIN IS DRAWN

Tiles: the world map is cut into square tiles (see Tile in terrain-data.rkt).
Around the plane we use a 3 × 3 block of detailed tiles (zoom 12, about 7 km
wide in Switzerland) and a bigger block of coarse tiles (zoom 10, four times
as wide) that reaches towards the horizon: render-distance tiles on each
side of the plane's own tile. update-terrain! asks for them on every
simulation step, and terrain-data.rkt downloads them in the background.

Ground: each tile is a grid of cells, and each cell is drawn as two
triangles with a corner at every height sample. Coarse cells under a
detailed tile are left out, and neighbouring tiles get the same heights
along their shared edges, so that no gaps open between them (see
vertex-height).

Camera: every corner is turned into metres to the right, up and ahead of
the pilot's eye, following the plane's heading, pitch and roll. Whatever
lies behind the eye is cut off, and the rest is projected onto the
960 × 540 windshield image.

Painting: the triangles and road lines are sorted by distance and painted
from the farthest to the nearest, so nearer ground covers what lies behind
it (the painter's algorithm).
|#


;; CONSTANTS

;; How far the ground reaches: the number of coarse tiles (about 27 km wide in
;; Switzerland) drawn on each side of the plane's own coarse tile. 1 draws a
;; 3 × 3 block that ends 27 to 54 km away, 2 a 5 × 5 block (54 to 82 km),
;; 3 a 7 × 7 block (82 to 109 km). Each step makes a frame slower to draw.
(define render-distance 1)

;; This should and MUST be left at 1, unless for testing. 

(define near-zoom 12)        ; zoom level of the detailed tiles
(define far-zoom 10)         ; zoom level of the coarse tiles
(define steps terrain-steps) ; grid cells along the side of a tile
(define width 960)           ; size of the windshield image, in pixels
(define height 540)
(define focal-length 550)    ; eye-to-screen distance in pixels: an 82° wide view
(define horizon-y 148)       ; screen row straight ahead of the eye in level flight
(define eye-height 2.0)      ; metres from the plane's altitude up to the pilot's eye
(define near-distance 3.0)   ; metres: anything closer to the eye is cut off
(define earth-circumference (* 2 pi 6378137)) ; metres around the equator


;; DATA DEFINITIONS
;; Aircraft and DegreeCoordinate come from model.rkt; Tile, Heights, Road,
;; Features and Key from terrain-data.rkt. A Bitmap is a bitmap% from
;; racket/draw.

;; A Location is (location Number Number): a point on the Web Mercator world
;; map, the projection that web maps use. x goes from 0 (180° W) to 1
;; (180° E), y from 0 (the map's north edge) to 1 (its south edge).
;; Example: (location 0.5 0.5) is where the equator meets 0° longitude.
(struct location (x y))

;; A Vertex is (vertex Number Number Number): a point as seen from the
;; pilot's eye, in metres: x to the right, y up, depth straight ahead.
(struct vertex (x y depth))

;; A ScreenPoint is (cons Number Number): a position on the windshield image,
;; in pixels from its top-left corner.
;; A Color is a color% or the name of a colour, such as "tan".
;; A Piece is (piece Number (ListOf ScreenPoint) Color (Maybe Number)): a
;; triangle or line ready to paint. depth is its average distance ahead of
;; the eye, in metres. line-width is #f for a filled triangle, or the width
;; of a line in pixels.
(struct piece (depth points color line-width))

;; A Camera is a function Location Number -> Vertex: it places a point of
;; the map, at a height in metres above sea level, as seen from the eye.


;; 1. MAP POSITIONS

;; latitude : DegreeCoordinate -> Number
;; The latitude of a coordinate, in radians.
(define (latitude departure)
  (degrees->radians (degree-coordinate-y departure)))

;; departure-location : DegreeCoordinate -> Location
;; Where a longitude (x) and latitude (y) lie on the map.
;; Example: longitude 0 and latitude 0 give (location 0.5 0.5).
(define (departure-location departure)
  (define lat (latitude departure))
  (location (/ (+ (degree-coordinate-x departure) 180) 360.0)
            (/ (- 1 (/ (log (+ (tan lat) (/ 1.0 (cos lat)))) pi)) 2)))

;; map-scale : DegreeCoordinate -> Number
;; How many metres one map unit (the map's whole width) covers near the
;; departure. The map stretches everything by 1 / cos(latitude), so this is
;; the length of the circle of latitude there. We keep the departure's scale
;; for the whole flight.
(define (map-scale departure)
  (* earth-circumference (cos (latitude departure))))

;; plane-location : Aircraft DegreeCoordinate -> Location
;; Where the plane is on the map. Its position is in metres east (x) and
;; north (y) of the departure; north is towards smaller map y.
(define (plane-location plane departure)
  (match-define (location x y) (departure-location departure))
  (define scale (map-scale departure))
  (define position (aircraft-position plane))
  (location (+ x (/ (Position-x position) scale))
            (- y (/ (Position-y position) scale))))


;; 2. TILES

;; tile-at : Location Natural -> Tile
;; The tile of the zoom level that contains the location.
;; Example: (tile-at (location 0.5 0.5) 1) is (tile 1 1 1).
(define (tile-at point zoom)
  (define size (expt 2 zoom))  ; tiles along each side of the map
  (tile zoom (exact-floor (* size (location-x point))) (exact-floor (* size (location-y point)))))

;; tile-point : Tile Number Number -> Location
;; Where the point (x, y) of a tile lies on the map; x and y go from 0 to 1
;; across the tile, from its north-west corner.
;; Example: (tile-point (tile 1 1 0) 0.5 0.5) is (location 0.75 0.25).
(define (tile-point tile x y)
  (define size (expt 2 (tile-zoom tile)))
  (location (/ (+ (tile-x tile) x) size) (/ (+ (tile-y tile) y) size)))

;; tiles-around : Aircraft DegreeCoordinate Natural Natural -> (ListOf Tile)
;; The square block of tiles of the zoom level around the plane, with reach
;; tiles on each side of the plane's own tile. The offsets go 0, -1, 1, -2,
;; 2, ..., so the plane's own tile comes first and is downloaded first.
;; Example: reach 1 gives the 3 × 3 block, reach 2 the 5 × 5 block.
(define (tiles-around plane departure zoom reach)
  (match-define (tile _ x y) (tile-at (plane-location plane departure) zoom))
  (define offsets (sort (range (- reach) (add1 reach)) < #:key abs))
  (for*/list ([dy offsets] [dx offsets])
    (tile zoom (+ x dx) (+ y dy))))

;; update-terrain! : Aircraft DegreeCoordinate -> Void
;; Asks terrain-data.rkt for the tiles of the current view, the most
;; important first: the heights at the departure (the ground level that the
;; altitude is measured from), the 3 × 3 coarse heights around the plane
;; (each covers 16 detailed tiles), the detailed heights, the water and
;; roads of the detailed tiles, and last the rest of the coarse heights, out
;; to render-distance. Asking twice for a tile does no harm.
;; Called on every simulation step.
;; Modified state variables: tiles and loading in terrain-data.rkt.
(define (update-terrain! plane departure)
  (define near (tiles-around plane departure near-zoom 1))
  ;; keys : Layer (ListOf Tile) -> (ListOf Key)
  (define (keys layer tiles) (map (lambda (tile) (cons layer tile)) tiles))
  (request-scenery!
   (append (keys 'elevation (list (tile-at (departure-location departure) near-zoom)))
           (keys 'elevation (tiles-around plane departure far-zoom 1))
           (keys 'elevation near)
           (keys 'features near)
           (keys 'elevation (tiles-around plane departure far-zoom render-distance)))))


;; 3. GROUND HEIGHTS

;; grid-ref : (VectorOf X) Natural Natural -> X
;; The value at corner (i, j) of a tile's grid: column i (west to east) and
;; row j (north to south), both from 0 to steps. The grid is stored row by
;; row.
(define (grid-ref grid i j)
  (vector-ref grid (+ i (* (add1 steps) j))))

;; surface-height : Heights Number Number -> Number
;; The ground height at the point (x, y) of a tile. Each grid cell is drawn
;; as two triangles, split along the diagonal from its north-west corner a
;; to its south-east corner d. We interpolate on the triangle that contains
;; the point, so roads follow the ground as it is drawn:
;;
;;     a ---- b     u and v: the point's position inside the cell,
;;     |  \   |     from 0 to 1 (u east, v south).
;;     |    \ |     u >= v: triangle a b d
;;     c ---- d     u < v:  triangle a d c
;;
;; Points just outside the tile (roads crossing its edge) use the nearest
;; cell.
(define (surface-height heights x y)
  (define (cell t) (max 0 (min (sub1 steps) (exact-floor (* t steps)))))
  (define i (cell x))
  (define j (cell y))
  (define u (- (* x steps) i))
  (define v (- (* y steps) j))
  (define a (grid-ref heights i j))
  (define b (grid-ref heights (add1 i) j))
  (define c (grid-ref heights i (add1 j)))
  (define d (grid-ref heights (add1 i) (add1 j)))
  (if (>= u v)
      (+ (* (- 1 u) a) (* (- u v) b) (* v d))
      (+ (* (- 1 v) a) (* (- v u) c) (* u d))))

;; height-at : Location Natural -> (Maybe Number)
;; The ground height at a location, from the tile of the zoom level that
;; contains it, or #f when that tile is not downloaded.
(define (height-at point zoom)
  (define tile (tile-at point zoom))
  (define heights (scenery-ref 'elevation tile))
  (define size (expt 2 zoom))
  (and heights
       (surface-height heights
                       (- (* size (location-x point)) (tile-x tile))
                       (- (* size (location-y point)) (tile-y tile)))))

;; loaded? : Tile -> Boolean
;; Whether the heights of the tile are downloaded.
(define (loaded? tile)
  (vector? (scenery-ref 'elevation tile)))

;; inside-detail? : Location (ListOf Tile) -> Boolean
;; Whether every detailed tile that touches the location is in detailed.
;; We look a tiny step (1e-9 of the map, a few centimetres) away in the four
;; diagonal directions, so a point on a tile's edge or corner checks every
;; tile that shares it.
(define (inside-detail? point detailed)
  (for*/and ([dx '(-1e-9 1e-9)] [dy '(-1e-9 1e-9)])
    (member (tile-at (location (+ (location-x point) dx) (+ (location-y point) dy)) near-zoom)
            detailed)))

;; vertex-height : Tile Heights Natural Natural (ListOf Tile) -> Number
;; The height of corner (i, j) of a tile's grid. Neighbouring tiles must give
;; their shared edge the same heights, or gaps open between them:
;; - inside the tile we use the tile's own sample;
;; - on the edge of a detailed tile that borders coarse ground, we use the
;;   height of the coarse ground there, which lies on a coarse triangle's side;
;; - on any other edge we ask the tile that the point belongs to. On the east
;;   and south edges that is the neighbour, whose first sample lies exactly
;;   on the edge (our own last sample lies one pixel short of it).
;; While the needed tile is not downloaded, we use our own sample.
;; detailed is the list of detailed tiles being drawn.
(define (vertex-height tile heights i j detailed)
  (define point (tile-point tile (/ i steps) (/ j steps)))
  (define own (grid-ref heights i j))
  (cond
    [(and (< 0 i steps) (< 0 j steps)) own]
    [(and (= (tile-zoom tile) near-zoom) (not (inside-detail? point detailed)))
     (or (height-at point far-zoom) own)]
    [else (or (height-at point (tile-zoom tile)) own)]))

;; covered? : Tile Natural Natural (ListOf Tile) -> Boolean
;; Whether cell (i, j) of a coarse tile lies under a detailed tile that is
;; being drawn, so that the cell must be left out. A detailed tile covers
;; whole coarse cells (4 × 4 of them), so checking the cell's centre is
;; enough.
(define (covered? tile i j detailed)
  (and (= (tile-zoom tile) far-zoom)
       (member (tile-at (tile-point tile (/ (+ i 0.5) steps) (/ (+ j 0.5) steps)) near-zoom)
               detailed)))


;; 4. CAMERA

;; rotation : Number -> (Number Number -> (values Number Number))
;; A function that turns a point (x, y) about (0, 0) by angle radians,
;; anticlockwise when x points right and y up.
(define (rotation angle)
  (define c (cos angle))
  (define s (sin angle))
  (lambda (x y) (values (- (* x c) (* y s)) (+ (* x s) (* y c)))))

;; make-camera : Aircraft DegreeCoordinate Number -> Camera
;; The camera at the pilot's eye. ground is the ground height at the
;; departure, which the plane's altitude is measured from. A point is first
;; measured in metres east and north of the plane, then turned by the
;; heading (into right and ahead), by the pitch (into up and depth), and by
;; the roll (into the screen's x and y).
(define (make-camera plane departure ground)
  (match-define (location px py) (plane-location plane departure))
  (define scale (map-scale departure))
  (define eye (+ ground (aircraft-altitude plane) eye-height))   ; metres above sea level
  (define turn (rotation (degrees->radians (aircraft-heading plane))))
  (define tilt (rotation (degrees->radians (aircraft-pitch plane))))
  (define bank (rotation (degrees->radians (aircraft-roll plane))))
  (lambda (point z)
    (define east (* scale (- (location-x point) px)))
    (define north (* scale (- py (location-y point))))
    (define-values (right ahead) (turn east north))
    (define-values (up depth) (tilt (- z eye) ahead))
    (define-values (x y) (bank right up))
    (vertex x y depth)))

;; in-front? : Vertex -> Boolean
;; Whether the vertex is at least near-distance ahead of the eye.
(define (in-front? v) (>= (vertex-depth v) near-distance))

;; crossing : Vertex Vertex -> Vertex
;; The point where the line from a to b passes near-distance ahead of the
;; eye. One of a and b must be in front and the other not.
(define (crossing a b)
  (define t (/ (- near-distance (vertex-depth a)) (- (vertex-depth b) (vertex-depth a))))
  (vertex (+ (vertex-x a) (* t (- (vertex-x b) (vertex-x a))))
          (+ (vertex-y a) (* t (- (vertex-y b) (vertex-y a))))
          near-distance))

;; clip : (ListOf Vertex) -> (ListOf Vertex)
;; Cuts off the part of a triangle or line that is not in front of the eye
;; (projected, it would appear upside down). We go around the shape's edges
;; a -> b, the last vertex joining back to the first, and keep:
;;   a and b in front:  b
;;   b not in front:    the crossing point
;;   a not in front:    the crossing point and b
;;   neither in front:  nothing
;; (Sutherland-Hodgman clipping.) A line goes there and back, which draws
;; the same segment twice.
(define (clip vertices)
  (define (edge a b)
    (cond [(and (in-front? a) (in-front? b)) (list b)]
          [(in-front? a) (list (crossing a b))]
          [(in-front? b) (list (crossing a b) b)]
          [else '()]))
  (append-map edge (cons (last vertices) (drop-right vertices 1)) vertices))

;; project : Vertex -> ScreenPoint
;; Where the vertex appears on the windshield. Its x and y shrink in
;; proportion to its depth (twice as far looks half as big), measured from
;; the screen's middle column and the horizon row. Screen y grows downwards.
(define (project v)
  (define ratio (/ focal-length (vertex-depth v)))
  (cons (+ (/ width 2) (* ratio (vertex-x v)))
        (- horizon-y (* ratio (vertex-y v)))))

;; visible-piece : (ListOf Vertex) (Number -> Color) (Maybe Number) -> (Maybe Piece)
;; The piece for a triangle (line-width #f) or a line, or #f when none of it
;; can be seen: it is all behind the eye, or all off one side of the
;; screen. color-at gives the colour for the piece's depth.
(define (visible-piece vertices color-at line-width)
  (define clipped (clip vertices))
  (define points (map project clipped))
  (define (all? off?) (andmap off? points))
  (and (pair? points)
       (not (or (all? (lambda (p) (< (car p) 0))) (all? (lambda (p) (> (car p) width)))
                (all? (lambda (p) (< (cdr p) 0))) (all? (lambda (p) (> (cdr p) height)))))
       (let ([depth (/ (apply + (map vertex-depth clipped)) (length clipped))])
         (piece depth points (color-at depth) line-width))))


;; 5. PAINTING

;; terrain-color : Boolean Number Number -> Color
;; The colour of a ground triangle: blue-grey water, or grass that is
;; lighter where the ground rises towards the north-east (slope > 0) and
;; darker where it falls, so that hills show their shape. With distance the
;; colour fades into the haze: at 17 km it is 78% haze, and it stays so.
(define (terrain-color wet? slope depth)
  (define fog (min 0.78 (/ depth 22000)))
  (define shade (max -30 (min 30 (exact-round (/ slope 4)))))  ; at most 30 lighter or darker
  (define base (if wet? '(66 118 147) (list (+ 111 shade) (+ 133 shade) (+ 83 shade))))
  (apply make-object color%
         (map (lambda (near far) (exact-round (+ (* (- 1 fog) near) (* fog far))))
              base '(175 199 208))))                           ; the haze colour

;; tile-pieces : Tile Camera (ListOf Tile) -> (ListOf Piece)
;; The visible triangles and road lines of one downloaded tile. detailed is
;; the list of detailed tiles being drawn.
(define (tile-pieces tile camera detailed)
  (define heights (scenery-ref 'elevation tile))
  (define scenery (scenery-ref 'features tile))   ; #f for coarse tiles, or not downloaded yet
  (define water (and scenery (features-water scenery)))
  ;; place : Number Number Number -> Vertex
  ;; The point (x, y) of this tile at height z, as seen from the eye.
  (define (place x y z) (camera (tile-point tile x y) z))
  (define zs                                      ; the height of every grid corner
    (for*/vector ([j (in-range (add1 steps))] [i (in-range (add1 steps))])
      (vertex-height tile heights i j detailed)))
  (define grid                                    ; the same corners, seen from the eye
    (for*/vector ([j (in-range (add1 steps))] [i (in-range (add1 steps))])
      (place (/ i steps) (/ j steps) (grid-ref zs i j))))

  ;; cell-pieces : Natural Natural -> (ListOf Piece)
  ;; The visible triangles of cell (i, j), split as in surface-height.
  (define (cell-pieces i j)
    (define (corner di dj) (grid-ref grid (+ i di) (+ j dj)))
    (define wet? (and water (vector-ref water (+ i (* j steps)))))
    (define slope (- (grid-ref zs (add1 i) j) (grid-ref zs i (add1 j))))  ; north-east minus south-west
    (define (color depth) (terrain-color wet? slope depth))
    (filter-map (lambda (triangle) (visible-piece triangle color #f))
                (list (list (corner 0 0) (corner 1 0) (corner 1 1))
                      (list (corner 0 0) (corner 1 1) (corner 0 1)))))

  ;; road-pieces : Road -> (ListOf Piece)
  ;; A line for each visible segment of the road, 1.5 m above the ground.
  ;; Runways are wider and grey.
  (define (road-pieces street)
    (define color (if (road-runway? street) "dimgray" "tan"))
    (define thickness (if (road-runway? street) 3 1))
    (define vertices
      (for/list ([p (road-points street)])
        (place (car p) (cdr p) (+ 1.5 (surface-height heights (car p) (cdr p))))))
    (filter-map (lambda (a b) (visible-piece (list a b) (lambda (depth) color) thickness))
                (drop-right vertices 1) (rest vertices)))

  (append (append* (for*/list ([j (in-range steps)] [i (in-range steps)]
                               #:unless (covered? tile i j detailed))
                     (cell-pieces i j)))
          (append-map road-pieces (if scenery (features-streets scenery) '()))))

;; draw-scenery : Aircraft DegreeCoordinate Number -> Bitmap
;; Paints the downloaded tiles around the plane on a new, transparent
;; windshield-sized bitmap, the farthest pieces first. ground is the ground
;; height at the departure.
(define (draw-scenery plane departure ground)
  (define camera (make-camera plane departure ground))
  (define detailed (filter loaded? (tiles-around plane departure near-zoom 1)))
  (define coarse (filter loaded? (tiles-around plane departure far-zoom render-distance)))
  (define pieces
    (append-map (lambda (tile) (tile-pieces tile camera detailed)) (append coarse detailed)))
  (define bitmap (make-bitmap width height))
  (define dc (new bitmap-dc% [bitmap bitmap]))
  (for ([p (sort pieces > #:key piece-depth)])
    ;; Triangles also get a 1-pixel outline in their own colour, which closes
    ;; the thin gaps that would show between neighbouring triangles.
    (send dc set-pen (piece-color p) (or (piece-line-width p) 1) 'solid)
    (cond [(piece-line-width p) (send dc draw-lines (piece-points p))]
          [else (send dc set-brush (piece-color p) 'solid)
                (send dc draw-polygon (piece-points p))]))
  (send dc set-bitmap #f)                         ; done: release the bitmap
  bitmap)


;; 6. ENTRY POINTS

;; departure-height : DegreeCoordinate -> (Maybe Number)
;; The ground height at the departure, or #f until its tile is downloaded.
(define (departure-height departure)
  (height-at (departure-location departure) near-zoom))

;; terrain-ready? : DegreeCoordinate -> Boolean
;; Whether the terrain can be drawn, which is once the departure height is
;; known. render.rkt shows the map credits from then on.
(define (terrain-ready? departure)
  (number? (departure-height departure)))

;; render-terrain : Aircraft DegreeCoordinate Image -> Image
;; The view through the windshield: the terrain painted over the sky. Until
;; the terrain is ready, just the sky.
(define (render-terrain plane departure sky)
  (define ground (departure-height departure))
  (if ground
      (overlay (draw-scenery plane departure ground) sky)
      sky))
