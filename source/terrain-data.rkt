#lang htdp/asl

;; Real geographic elevations, downloaded as Terrarium PNG images.
;; Original project: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix.
(require sludges)
(require racket/private/reqprov)
(require (only-in 2htdp/image bitmap/url image->color-list image-width image-height
                  color-red color-green color-blue color-alpha))
(require (only-in racket/base thread with-handlers exn:fail? hash-keys))
(require (only-in racket/base findf bitwise-bit-set?
                  [read read-datum] [call-with-input-file read-data-file]))
(require racket/runtime-path)
(require (only-in net/url-connect current-https-protocol))
(require (only-in racket/sandbox with-limits))

(define-struct tile ([zoom Integer] [x Integer] [y Integer]))

;; Each tile has (terrain-steps + 1)^2 elevation samples in row-major order.
(define-type TerrainMeshSteps (enum 1 2 4 8 16 32 64 128 256))
(: terrain-steps TerrainMeshSteps)
(define terrain-steps 16)

;; Offline lake masks use the same zoom and grid as the terrain mesh.
;; Each integer stores 256 bits: bit j*16+i corresponds to cell (i,j).
;; A missing tile (or a different mesh resolution) is treated as land.
(define-runtime-path WATER-MASK-FILE "../resources/terrain/water-masks.rktd")
(define lake-masks
  (local [(define masks (make-hash))
          (define rows
            (with-handlers ([exn:fail? (lambda (failure) empty)])
              (read-data-file WATER-MASK-FILE read-datum)))]
    (begin
      (for-each (lambda (row)
                  (hash-set! masks (make-tile 12 (first row) (second row)) (third row)))
                rows)
      masks)))

(define (lake-mask t)
  (if (= terrain-steps 16) (hash-ref lake-masks t 0) 0))

;; i and j are the cell column and row, not the shared vertex indices.
(define (water-cell? mask i j)
  (bitwise-bit-set? mask (+ i (* j terrain-steps))))

;; Terrarium stores elevation in metres in the RGB channels of an opaque PNG.
(define (color->elevation pixel)
  (if (= (color-alpha pixel) 255)
      (+ (* 256 (color-red pixel)) (color-green pixel)
         (/ (color-blue pixel) #i256.0) -32768)
      (error 'color->elevation "expected an opaque elevation pixel")))

;; Sample the image at regularly spaced pixels. The last sample is pixel 255;
;; terrain.rkt uses the adjoining tile's first sample on shared boundaries.
(: read-elevation (Image -> Vector))
(define (read-elevation image)
  (if (and (= (image-width image) 256) (= (image-height image) 256))
      (local [(define pixels (list->vector (image->color-list image)))
              (define side (add1 terrain-steps))
              (define (pixel-index i) (min 255 (* i (/ 256 terrain-steps))))]
        (build-vector (sqr side)
          (lambda (k)
            (color->elevation
             (vector-ref pixels (+ (pixel-index (remainder k side))
                                   (* 256 (pixel-index (quotient k side)))))))))
      (error 'read-elevation "expected a 256 x 256 elevation image")))

;; Like mapping.rkt, construct the URL and let bitmap/url load the image.
(define (elevation-url t)
  (string-append "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/"
                 (number->string (tile-zoom t)) "/"
                 (number->string (tile-x t)) "/"
                 (number->string (tile-y t)) ".png"))

;; Only the download worker changes its HTTPS parameter. Verify the server's
;; certificate; stop a slow request after eight seconds and retry later.
(define (fetch-tile t)
  (with-handlers ([exn:fail? (lambda (failure) (+ (current-seconds) 30))])
    (begin
      (current-https-protocol 'secure)
      (with-limits 8 #false (read-elevation (bitmap/url (elevation-url t)))))))

;; Cache entries are elevation vectors, or a retry time after a failed request.
(define tiles (make-hash))
(define loading #false)

(define (scenery-ref t)
  (local [(define data (hash-ref tiles t #false))]
    (if (number? data) #false data)))

;; A missing tile can be downloaded now. A failed tile must wait for its retry.
(define (tile-needed? t)
  (local [(define data (hash-ref tiles t #false))]
    (or (false? data) (and (number? data) (>= (current-seconds) data)))))

;; Mark the request as pending BEFORE launching the worker. Only this worker
;; publishes its completed elevation vector (or retry time) and clears loading.
(define (start-download t)
  (begin
    (set! loading t)
    (thread (lambda ()
              (begin (hash-set! tiles t (fetch-tile t))
                     (set! loading #false))))
    (void)))

;; Keep the departure tile and nearby tiles only. At most one download is
;; pending, so the cockpit remains responsive and requests are not duplicated.
(define (request-scenery! nearby)
  (begin
    (for-each (lambda (t) (hash-remove! tiles t))
              (filter (lambda (t) (not (member? t nearby))) (hash-keys tiles)))
    (when (false? loading)
      (local [(define next (findf tile-needed? nearby))]
        (unless (false? next) (start-download next))))
    (void)))

(provide make-tile tile? tile-zoom tile-x tile-y
         terrain-steps read-elevation request-scenery! scenery-ref lake-mask water-cell?)
