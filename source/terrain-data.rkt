#lang htdp/asl

;; Real geographic elevations, downloaded as Terrarium PNG images.
;; Original project: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix.
(require sludges)
(require racket/private/reqprov)
(require (only-in 2htdp/image bitmap/url image->color-list image-width image-height
                  color-red color-green color-blue color-alpha))
(require (only-in racket/base thread with-handlers exn:fail? hash-keys))
(require (only-in racket/base findf))
(require (only-in net/url-connect current-https-protocol))
(require (only-in racket/sandbox with-limits))

(define-struct tile ([zoom Integer] [x Integer] [y Integer]))

;; Each tile has (terrain-steps + 1)^2 elevation samples in row-major order.
(define-type TerrainMeshSteps (enum 1 2 4 8 16 32 64 128 256))
(: terrain-steps TerrainMeshSteps)
(define terrain-steps 16)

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

;; Keep the departure tile and nearby tiles only. One background download at
;; a time avoids blocking the cockpit or flooding the elevation server.
(define (request-scenery! nearby)
  (local [(define (missing? t)
            (local [(define data (hash-ref tiles t #false))]
              (or (false? data) (and (number? data) (>= (current-seconds) data)))))
          (define (start-download t)
            (begin
              (set! loading t)
              (thread (lambda ()
                        (begin (hash-set! tiles t (fetch-tile t))
                               (set! loading #false))))
              (void)))]
    (begin
      (for-each (lambda (t) (hash-remove! tiles t))
                (filter (lambda (t) (not (member? t nearby))) (hash-keys tiles)))
      (when (false? loading)
        (local [(define next (findf missing? nearby))]
          (unless (false? next) (start-download next))))
      (void))))

(provide make-tile tile? tile-zoom tile-x tile-y
         terrain-steps read-elevation request-scenery! scenery-ref)
