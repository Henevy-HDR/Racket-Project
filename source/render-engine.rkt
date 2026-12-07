#lang htdp/asl

;; Generic 3D rendering. No geographic or aircraft dependencies.
(require sludges)
(require racket/private/reqprov)
;; Only system-level operations are imported from full Racket.
(require (only-in racket/base [cons screen-pair] [car pair-x] [cdr pair-y]
                  keyword-apply string->keyword thread thread-wait
                  make-parallel-thread-pool))
(require (only-in racket/list filter-map last drop-right take drop))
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

;; Coordinate systems (metres until projection):
;; Vec3: world x = east, y = north, z = up.
;; Vertex: camera x = right, y = up, depth = forward.
;; Camera: world position and three angles in degrees.
;; Face: three indices into a Mesh's vertex vector, plus an RGB list.
;; Piece: screen polygon, average depth and fog-adjusted RGB color.
(define-struct vec3 (x y z))
(define-struct camera (position heading pitch roll))
(define-struct face (a b c color))
(define-struct mesh (vertices faces))
(define-struct vertex (x y depth))
(define-struct piece (depth points color))

;; camera-transform : Camera -> (Vec3 -> Vertex)
;; Translate to the eye, then rotate for heading, pitch and roll.
;; The three ordinary rotations, for a point relative to the camera, are:
;;   heading: right = ch*x - sh*y; forward = sh*x + ch*y
;;   pitch:   up = cp*z - sp*forward; depth = sp*z + cp*forward
;;   roll:    screen-right = cr*right - sr*up; screen-up = sr*right + cr*up
;; Substitute the first two rotations into the third to obtain the matrix.
;; Compute its coefficients once per frame, not once per vertex.
;; c and s mean cosine and sine; h, p and r mean heading, pitch and roll.
(define (camera-transform view)
  (local [(define origin (camera-position view))
          (define heading (degrees->radians (camera-heading view)))
          (define pitch (degrees->radians (camera-pitch view)))
          (define roll (degrees->radians (camera-roll view)))
          (define ch (cos heading)) (define sh (sin heading))
          (define cp (cos pitch)) (define sp (sin pitch))
          (define cr (cos roll)) (define sr (sin roll))
          ;; First row: screen-horizontal coordinate.
          (define right-x (+ (* cr ch) (* sr sp sh)))
          (define right-y (- (* sr sp ch) (* cr sh)))
          (define right-z (- (* sr cp)))
          ;; Second row: screen-vertical coordinate (up is positive).
          (define up-x (- (* sr ch) (* cr sp sh)))
          (define up-y (- (+ (* sr sh) (* cr sp ch))))
          (define up-z (* cr cp))
          ;; Third row: forward depth, unaffected by roll.
          (define depth-x (* cp sh))
          (define depth-y (* cp ch))]
    (lambda (p)
      (local [(define x (- (vec3-x p) (vec3-x origin)))
              (define y (- (vec3-y p) (vec3-y origin)))
              (define z (- (vec3-z p) (vec3-z origin)))]
        (make-vertex (+ (* right-x x) (* right-y y) (* right-z z))
                     (+ (* up-x x) (* up-y y) (* up-z z))
                     (+ (* depth-x x) (* depth-y y) (* sp z)))))))

(define (in-front? v) (>= (vertex-depth v) near-distance))

;; Intersect an edge with the near plane by linear interpolation.
;; This is called only when its endpoints lie on opposite sides of that plane.
(define (crossing a b)
  (local [(define t (/ (- near-distance (vertex-depth a))
                       (- (vertex-depth b) (vertex-depth a))))]
    (make-vertex (+ (vertex-x a) (* t (- (vertex-x b) (vertex-x a))))
                 (+ (vertex-y a) (* t (- (vertex-y b) (vertex-y a))))
                 near-distance)))

;; Clip one edge against the near plane. The result contains zero, one,
;; or two vertices, depending on which endpoints are inside the view.
(define (clip-edge a b)
  (cond [(and (in-front? a) (in-front? b)) (list b)]
        [(in-front? a) (list (crossing a b))]
        [(in-front? b) (list (crossing a b) b)]
        [else empty]))

;; Pair each vertex with its predecessor (including the closing edge).
;; Join the clipped edges to obtain the polygon in its original winding order.
(define (clip vertices)
  (if (empty? vertices) empty
      (local [(define predecessors (cons (last vertices) (drop-right vertices 1)))]
        (foldr append empty (map clip-edge predecessors vertices)))))

;; Pinhole camera: screen displacement = focal length * position / depth.
;; racket/draw requires dotted coordinate pairs, rather than ASL Posns.
(define (project v)
  (local [(define ratio (/ focal-length (vertex-depth v)))]
    (screen-pair (+ (/ width 2) (* ratio (vertex-x v)))
                 (- horizon-y (* ratio (vertex-y v))))))

;; Reject a polygon only when all its points lie beyond the same screen edge.
(define (outside-screen? points)
  (or (andmap (lambda (p) (< (pair-x p) 0)) points)
      (andmap (lambda (p) (> (pair-x p) width)) points)
      (andmap (lambda (p) (< (pair-y p) 0)) points)
      (andmap (lambda (p) (> (pair-y p) height)) points)))

;; A visible polygon becomes a Piece ready for sorting and drawing.
(define (polygon-piece vertices points rgb)
  (if (or (< (length vertices) 3) (outside-screen? points)) #false
      (local [(define depth (/ (apply + (map vertex-depth vertices))
                               (length vertices)))]
        (make-piece depth points (fog-color rgb depth)))))

;; Three cases: reuse the cached projection, clip a crossing face, or discard.
;; Clipping may turn a triangle into a quadrilateral, which the DC can draw.
(define (visible-piece vertices projected rgb)
  (cond [(andmap in-front? vertices) (polygon-piece vertices projected rgb)]
        [(ormap in-front? vertices)
         (local [(define clipped (clip vertices))]
           (if (< (length clipped) 3) #false
               (polygon-piece clipped (map project clipped) rgb)))]
        [else #false]))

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

;; Read the three values indexed by a face, from either vertex vector.
(define (face-values f cache)
  (list (vector-ref cache (face-a f))
        (vector-ref cache (face-b f))
        (vector-ref cache (face-c f))))

;; Do not divide by depth for points behind the near plane.
(define (project-if-visible v)
  (if (in-front? v) (project v) #false))

;; Transform once, reject off-screen meshes, then project once per vertex.
;; Every face references those same cached coordinates by index.
(define (mesh-pieces object transform)
  (local [(define vertices (vector-map transform (mesh-vertices object)))]
    (if (outside-view? (vector->list vertices)) empty
        (local [(define projected (vector-map project-if-visible vertices))
                (define (face-piece f)
                  (visible-piece (face-values f vertices)
                                 (face-values f projected)
                                 (face-color f)))]
          (filter-map face-piece (mesh-faces object))))))

;; Native thread accepts keyword arguments. keyword-apply lets ASL call it
;; without importing Racket's application syntax. Keywords must be sorted.
(define (start-render-job task pool)
  (keyword-apply thread
                 (list (string->keyword "keep") (string->keyword "pool"))
                 (list 'results pool) (list task)))

;; Split the input into contiguous groups of at most ceil(n / workers).
;; Keeping groups contiguous preserves the original mesh/face ordering, even
;; when the workers finish in a different order.
(define (mesh-batches objects workers)
  (local [(define size (max 1 (ceiling (/ (length objects) workers))))
          (define (split remaining)
            (if (empty? remaining) empty
                (local [(define n (min size (length remaining)))]
                  (cons (take remaining n) (split (drop remaining n))))))]
    (split objects)))

;; A batch is simply a list of meshes processed sequentially.
(define (process-meshes objects transform)
  (foldr append empty (map (lambda (object) (mesh-pieces object transform)) objects)))

(define (wait-for-job job)
  (thread-wait job (lambda () (error 'render-scene "Mesh worker failed"))))

;; Start all jobs before waiting for any of them. Collect in submission order,
;; not completion order, so equal-depth faces retain their original order.
(define (collect-pieces objects transform pool)
  (if (or (false? pool) (empty? objects) (empty? (rest objects)))
      (process-meshes objects transform)
      (local [(define (start-batch batch)
                (start-render-job (lambda () (process-meshes batch transform)) pool))
              (define jobs (map start-batch (mesh-batches objects render-workers)))]
        (foldr append empty (map wait-for-job jobs)))))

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
