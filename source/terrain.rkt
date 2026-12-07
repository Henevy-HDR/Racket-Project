#lang htdp/asl

;; Geographic windshield scenery. The rest of the simulator is unchanged.
;; Original project: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix.
(require sludges)
(require racket/private/reqprov)
(require (only-in racket/list remove-duplicates))
(require (only-in racket/base hash-keys))
(require (only-in racket/math degrees->radians exact-floor exact-round))
(require (only-in "mapping.rkt" distance->degree-coord))
(require "model.rkt")
(require "terrain-data.rkt")
(require "render-engine.rkt")

;; Geographic configuration. The tile radius determines the coverage width.
(define-type TerrainZoom (integer-from-to 0 15))
(define-type TerrainRadius (integer-from-to 0 20))
(: zoom TerrainZoom)
(define zoom 12)
(: render-radius TerrainRadius)
(define render-radius 4)
(define tile-count (expt 2 zoom))
(define steps terrain-steps)
(define eye-height #i2.0)

;; Fractional Web Mercator tile coordinates: x east, y south.
(define-struct location (x y))

;; Clamp latitude at the Mercator projection's north/south limits.
(define (mercator-latitude coordinates)
  (degrees->radians (max #i-85.051128 (min #i85.051128 (degree-coordinate-y coordinates)))))

;; Normalize longitude to one turn. Mercator stretches latitude nonlinearly.
(define (map-location coordinates)
  (local [(define lon (/ (+ (degree-coordinate-x coordinates) 180) #i360.0))
          (define lat (mercator-latitude coordinates))]
    (make-location (* tile-count (- lon (floor lon)))
                   (* tile-count #i0.5 (- 1 (/ (log (+ (tan lat) (/ #i1.0 (cos lat)))) pi))))))

;; Use the same coordinate conversion as the cockpit map.
(define (plane-coordinates plane departure)
  (distance->degree-coord (aircraft-position plane) departure))

(define (tile-at point)
  (make-tile zoom (modulo (exact-floor (location-x point)) tile-count)
             (max 0 (min (sub1 tile-count) (exact-floor (location-y point))))))

;; Centre first, followed by alternating negative and positive offsets.
(define tile-offsets
  (cons 0 (foldr append empty (build-list render-radius (lambda (i) (list (- (add1 i)) (add1 i)))))))

;; Wrap east/west at the date line; north/south must remain inside the map.
(define (offset-tile t dx dy)
  (make-tile zoom (modulo (+ (tile-x t) dx) tile-count) (+ (tile-y t) dy)))

(define (tiles-around point)
  (local [(define centre (tile-at point))
          (define valid-y
            (filter (lambda (dy) (<= 0 (+ (tile-y centre) dy) (sub1 tile-count))) tile-offsets))]
    (remove-duplicates
     (foldr append empty
            (map (lambda (dy) (map (lambda (dx) (offset-tile centre dx dy)) tile-offsets)) valid-y)))))

;; Request the departure altitude first, then the nearby tiles; no blocking I/O.
(: update-terrain! (Aircraft DegreeCoordinate -> Void))
(define (update-terrain! plane departure)
  (local [(define nearby (tiles-around (map-location (plane-coordinates plane departure))))
          (define origin (tile-at (map-location departure)))]
    (begin
      (prune-geometry! nearby)
      (request-scenery! (remove-duplicates (cons origin nearby))))))

;; One row-major index formula is shared by height samples and mesh faces.
(define (grid-index i j)
  (+ i (* j (add1 steps))))

(define (grid-ref grid i j)
  (vector-ref grid (grid-index i j)))

(define (build-grid sample)
  (build-vector (sqr (add1 steps))
                (lambda (k) (sample (remainder k (add1 steps)) (quotient k (add1 steps))))))

;; An edge sample names a neighbouring tile offset and a vertex index in it.
;; The order matters: prefer the east/south tile, then use the other tile.
(define-struct edge-sample (offset index))

(define (edge-samples index)
  (cond [(zero? index) (list (make-edge-sample 0 0) (make-edge-sample -1 steps))]
        [(= index steps) (list (make-edge-sample 1 0) (make-edge-sample 0 steps))]
        [else (list (make-edge-sample 0 index))]))

;; Look up a candidate vertex. An unloaded tile returns false, not height zero.
(define (sample-height t xs ys)
  (local [(define samples (scenery-ref (offset-tile t (edge-sample-offset xs)
                                                    (edge-sample-offset ys))))]
    (if (false? samples) #false
        (grid-ref samples (edge-sample-index xs) (edge-sample-index ys)))))

;; At a shared corner up to four tiles can supply the same elevation.
;; Try candidates in priority order; stop at the first loaded tile.
(define (corner-height t i j)
  (local [(define candidates
            (foldr append empty
                   (map (lambda (ys) (map (lambda (xs) (list xs ys)) (edge-samples i)))
                        (edge-samples j))))
          (define (find-height choices)
            (cond [(empty? choices) #false]
                  [else
                   (local [(define choice (first choices))
                           (define h (sample-height t (first choice) (second choice)))]
                     (if (false? h) (find-height (rest choices)) h))]))]
    (find-height candidates)))

;; Interpolate within the same two triangles used by the mesh, not a bilinear
;; surface. u and v are the fractional positions within a single grid cell.
(define (surface-height t x y)
  (local [(define i (max 0 (min (sub1 steps) (exact-floor (* x steps)))))
          (define j (max 0 (min (sub1 steps) (exact-floor (* y steps)))))
          (define u (- (* x steps) i))
          (define v (- (* y steps) j))
          (define a (corner-height t i j))
          (define b (corner-height t (add1 i) j))
          (define c (corner-height t i (add1 j)))
          (define d (corner-height t (add1 i) (add1 j)))]
    (if (>= u v)
        (+ a (* u (- b a)) (* v (- d b)))
        (+ a (* v (- c a)) (* u (- d c))))))

;; Fix the departure altitude once per departure, so later tile downloads
;; cannot move the eye vertically by changing the reference altitude.
(define departure-key #false)
(define departure-datum #false)
(define (departure-height departure)
  (local [(define p (map-location departure))
          (define t (tile-at p))]
    (begin
      (unless (equal? p departure-key)
        (begin (set! departure-key p) (set! departure-datum #false)))
      (when (and (false? departure-datum) (not (false? (scenery-ref t))))
        (set! departure-datum
              (surface-height t (- (location-x p) (floor (location-x p)))
                              (- (location-y p) (tile-y t)))))
      departure-datum)))

(: terrain-ready? (DegreeCoordinate -> Boolean))
(define (terrain-ready? departure) (number? (departure-height departure)))

;; Choose the shortest east/west distance across the international date line.
(define (wrapped-difference x origin)
  (local [(define d (- x origin))]
    (- d (* tile-count (floor (+ (/ d tile-count) #i0.5))))))

;; Approximate local metres per tile at the aircraft's latitude. The renderer
;; receives ordinary Cartesian coordinates and never needs to know geography.
(define (make-world-position plane departure)
  (local [(define coordinates (plane-coordinates plane departure))
          (define p (map-location coordinates))
          (define metres-per-tile (/ (* 2 pi 6378137 (cos (mercator-latitude coordinates))) tile-count))]
    (lambda (x y z)
      (make-vec3 (* metres-per-tile (wrapped-difference x (location-x p)))
                 (* metres-per-tile (- (location-y p) y)) z))))

;; Camera position is local to the aircraft in the horizontal plane.
(define (aircraft-camera plane ground)
  (make-camera (make-vec3 0 0 (+ ground (aircraft-altitude plane) eye-height))
               (aircraft-heading plane) (aircraft-pitch plane) (aircraft-roll plane)))

;; Illustrative elevation palette (metres above sea level). These colours
;; are artistic, not measured vegetation, rock or snow coverage.
(define lowland-color (list 91 129 74))
(define alpine-color (list 144 157 106))
(define rock-color (list 151 145 132))
(define snow-color (list 239 242 244))
(define water-color (list 48 104 146))

;; Water is only a face material. It adds no geometry and uses the same
;; elevation samples, atmospheric haze and depth ordering as land.
(define (cell-color mask i j elevation slope)
  (if (water-cell? mask i j) water-color (terrain-color elevation slope)))

;; Linear interpolation blends the palette smoothly instead of drawing
;; sharp colour boundaries between altitude bands.
(define (blend-color a b fraction)
  (map (lambda (x y) (exact-round (+ x (* fraction (- y x))))) a b))

(define (elevation-color elevation)
  (cond [(<= elevation 500) lowland-color]
        [(< elevation 1800)
         (blend-color lowland-color alpine-color (/ (- elevation 500) 1300))]
        [(< elevation 2800)
         (blend-color alpine-color rock-color (/ (- elevation 1800) 1000))]
        [(< elevation 3600)
         (blend-color rock-color snow-color (/ (- elevation 2800) 800))]
        [else snow-color]))

;; A signed height difference across a cell approximates directional hill
;; shading. Clamp the result to valid RGB channels. The engine adds haze.
(define (terrain-color elevation slope)
  (local [(define shade (max -30 (min 30 (exact-round (/ slope 15)))))]
    (map (lambda (channel) (max 0 (min 255 (+ channel shade))))
         (elevation-color elevation))))

;; Heights and faces are static until a neighbouring tile arrives or changes.
;; The signature holds the actual elevation vectors, including missing neighbours.
(define-struct tile-geometry (signature heights faces))
(define geometry-cache (make-hash))

(define (tile-signature t)
  (foldr append empty
         (map (lambda (dy)
                (map (lambda (dx) (scenery-ref (offset-tile t dx dy)))
                     (list -1 0 1)))
              (list -1 0 1))))

(define (same-signature? a b)
  (andmap (lambda (same?) same?) (map eq? a b)))

;; Construct the static height grid and two indexed faces per cell.
(define (build-tile-geometry t signature)
  (local [(define heights (scenery-ref t))
          (define mask (lake-mask t))
          ;; Interior vertices come from this tile; boundary vertices use
          ;; the shared-edge rule above to avoid gaps between tiles.
          (define (height-at i j)
            (if (and (< 0 i steps) (< 0 j steps))
                (grid-ref heights i j)
                (corner-height t i j)))
          (define zs (build-grid height-at))
          (define (cell k)
            (local [(define i (remainder k steps))
                    (define j (quotient k steps))
                    ;; Four corner indices: a,b on top; c,d on bottom.
                    (define a (grid-index i j))
                    (define b (grid-index (add1 i) j))
                    (define c (grid-index i (add1 j)))
                    (define d (grid-index (add1 i) (add1 j)))
                    ;; Average the four corners to colour the entire cell.
                    (define elevation (/ (+ (vector-ref zs a) (vector-ref zs b)
                                            (vector-ref zs c) (vector-ref zs d)) 4))
                    (define slope (- (vector-ref zs b) (vector-ref zs c)))
                    (define color (cell-color mask i j elevation slope))]
              (list (make-face a b d color) (make-face a d c color))))]
    (make-tile-geometry signature zs
                        (foldr append empty (build-list (sqr steps) cell)))))

(define (geometry-for t)
  (local [(define signature (tile-signature t))
          (define cached (hash-ref geometry-cache t #false))]
    (if (and (not (false? cached))
             (same-signature? signature (tile-geometry-signature cached)))
        cached
        (local [(define geometry (build-tile-geometry t signature))]
          (begin (hash-set! geometry-cache t geometry) geometry)))))

;; Only the aircraft-relative coordinates change every frame. Keep the same
;; geographic projection, height samples, shared boundaries and face colors.
(define (tile-mesh t world-position)
  (local [(define geometry (geometry-for t))
          (define vertices
            (build-grid (lambda (i j)
                          (world-position (+ (tile-x t) (/ i steps #i1.0))
                                          (+ (tile-y t) (/ j steps #i1.0))
                                          (grid-ref (tile-geometry-heights geometry) i j)))))]
    (make-mesh vertices (tile-geometry-faces geometry))))

;; Bound the cache to the current scene, just like the elevation cache.
(define (prune-geometry! nearby)
  (for-each (lambda (t) (hash-remove! geometry-cache t))
            (filter (lambda (t) (not (member? t nearby)))
                    (hash-keys geometry-cache))))

;; If there is no elevation datum, leave the original sky unchanged.
(: render-terrain (Aircraft DegreeCoordinate Image -> Image))
(define (render-terrain plane departure sky)
  (local [(define ground (departure-height departure))]
    (if (false? ground) sky
        (local [(define world-position (make-world-position plane departure))
                (define nearby (tiles-around (map-location (plane-coordinates plane departure))))
                (define loaded (filter (lambda (t) (not (false? (scenery-ref t)))) nearby))
                (define objects (map (lambda (t) (tile-mesh t world-position)) loaded))]
          (render-scene objects (aircraft-camera plane ground) sky)))))

(provide update-terrain! render-terrain terrain-ready?)
