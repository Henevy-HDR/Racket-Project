#lang htdp/asl

;; Generic 3D rendering. No geographic or aircraft dependencies.
(require sludges)
(require racket/private/reqprov)
;; Only system-level operations are imported from full Racket.
(require (only-in racket/base [cons screen-pair] [car pair-x] [cdr pair-y]
                  keyword-apply string->keyword thread thread-wait
                  make-parallel-thread-pool))
(require (only-in racket/list filter-map last drop-right))
(require (only-in racket/math degrees->radians exact-round))
(require (only-in racket/vector vector-map))
(require (only-in racket/class new send make-object))
(require (only-in racket/draw make-bitmap bitmap-dc% color%))
(require (only-in 2htdp/image overlay))

;; Camera configuration: pixels, except near-distance and fog-distance (metres).
(define width 960)
(define height 540)
(define focal-length 150)
(define horizon-y 140)
(define near-distance #i3.0)
(define fog-distance 22000)

;; Sludges checks the worker-count configuration. One worker disables parallelism.
(define-type RenderWorkerCount (integer-from-to 1 64))
(: render-workers RenderWorkerCount)
(define render-workers 8)
(define render-pool
  (if (> render-workers 1) (make-parallel-thread-pool render-workers) #false))

;; World axes: x = east/right, y = north/forward, z = up, in metres.
;; A Face stores three indices into a Mesh's shared vertex vector and an RGB list.
;; Camera angles are degrees. Vertex is a point after camera transformation.
;; Piece contains a projected polygon, its average depth and its RGB color.
(define-struct vec3 (x y z))
(define-struct camera (position heading pitch roll))
(define-struct face (a b c color))
(define-struct mesh (vertices faces))
(define-struct vertex (x y depth))
(define-struct piece (depth points color))

;; rotation : Number -> (Number Number -> Posn)
;; Precompute sin and cos once per angle, not once for every vertex.
(define (rotation angle)
  (local [(define c (cos (degrees->radians angle)))
          (define s (sin (degrees->radians angle)))]
    (lambda (x y)
      (make-posn (- (* x c) (* y s)) (+ (* x s) (* y c))))))

;; camera-transform : Camera -> (Vec3 -> Vertex)
;; Translate to the eye, rotate for heading, then pitch and bank.
(define (camera-transform view)
  (local [(define origin (camera-position view))
          (define turn (rotation (camera-heading view)))
          (define tilt (rotation (camera-pitch view)))
          (define bank (rotation (camera-roll view)))]
    (lambda (p)
      (local [(define horizontal
                (turn (- (vec3-x p) (vec3-x origin))
                      (- (vec3-y p) (vec3-y origin))))
              (define vertical
                (tilt (- (vec3-z p) (vec3-z origin)) (posn-y horizontal)))
              (define screen (bank (posn-x horizontal) (posn-x vertical)))]
        (make-vertex (posn-x screen) (posn-y screen) (posn-y vertical))))))

(define (in-front? v) (>= (vertex-depth v) near-distance))

;; Intersect an edge with the near plane by linear interpolation.
;; This is called only when its endpoints lie on opposite sides of that plane.
(define (crossing a b)
  (local [(define t (/ (- near-distance (vertex-depth a))
                       (- (vertex-depth b) (vertex-depth a))))]
    (make-vertex (+ (vertex-x a) (* t (- (vertex-x b) (vertex-x a))))
                 (+ (vertex-y a) (* t (- (vertex-y b) (vertex-y a))))
                 near-distance)))

;; Clip each polygon edge, including the edge from the last vertex to the first.
;; Never project a point behind the near plane: division by depth would be wrong.
(define (clip vertices)
  (local [(define (edge a b)
            (cond [(and (in-front? a) (in-front? b)) (list b)]
                  [(in-front? a) (list (crossing a b))]
                  [(in-front? b) (list (crossing a b) b)]
                  [else empty]))]
    (if (empty? vertices) empty
        (foldr append empty (map edge (cons (last vertices) (drop-right vertices 1)) vertices)))))

;; Pinhole camera: screen displacement = focal length * position / depth.
;; racket/draw requires dotted coordinate pairs, rather than ASL Posns.
(define (project v)
  (local [(define ratio (/ focal-length (vertex-depth v)))]
    (screen-pair (+ (/ width 2) (* ratio (vertex-x v)))
                 (- horizon-y (* ratio (vertex-y v))))))

;; Return a projected polygon, or false when the face is not visible.
(define (visible-piece vertices rgb)
  (local [(define clipped
            (cond [(andmap in-front? vertices) vertices]
                  [(ormap in-front? vertices) (clip vertices)]
                  [else empty]))]
    (if (< (length clipped) 3) #false
        (local [(define points (map project clipped))]
          (if (or (andmap (lambda (p) (< (pair-x p) 0)) points)
                  (andmap (lambda (p) (> (pair-x p) width)) points)
                  (andmap (lambda (p) (< (pair-y p) 0)) points)
                  (andmap (lambda (p) (> (pair-y p) height)) points))
              #false
              (local [(define depth (/ (apply + (map vertex-depth clipped))
                                       (length clipped)))]
                (make-piece depth points (fog-color rgb depth))))))))

;; Blend the face's material into the atmospheric color with increasing depth.
;; Workers return numeric RGB lists, not graphical objects.
(define (fog-color rgb depth)
  (local [(define fog (min #i0.85 (/ depth fog-distance)))]
    (map (lambda (a b) (exact-round (+ (* (- 1 fog) a) (* fog b))))
         rgb (list 175 199 208))))

;; Reject a whole mesh only if every vertex is outside the same viewing plane.
;; Multiply the projection inequalities by depth instead of dividing by it:
;; this also works for meshes that cross the near plane.
(define (outside-view? vertices)
  (or (andmap (lambda (v) (not (in-front? v))) vertices)
      (andmap (lambda (v) (< (* focal-length (vertex-x v))
                            (* (- (/ width 2)) (vertex-depth v)))) vertices)
      (andmap (lambda (v) (> (* focal-length (vertex-x v))
                            (* (/ width 2) (vertex-depth v)))) vertices)
      (andmap (lambda (v) (> (* focal-length (vertex-y v))
                            (* horizon-y (vertex-depth v)))) vertices)
      (andmap (lambda (v) (< (* focal-length (vertex-y v))
                            (* (- horizon-y height) (vertex-depth v)))) vertices)))

;; Transform shared vertices once. Invisible meshes never reach face clipping,
;; projection, fog calculations or sorting.
(define (mesh-pieces object transform)
  (local [(define vertices (vector-map transform (mesh-vertices object)))]
    (if (outside-view? (vector->list vertices)) empty
        (filter-map
         (lambda (f)
           (visible-piece (list (vector-ref vertices (face-a f))
                                (vector-ref vertices (face-b f))
                                (vector-ref vertices (face-c f)))
                          (face-color f)))
         (mesh-faces object)))))

;; Native thread accepts keyword arguments. keyword-apply lets ASL call it
;; without importing Racket's application syntax. Keywords must be sorted.
(define (start-render-job task pool)
  (keyword-apply thread
                 (list (string->keyword "keep") (string->keyword "pool"))
                 (list 'results pool) (list task)))

;; Every mesh is independent. Launch all jobs before waiting, then gather
;; results in their original order so equal-depth faces remain deterministic.
;; No worker accesses the geographic cache or writes to the final bitmap.
(define (collect-pieces objects transform pool)
  (local [(define (process object) (mesh-pieces object transform))]
    (if (or (false? pool) (empty? objects) (empty? (rest objects)))
        (foldr append empty (map process objects))
        (local [(define jobs
                  (map (lambda (object)
                         (start-render-job (lambda () (process object)) pool))
                       objects))]
          (foldr append empty
                 (map (lambda (job)
                        (thread-wait job (lambda () (error 'render-scene "Mesh worker failed"))))
                      jobs))))))

;; Painter's algorithm: draw distant faces first. Only this thread owns the DC.
(: render-scene ((ListOf Mesh) Camera Image -> Image))
(define (render-scene objects view background)
  (local [(define transform (camera-transform view))
          (define pieces (collect-pieces objects transform render-pool))
          (define bitmap (make-bitmap width height))
          (define dc (new bitmap-dc% [bitmap bitmap]))
          (define (draw-piece p)
            (local [(define rgb (piece-color p))
                    (define color (make-object color% (first rgb) (second rgb) (third rgb)))]
              (begin (send dc set-pen color 1 'solid)
                     (send dc set-brush color 'solid)
                     (send dc draw-polygon (piece-points p)))))]
    (begin
      (for-each draw-piece (sort pieces (lambda (a b) (> (piece-depth a) (piece-depth b)))))
      (send dc set-bitmap #false)
      (overlay bitmap background))))

(provide make-vec3 vec3? vec3-x vec3-y vec3-z
         make-camera camera? camera-position camera-heading camera-pitch camera-roll
         make-face face? face-a face-b face-c face-color
         make-mesh mesh? mesh-vertices mesh-faces render-scene)
