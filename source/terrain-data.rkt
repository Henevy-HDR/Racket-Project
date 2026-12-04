#lang racket/base

; Filename: terrain-data.rkt
; Date: 4.12.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: downloads and decodes the scenery tiles that terrain.rkt draws:
;          ground heights from Terrarium elevation tiles, and water, roads
;          and runways from OpenStreetMap Shortbread vector tiles.
;          Downloads run one at a time in a background thread, so the
;          simulation never waits for the network.

(require net/http-client openssl racket/class racket/draw racket/list
         racket/match racket/port racket/sequence
         (only-in racket/sandbox with-limits))

(provide (struct-out tile) (struct-out features) (struct-out road) terrain-steps
         read-elevation read-features request-scenery! scenery-ref)


;; DATA DEFINITIONS
;; Bytes, Byte, Natural and InputPort are Racket's own types.
;; A Bitmap is a bitmap% from racket/draw.

;; A Tile is (tile Natural Natural Natural): one square of the web map.
;; At zoom level z the world map is cut into 2^z × 2^z tiles; x counts the
;; columns eastwards from 180° W, y counts the rows southwards from the
;; map's north edge.
;; Example: (tile 12 2149 1457) is the tile with Lugano, about 7 km wide.
(struct tile (zoom x y) #:transparent)

;; A TilePoint is (cons Number Number): a point inside a tile, x and y from
;; 0 to 1, measured from the tile's north-west corner (x east, y south).
;; Roads that cross the tile's edge can have points slightly outside 0..1.
;; A Path is a (ListOf TilePoint): a line, or the outline of an area.
;; A Polygon is a (ListOf Path): an area given by its outlines. It is filled
;; with the odd-even rule, so an outline inside another one (an island in a
;; lake) makes a hole.

;; A Road is (road (ListOf TilePoint) Boolean): a road, taxiway or runway,
;; drawn as a line through its points. runway? is #t for runways.
(struct road (points runway?) #:transparent)

;; A Shape is one of:
;; - a Polygon (water)
;; - a Road

;; Heights is a (VectorOf Number): the ground heights, in metres above sea
;; level, at the (terrain-steps + 1)² corners of a tile's grid cells, row by
;; row from the north-west corner.
;; A WaterMask is a (VectorOf Boolean): one flag per grid cell, row by row;
;; #t means the cell is water.

;; A Features is (features WaterMask (ListOf Road)): the water and roads of
;; a tile.
(struct features (water streets) #:transparent)

;; A Layer is one of 'elevation or 'features.
;; A Key is (cons Layer Tile): one file to download.
;; A TileData is Heights (for 'elevation) or Features (for 'features).

;; A Message is a (ListOf (cons Natural Field)): a decoded protobuf message,
;; as pairs of field number and value.
;; A Field is a Natural or Bytes.

;; A tile is drawn as a grid of terrain-steps × terrain-steps cells.
(define terrain-steps 16)


;; 1. IMAGES

;; bitmap-samples : Bitmap (ListOf Natural) (Byte Byte Byte Byte -> X) -> (VectorOf X)
;; Calls convert with the alpha, red, green and blue values of the pixel at
;; every (x, y), with x and y taken from positions, row by row.
;; The bitmap must be square.
(define (bitmap-samples bitmap positions convert)
  (define side (send bitmap get-width))
  (define pixels (make-bytes (* 4 side side)))     ; 4 bytes per pixel: alpha, red, green, blue
  (send bitmap get-argb-pixels 0 0 side side pixels)
  (for*/vector ([y positions] [x positions])
    (define i (* 4 (+ x (* y side))))              ; where pixel (x, y) starts
    (convert (bytes-ref pixels i) (bytes-ref pixels (+ i 1))
             (bytes-ref pixels (+ i 2)) (bytes-ref pixels (+ i 3)))))

;; read-elevation : Bytes -> Heights
;; Decodes a Terrarium elevation tile: a 256 × 256 PNG whose pixels store
;; heights as red × 256 + green + blue / 256 - 32768 metres. We read every
;; (256 / terrain-steps)th pixel, and pixel 255 for the far edges.
(define (read-elevation payload)
  (bitmap-samples (read-bitmap (open-input-bytes payload) 'png)
                  (append (range 0 256 (/ 256 terrain-steps)) '(255))
                  (lambda (alpha red green blue)
                    (+ (* 256 red) green (/ blue 256.0) -32768))))

;; water-cells : (ListOf Polygon) -> WaterMask
;; Paints the water polygons on a small bitmap, 8 × 8 pixels per grid cell,
;; and marks a cell as water when the pixel at its centre was painted.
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


;; 2. VECTOR TILES
;; A vector tile is stored in the protobuf format. A message is a sequence
;; of fields, and each field is a key (field number × 8 + wire type)
;; followed by its value. The wire type says how the value is stored. A
;; value can itself be a message: we decode the outer message first, and the
;; nested ones only when we need them.
;; Formats: https://protobuf.dev/programming-guides/encoding/
;;          https://github.com/mapbox/vector-tile-spec/tree/master/2.1
;;          https://shortbread-tiles.org/schema/1.0/
;; Any malformed data raises an error, and fetch-tile turns errors into a
;; retry, so the decoders do not check the data themselves.

;; varint : InputPort -> Natural
;; Reads one protobuf integer. Each byte holds 7 bits of the number, lowest
;; bits first; every byte except the last is 128 or more.
;; Example: the bytes 172 2 give (172 - 128) + 2 × 128 = 300.
;; Termination: each step reads one byte from a finite input.
(define (varint input)
  (let loop ([shift 0] [total 0])
    (define byte (read-byte input))
    (define value (+ total (arithmetic-shift (bitwise-and byte 127) shift)))
    (if (< byte 128) value (loop (+ shift 7) value))))

;; read-all : Bytes (InputPort -> X) -> (ListOf X)
;; Reads values with read-value until the bytes run out.
;; Termination: read-value reads at least one byte each time.
(define (read-all payload read-value)
  (define input (open-input-bytes payload))
  (let loop ()
    (if (eof-object? (peek-byte input)) '() (cons (read-value input) (loop)))))

;; fields : Bytes -> Message
;; Decodes a protobuf message into its fields.
(define (fields payload)
  (read-all payload
            (lambda (input)
              (define key (varint input))
              (cons (arithmetic-shift key -3)                  ; field number
                    (case (bitwise-and key 7)                  ; wire type
                      [(0) (varint input)]                     ; an integer
                      [(1) (read-bytes 8 input)]               ; an 8-byte number
                      [(2) (read-bytes (varint input) input)]  ; a length, then bytes
                      [(5) (read-bytes 4 input)])))))          ; a 4-byte number

;; field : Message Natural [X] -> (U Field X)
;; The value of field number in the message, or default (#f unless given)
;; when the message does not have that field.
(define (field message number [default #f])
  (cond [(assv number message) => cdr] [else default]))

;; repeated : Message Natural -> (ListOf Field)
;; All values of field number in the message, in order.
(define (repeated message number)
  (for/list ([entry message] #:when (= (car entry) number)) (cdr entry)))

;; geometry : Bytes Natural -> (ListOf Path)
;; Decodes the shape of a line or area: a list of commands, each followed by
;; its points. A command is id + 8 × count, where count is its number of
;; points:
;;   MoveTo (id 1)     starts a new path at each point,
;;   LineTo (id 2)     adds each point to the current path,
;;   ClosePath (id 7)  has no points; we skip it, because outlines are
;;                     closed when they are drawn.
;; Each point is a step (dx, dy) from the previous one, zigzag-encoded so
;; that small negative steps stay small: 0, 1, 2, 3, 4 mean 0, -1, 1, -2, 2.
;; Coordinates go from 0 to extent across the tile.
;; Termination: each step removes at least one number from numbers (a
;; command with points left is put back, but its point is used up).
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

;; The kinds of roads we draw: main roads, their ramps, runways and taxiways.
(define street-kinds
  '(#"motorway" #"trunk" #"primary" #"secondary" #"tertiary"
    #"motorway_link" #"trunk_link" #"primary_link" #"secondary_link" #"runway" #"taxiway"))

;; read-features : Bytes -> Features
;; Decodes a Shortbread vector tile into its water and roads. Field 3 of a
;; tile holds its layers.
(define (read-features payload)
  (define shapes (append-map layer-shapes (repeated (fields payload) 3)))
  (features (water-cells (filter list? shapes))   ; polygons are lists, roads are structs
            (filter road? shapes)))

;; layer-shapes : Bytes -> (ListOf Shape)
;; The water and roads of one layer of a vector tile. The fields of a layer:
;; 1 name, 2 features, 3 tag names, 4 tag values, 5 extent (the coordinate
;; range, 4096 unless given). Only the layers "ocean" and "water_polygons"
;; give water, and only "streets" and "street_polygons" give roads.
(define (layer-shapes raw-layer)
  (define layer (fields raw-layer))
  (define name (field layer 1))
  (define water? (member name '(#"ocean" #"water_polygons")))
  (define streets? (member name '(#"streets" #"street_polygons")))
  (define keys (list->vector (repeated layer 3)))
  (define tag-values (list->vector (map fields (repeated layer 4))))
  (define extent (field layer 5 4096))

  ;; feature-shapes : Bytes -> (ListOf Shape)
  ;; The shapes of one feature of the layer. The fields of a feature:
  ;; 2 tags, 3 type (2 line, 3 area), 4 geometry. The tags are pairs of
  ;; positions in keys and tag-values. Water: every area except glaciers.
  ;; Roads: the lines and areas of the kinds in street-kinds, except tunnels.
  ;; The outline of an area is closed by repeating its first point.
  (define (feature-shapes raw-feature)
    (define feature (fields raw-feature))
    (define type (field feature 3))
    (define shape (field feature 4))
    (define tags              ; ocean areas have no tags, hence the default
      (for/hash ([pair (in-slice 2 (read-all (field feature 2 #"") varint))])
        (values (vector-ref keys (first pair)) (vector-ref tag-values (second pair)))))
    ;; tag : Bytes Natural -> (Maybe Field)
    ;; The value of a tag. A value is a message whose field number tells its
    ;; type: 1 for text, 7 for true/false (stored as 1 or 0).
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


;; 3. DOWNLOADS

;; The vector tile server. These environment variables choose another
;; Shortbread server (see docs/README.md).
(define vector-host (or (getenv "RACKET_FLIGHT_VECTOR_HOST") "vector.openstreetmap.org"))
(define vector-path (or (getenv "RACKET_FLIGHT_VECTOR_PATH") "/shortbread_v1/"))

;; download : String String -> Bytes
;; Fetches https://host/path. Raises an error unless the server answers
;; 200 (OK). The OpenStreetMap servers ask every program to give its name.
(define (download host path)
  (define-values (status headers body)
    (http-sendrecv host path #:ssl? (ssl-secure-client-context)   ; checks the certificate
                   #:headers '("User-Agent: Racket-Fly-Simulator-Terrain/0.1")))
  (define answer (port->bytes body #:close? #t))
  (unless (regexp-match? #rx#" 200 " status) (error 'download "~a" status))
  answer)

;; load-tile : Key -> TileData
;; Downloads and decodes the file for a key.
(define (load-tile key)
  (match-define (cons layer (tile zoom x y)) key)
  (define name (format "~a/~a/~a" zoom x y))
  (if (eq? layer 'elevation)
      (read-elevation (download "s3.amazonaws.com"
                                (string-append "/elevation-tiles-prod/terrarium/" name ".png")))
      (read-features (download vector-host (string-append vector-path name ".mvt")))))

;; fetch-tile : Key -> (U TileData Number)
;; Like load-tile, but when anything fails (no network, a bad answer, bad
;; data, or no answer within 8 seconds) it gives the time to try again
;; instead: 30 seconds from now, in the seconds of current-seconds.
(define (fetch-tile key)
  (with-handlers ([exn:fail? (lambda (failure) (+ (current-seconds) 30))])
    (with-limits 8 #f (load-tile key))))


;; 4. DOWNLOAD STATE

;; tiles : (HashOf Key (U TileData Number))
;; The downloaded tiles of the current view. A number marks a failed
;; download and says when to try it again.
(define tiles (make-hash))

;; loading : (Maybe Key)
;; The key being downloaded, or #f. Only one download runs at a time.
(define loading #f)

;; scenery-ref : Layer Tile -> (Maybe TileData)
;; The downloaded data of a tile, or #f when it is not here (yet).
(define (scenery-ref layer tile)
  (define data (hash-ref tiles (cons layer tile) #f))
  (and (not (number? data)) data))

;; request-scenery! : (ListOf Key) -> Void
;; Takes the keys of the current view, the most important first. Forgets the
;; tiles that are not among them. Then, unless a download is running, starts
;; one in the background for the first key that has no data or whose retry
;; time has come; it stores its result in tiles when it is done.
;; Modified state variables: tiles, loading.
(define (request-scenery! keys)
  (for ([key (hash-keys tiles)] #:unless (member key keys))
    (hash-remove! tiles key))
  ;; missing? : Key -> Boolean
  ;; Whether the key still has to be downloaded.
  (define (missing? key)
    (define data (hash-ref tiles key #f))
    (or (not data) (and (number? data) (>= (current-seconds) data))))
  (define next (and (not loading) (findf missing? keys)))
  (when next
    (set! loading next)
    (thread (lambda ()
              (hash-set! tiles next (fetch-tile next))
              (set! loading #f)))))
