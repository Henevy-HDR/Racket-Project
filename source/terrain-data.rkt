#lang racket/base

;; Real Terrarium elevation PNGs and Shortbread vector tiles.
;; Original project: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix.
;; A single background worker downloads one tile at a time.

(require net/http-client openssl racket/class racket/draw racket/list
         racket/match racket/port racket/sequence
         (only-in racket/sandbox with-limits))

(provide (struct-out tile) (struct-out features) (struct-out road) terrain-steps
         read-elevation read-features request-scenery! scenery-ref)

(struct tile (zoom x y) #:transparent)

(struct road (points runway?) #:transparent)

(struct features (water streets) #:transparent)

(define terrain-steps 32)

;; Sample ARGB bitmap pixels in row-major order.
(define (bitmap-samples bitmap positions convert)
  (define side (send bitmap get-width))
  (define pixels (make-bytes (* 4 side side)))     ; 4 bytes per pixel: alpha, red, green, blue
  (send bitmap get-argb-pixels 0 0 side side pixels)
  (for*/vector ([y positions] [x positions])
    (define i (* 4 (+ x (* y side))))              ; where pixel (x, y) starts
    (convert (bytes-ref pixels i) (bytes-ref pixels (+ i 1))
             (bytes-ref pixels (+ i 2)) (bytes-ref pixels (+ i 3)))))

;; Terrarium: red * 256 + green + blue / 256 - 32768 metres.
(define (read-elevation payload)
  (define bitmap (read-bitmap (open-input-bytes payload) 'png))
  (unless (and (send bitmap ok?) (= (send bitmap get-width) 256) (= (send bitmap get-height) 256))
    (error 'read-elevation "expected a 256 x 256 PNG"))
  (bitmap-samples bitmap
                  (append (range 0 256 (/ 256 terrain-steps)) '(255))
                  (lambda (alpha red green blue)
                    (+ (* 256 red) green (/ blue 256.0) -32768))))

;; Rasterize real water polygons with odd-even fill (islands remain land).
(define (water-cells polygons)
  (define size (* 8 terrain-steps))
  (define dc (new bitmap-dc% [bitmap (make-bitmap size size)]))
  (send dc set-scale size size)                    ; tile points (0..1) to pixels
  (send dc set-pen "black" 0 'transparent)         ; fill only, no outline
  (send dc set-brush "blue" 'solid)
  (for ([polygon polygons])
    (define area (new dc-path%))
    (for ([outline polygon])
      (send area move-to (car (first outline)) (cdr (first outline)))
      (send area lines (rest outline))
      (send area close))
    (send dc draw-path area 0 0 'odd-even))
  (bitmap-samples (send dc get-bitmap) (range 4 size 8)   ; the centre of each cell
                  (lambda (alpha red green blue) (> alpha 127))))

;; Minimal protobuf / Mapbox vector-tile decoder retained from the original.
(define (varint input)
  (let loop ([shift 0] [total 0])
    (define byte (read-byte input))
    (unless (and (byte? byte) (< shift 70)) (error 'varint "invalid integer"))
    (define value (+ total (arithmetic-shift (bitwise-and byte 127) shift)))
    (if (< byte 128) value (loop (+ shift 7) value))))

(define (read-all payload read-value)
  (define input (open-input-bytes payload))
  (let loop ([values '()])
    (if (eof-object? (peek-byte input)) (reverse values)
        (loop (cons (read-value input) values)))))

(define (fields payload)
  (read-all payload
            (lambda (input)
              (define key (varint input))
              (cons (arithmetic-shift key -3)                  ; field number
                    (case (bitwise-and key 7)                  ; wire type
                      [(0) (varint input)]                     ; an integer
                      [(1) (read-bytes 8 input)]               ; an 8-byte number
                      [(2) (read-bytes (varint input) input)]  ; a length, then bytes
                      [(5) (read-bytes 4 input)]
                      [else (error 'fields "unsupported wire type")])))))

(define (field message number [default #f])
  (cond [(assv number message) => cdr] [else default]))

(define (repeated message number)
  (for/list ([entry message] #:when (= (car entry) number)) (cdr entry)))

(define (geometry payload extent)
  (define (zigzag n) (if (odd? n) (- (quotient (add1 n) 2)) (quotient n 2)))
  (let loop ([numbers (read-all payload varint)] [x 0] [y 0] [paths '()])
    (match numbers
      ['() (reverse (map reverse paths))]          ; the paths were built backwards
      [(cons 15 more) (loop more x y paths)]        ; ClosePath: 7 + 8 × 1
      [(list* command dx dy more)
       (define new-x (+ x (zigzag dx)))
       (define new-y (+ y (zigzag dy)))
       (define point (cons (/ new-x extent 1.0) (/ new-y extent 1.0)))   ; as decimals 0..1
       (loop (if (>= command 16) (cons (- command 8) more) more)       ; points left: count - 1
             new-x new-y
             (if (= (bitwise-and command 7) 1)
                 (cons (list point) paths)                             ; MoveTo
                 (cons (cons point (first paths)) (rest paths))))]))) ; LineTo

;; Retain the original public Features/Road representation.
(define street-kinds
  '(#"motorway" #"trunk" #"primary" #"secondary" #"tertiary"
    #"motorway_link" #"trunk_link" #"primary_link" #"secondary_link" #"runway" #"taxiway"))

(define (read-features payload)
  (define shapes (append-map layer-shapes (repeated (fields payload) 3)))
  (features (water-cells (filter list? shapes))   ; polygons are lists, roads are structs
            (filter road? shapes)))

(define (layer-shapes raw-layer)
  (define layer (fields raw-layer))
  (define name (field layer 1))
  (define water? (member name '(#"ocean" #"water_polygons")))
  (define streets? (member name '(#"streets" #"street_polygons")))
  (define keys (list->vector (repeated layer 3)))
  (define tag-values (list->vector (map fields (repeated layer 4))))
  (define extent (field layer 5 4096))

  (define (feature-shapes raw-feature)
    (define feature (fields raw-feature))
    (define type (field feature 3))
    (define shape (field feature 4))
    (define tags              ; ocean areas have no tags, hence the default
      (for/hash ([pair (in-slice 2 (read-all (field feature 2 #"") varint))])
        (values (vector-ref keys (first pair)) (vector-ref tag-values (second pair)))))
    (define (tag name type) (field (hash-ref tags name '()) type))
    (define kind (tag #"kind" 1))
    (cond
      [(and water? (eqv? type 3) (not (equal? kind #"glacier")))
       (list (geometry shape extent))]
      [(and streets? (memv type '(2 3)) (member kind street-kinds)
            (not (eqv? (tag #"tunnel" 7) 1)))
       (for/list ([path (geometry shape extent)])
         (define points (if (= type 3) (append path (list (first path))) path))
         (road points (equal? kind #"runway")))]
      [else '()]))

  (if (or water? streets?) (append-map feature-shapes (repeated layer 2)) '()))

(define vector-host (or (getenv "RACKET_FLIGHT_VECTOR_HOST") "vector.openstreetmap.org"))
(define vector-path (or (getenv "RACKET_FLIGHT_VECTOR_PATH") "/shortbread_v1/"))

(define (download host path)
  (define-values (status headers body)
    (http-sendrecv host path #:ssl? (ssl-secure-client-context)   ; checks the certificate
                   #:headers '("User-Agent: Racket-Fly-Simulator-Terrain/0.1")))
  (define answer (port->bytes body #:close? #t))
  (unless (regexp-match? #rx#" 200 " status) (error 'download "~a" status))
  answer)

(define (load-tile key)
  (match-define (cons layer (tile zoom x y)) key)
  (define name (format "~a/~a/~a" zoom x y))
  (if (eq? layer 'elevation)
      (read-elevation (download "s3.amazonaws.com"
                                (string-append "/elevation-tiles-prod/terrarium/" name ".png")))
      (read-features (download vector-host (string-append vector-path name ".mvt")))))

;; Failed requests are retried after 30 seconds; timeout after 8 seconds.
(define (fetch-tile key)
  (with-handlers ([exn:fail? (lambda (failure) (+ (current-seconds) 30))])
    (with-limits 8 #f (load-tile key))))

;; A number in the cache is a retry timestamp; other values are decoded tiles.
(define tiles (make-hash))

(define loading #f)

(define (scenery-ref layer tile)
  (define data (hash-ref tiles (cons layer tile) #f))
  (and (not (number? data)) data))

;; Retain only the current neighbourhood and the departure datum.
(define (request-scenery! keys)
  (for ([key (hash-keys tiles)] #:unless (member key keys))
    (hash-remove! tiles key))
  (define (missing? key)
    (define data (hash-ref tiles key #f))
    (or (not data) (and (number? data) (>= (current-seconds) data))))
  (define next (and (not loading) (findf missing? keys)))
  (when next
    (set! loading next)
    (thread (lambda ()
              (hash-set! tiles next (fetch-tile next))
              (set! loading #f))))
  (void))
