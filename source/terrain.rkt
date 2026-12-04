#lang racket/base

;; Geographic windshield scenery. The rest of the simulator is unchanged.
;; Original project: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix.
(require racket/class racket/draw racket/list racket/math
         (only-in 2htdp/image overlay)
         (only-in "mapping.rkt" distance->degree-coord)
         "model.rkt" "terrain-data.rkt")
(provide update-terrain! render-terrain terrain-ready?)

(define zoom 12)
(define render-radius 3) ; Tiles on each side of the central tile.
(define tile-count (expt 2 zoom))
(define steps terrain-steps)
(define width 960)
(define height 540)
(define focal-length 550)
(define horizon-y 148)
(define near-distance 3.0)
(define eye-height 2.0)

;; Map positions are measured in fractional Web Mercator tiles (east, south).
(struct location (x y) #:transparent)
(struct vertex (x y depth) #:transparent) ; camera coordinates in metres
(struct piece (depth points color line-width) #:transparent)

(define (map-location coordinates)
  (define lon (degree-coordinate-x coordinates))
  (define lat (degrees->radians
               (max -85.051128 (min 85.051128 (degree-coordinate-y coordinates)))))
  (location (* tile-count (/ (+ 180 (- lon (* 360 (floor (/ (+ lon 180) 360))))) 360.0))
            (* tile-count 0.5 (- 1 (/ (log (+ (tan lat) (/ 1.0 (cos lat)))) pi)))))

(define (plane-coordinates plane departure)
  (distance->degree-coord (aircraft-position plane) departure))

(define (tile-at point)
  (tile zoom (modulo (exact-floor (location-x point)) tile-count)
        (max 0 (min (sub1 tile-count) (exact-floor (location-y point))))))

;; Preserve the original centre-first offset ordering.
(define tile-offsets
  (cons 0 (append-map (lambda (n) (list (- n) n))
                      (range 1 (add1 render-radius)))))

(define (tiles-around point)
  (define centre (tile-at point))
  (remove-duplicates
   (for*/list ([dy tile-offsets] [dx tile-offsets]
               #:when (<= 0 (+ (tile-y centre) dy) (sub1 tile-count)))
     (tile zoom (modulo (+ (tile-x centre) dx) tile-count) (+ (tile-y centre) dy)))))

;; update-terrain! : Aircraft DegreeCoordinate -> Void
;; Request the departure datum, then the nearby tiles. No network I/O here.
(define (update-terrain! plane departure)
  (define nearby (tiles-around (map-location (plane-coordinates plane departure))))
  (define origin (tile-at (map-location departure)))
  (request-scenery!
   (append (map (lambda (t) (cons 'elevation t)) (remove-duplicates (cons origin nearby)))
           (map (lambda (t) (cons 'features t)) nearby)))
  (void))

;; The elevation grid has (steps + 1) samples on each side.
(define (grid-ref grid i j)
  (vector-ref grid (+ i (* j (add1 steps)))))

;; Use a common sample on shared tile edges. Prefer the east/south tile's
;; first pixel; use the west/north tile's last pixel when it is unavailable.
;; All adjoining loaded tiles therefore select the same corner height.
(define (edge-samples index)
  (cond [(zero? index) (list (cons 0 0) (cons -1 steps))]
        [(= index steps) (list (cons 1 0) (cons 0 steps))]
        [else (list (cons 0 index))]))

(define (corner-height t i j)
  (for*/or ([ys (edge-samples j)] [xs (edge-samples i)])
    (define neighbour (tile zoom (modulo (+ (tile-x t) (car xs)) tile-count)
                            (+ (tile-y t) (car ys))))
    (define samples (scenery-ref 'elevation neighbour))
    (and samples (grid-ref samples (cdr xs) (cdr ys)))))

;; Triangle interpolation matches the same diagonal used by the renderer.
(define (surface-height t x y)
  (define i (max 0 (min (sub1 steps) (exact-floor (* x steps)))))
  (define j (max 0 (min (sub1 steps) (exact-floor (* y steps)))))
  (define u (- (* x steps) i))
  (define v (- (* y steps) j))
  (define a (corner-height t i j))
  (define b (corner-height t (add1 i) j))
  (define c (corner-height t i (add1 j)))
  (define d (corner-height t (add1 i) (add1 j)))
  (if (>= u v)
      (+ (* (- 1 u) a) (* (- u v) b) (* v d))
      (+ (* (- 1 v) a) (* (- v u) c) (* u d))))

;; Keep the departure datum fixed during a flight, even when new edge
;; samples arrive. It is recomputed when the departure coordinates change.
(define departure-key #f)
(define departure-datum #f)
(define (departure-height departure)
  (define p (map-location departure))
  (unless (equal? p departure-key)
    (set! departure-key p)
    (set! departure-datum #f))
  (define t (tile-at p))
  (when (and (not departure-datum) (scenery-ref 'elevation t))
    (set! departure-datum
          (surface-height t (- (location-x p) (floor (location-x p)))
                          (- (location-y p) (tile-y t)))))
  departure-datum)

(define (terrain-ready? departure) (number? (departure-height departure)))

;; CAMERA: turn east/north into right/ahead, then apply pitch and roll.
(define (rotation angle)
  (define c (cos (degrees->radians angle)))
  (define s (sin (degrees->radians angle)))
  (lambda (x y) (values (- (* x c) (* y s)) (+ (* x s) (* y c)))))

(define (wrapped-difference x origin)
  (define d (- x origin))
  (- d (* tile-count (floor (+ (/ d tile-count) 0.5)))))

(define (make-camera plane departure ground)
  (define coordinates (plane-coordinates plane departure))
  (define p (map-location coordinates))
  (define scale (/ (* 2 pi 6378137
                     (cos (degrees->radians (max -85.051128 (min 85.051128 (degree-coordinate-y coordinates))))))
                   tile-count))
  (define eye (+ ground (aircraft-altitude plane) eye-height))
  (define turn (rotation (aircraft-heading plane)))
  (define tilt (rotation (aircraft-pitch plane)))
  (define bank (rotation (aircraft-roll plane)))
  (lambda (x y z)
    (define-values (right ahead)
      (turn (* scale (wrapped-difference x (location-x p))) (* scale (- (location-y p) y))))
    (define-values (up depth) (tilt (- z eye) ahead))
    (define-values (sx sy) (bank right up))
    (vertex sx sy depth)))

;; Near-plane clipping prevents division by zero and inverted polygons.
(define (in-front? v) (>= (vertex-depth v) near-distance))
(define (crossing a b)
  (define t (/ (- near-distance (vertex-depth a)) (- (vertex-depth b) (vertex-depth a))))
  (vertex (+ (vertex-x a) (* t (- (vertex-x b) (vertex-x a))))
          (+ (vertex-y a) (* t (- (vertex-y b) (vertex-y a)))) near-distance))
(define (clip vertices)
  (define (edge a b)
    (cond [(and (in-front? a) (in-front? b)) (list b)]
          [(in-front? a) (list (crossing a b))]
          [(in-front? b) (list (crossing a b) b)]
          [else '()]))
  (append-map edge (cons (last vertices) (drop-right vertices 1)) vertices))

(define (project v)
  (define ratio (/ focal-length (vertex-depth v)))
  (cons (+ (/ width 2) (* ratio (vertex-x v))) (- horizon-y (* ratio (vertex-y v)))))

(define (visible-piece vertices color-at line-width)
  (define clipped
    (cond [(andmap in-front? vertices) vertices]
          [(ormap in-front? vertices) (clip vertices)]
          [else '()]))
  (and (>= (length clipped) (if line-width 2 3))
       (let ([points (map project clipped)])
         (and (not (or (andmap (lambda (p) (< (car p) 0)) points)
                       (andmap (lambda (p) (> (car p) width)) points)
                       (andmap (lambda (p) (< (cdr p) 0)) points)
                       (andmap (lambda (p) (> (cdr p) height)) points)))
              (let ([depth (/ (apply + (map vertex-depth clipped)) (length clipped))])
                (piece depth points (color-at depth) line-width))))))

;; Use elevation slope for hill shading and real vector polygons for water.
(define (terrain-color wet? slope depth)
  (define fog (min 0.85 (/ depth 22000)))
  (define shade (max -30 (min 30 (exact-round (/ slope 3)))))
  (define base (if wet? '(66 118 147) (list (+ 111 shade) (+ 133 shade) (+ 83 shade))))
  (apply make-object color%
         (map (lambda (a b) (exact-round (+ (* (- 1 fog) a) (* fog b)))) base '(175 199 208))))

(define (tile-pieces t camera)
  (define scenery (scenery-ref 'features t))
  (define water (and scenery (features-water scenery)))
  (define (place x y z) (camera (+ (tile-x t) x) (+ (tile-y t) y) z))
  (define heights (scenery-ref 'elevation t))
  (define zs (for*/vector ([j (in-range (add1 steps))] [i (in-range (add1 steps))])
               (if (and (< 0 i steps) (< 0 j steps))
                   (grid-ref heights i j)
                   (corner-height t i j))))
  (define grid (for*/vector ([j (in-range (add1 steps))] [i (in-range (add1 steps))])
                 (place (/ i steps 1.0) (/ j steps 1.0) (grid-ref zs i j))))
  (define (cell i j)
    (define a (grid-ref grid i j))
    (define b (grid-ref grid (add1 i) j))
    (define c (grid-ref grid i (add1 j)))
    (define d (grid-ref grid (add1 i) (add1 j)))
    (define wet? (and water (vector-ref water (+ i (* j steps)))))
    (define slope (- (grid-ref zs (add1 i) j) (grid-ref zs i (add1 j))))
    (define (color depth) (terrain-color wet? slope depth))
    (filter-map (lambda (triangle) (visible-piece triangle color #f))
                (list (list a b d) (list a d c))))
  ;; Preserve real runways; ordinary streets are omitted to reduce draw cost.
  (define (runway-pieces street)
    (define vertices
      (for/list ([p (road-points street)])
        (define x (car p))
        (define y (cdr p))
        (place x y (+ 2 (surface-height t (max 0 (min 1 x)) (max 0 (min 1 y)))))))
    (if (< (length vertices) 2) '()
        (filter-map (lambda (a b) (visible-piece (list a b) (lambda (_) "dimgray") 3))
                    (drop-right vertices 1) (rest vertices))))
  (append (append* (for*/list ([j (in-range steps)] [i (in-range steps)]) (cell i j)))
          (if scenery (append-map runway-pieces (filter road-runway? (features-streets scenery))) '())))

;; render-terrain : Aircraft DegreeCoordinate Image -> Image
;; Painter's algorithm: far polygons first, near polygons last.
(define (render-terrain plane departure sky)
  (define ground (departure-height departure))
  (if (not ground) sky
      (let* ([camera (make-camera plane departure ground)]
             [nearby (tiles-around (map-location (plane-coordinates plane departure)))]
             [loaded (filter (lambda (t) (scenery-ref 'elevation t)) nearby)]
             [pieces (append-map (lambda (t) (tile-pieces t camera)) loaded)]
             [bitmap (make-bitmap width height)]
             [dc (new bitmap-dc% [bitmap bitmap])])
        (for ([p (sort pieces > #:key piece-depth)])
          (send dc set-pen (piece-color p) (or (piece-line-width p) 1) 'solid)
          (if (piece-line-width p)
              (send dc draw-lines (piece-points p))
              (begin (send dc set-brush (piece-color p) 'solid)
                     (send dc draw-polygon (piece-points p)))))
        (send dc set-bitmap #f)
        (overlay bitmap sky))))
