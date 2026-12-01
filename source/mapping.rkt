;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-intermediate-lambda-reader.ss" "lang")((modname mapping) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #f #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: mapping.rkt
; Date: 1.12.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: projects flight positions onto OpenStreetMap tiles and loads tiles.


;; Added network dependencies to make it work
(require math/base)
(require net/url)
(require net/url-connect)
(require racket/draw)
(require srfi/39)
(require "model.rkt")

; OSM constants
(define OSM_base_url "https://tile.openstreetmap.org")
(define image_extension ".png")

(: distance->degree-coord (Position DegreeCoordinate -> DegreeCoordinate))
; computes the new degree coordinates (longitude and latitude) using the
; local flat-earth approximation (most suited for short distances).
; x: positive east, negative west
; y: positive north, negative south

(define (distance->degree-coord posn initial-degree-posn)
  (make-degree-coordinate
   (+ (degree-coordinate-x initial-degree-posn)
                          (/ (Position-x posn) 111320))
   (+ (degree-coordinate-y initial-degree-posn)
                          (/ (Position-y posn) 111320))
                          ))


(: coordinates->tile-position (DegreeCoordinate Number -> Posn))
; Projects longitude and latitude to fractional Web Mercator tile coordinates.

(define (coordinates->tile-position coordinates zoom)
  (local [(define n (expt 2 zoom))
          (define longitude (degree-coordinate-x coordinates))
          (define latitude (degree-coordinate-y coordinates))
          ;; Web Mercator wraps longitude and ends short of the poles.
          (define x (- longitude (* 360 (floor (/ (+ longitude 180) 360)))))
          (define y (degrees->radians (max -85.051128 (min 85.051128 latitude))))]
    (make-posn (* n (/ (+ x 180) 360))
               (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi))))))

(: tile-indices (Posn -> Posn))
(define (tile-indices position)
  (make-posn (exact-floor (posn-x position)) (exact-floor (posn-y position))))

(: coordinates->tile-columns (DegreeCoordinate Number -> Posn))
(define (coordinates->tile-columns coordinates zoom)
  (tile-indices (coordinates->tile-position coordinates zoom)))

(: get-url (Posn Number -> String))
; interpretation: constructs the URL address of 
; a tile in the OSM website from coordinates and zoom level

(define (get-url coordinates zoom-level)
  (string-append OSM_base_url "/" (number->string zoom-level) "/"
                 (number->string (posn-x coordinates)) "/"
                 (number->string (posn-y coordinates)) image_extension))

;; The URL identifies the tile. x and y are fractions measured from its top left.
(define-struct tile-location ([key String] [x Number] [y Number]))

(: position->tile-location (Position DegreeCoordinate Number -> TileLocation))
(define (position->tile-location distance origin zoom)
  (local [(define position
            (coordinates->tile-position (distance->degree-coord distance origin) zoom))
          (define indices (tile-indices position))]
    (make-tile-location (get-url indices zoom)
                        (- (posn-x position) (posn-x indices))
                        (- (posn-y position) (posn-y indices)))))

(: load-tile-from-url (String -> Image))
; returns the tile for a specific OSM's URL 

(define (load-tile-from-url url)
  (parameterize ([current-https-protocol 'secure])
    (call/input-url (string->url url) get-pure-port
                    (lambda (port) (read-bitmap port 'png/alpha))
                    (list "User-Agent: RacketFlySimulator/1.0"))))


(: deg_coordinates->tile (Position DegreeCoordinate Number -> Image))

(define (deg_coordinates->tile distance coordinates zoom)
  (load-tile-from-url (get-url (coordinates->tile-columns (distance->degree-coord distance coordinates) zoom) zoom))
  )


(: altitude->zoom (Number -> Integer))
;; Altitude is in metres. Higher flight uses wider map coverage.
(define (altitude->zoom altitude)
  (cond
    [(< altitude 12500) (max 10 (- 19 (exact-floor (/ (max 0 altitude) 750))))]
    [(< altitude 15000) 9]
    [(< altitude 30000) 8]
    [(< altitude 50000) 7]
    [(< altitude 70000) 6]
    [(< altitude 85000) 5]
    [(< altitude 100000) 4]
    [else 3]))

(provide deg_coordinates->tile)
(provide altitude->zoom)
(provide position->tile-location tile-location-key tile-location-x tile-location-y)

; tests

(define TESTP (make-degree-coordinate 11.3465 44.4942)) ; test Position
(define DISTP (make-Position 0 0 0)) ; test distance
(define START-TILE (position->tile-location DISTP TESTP 15))
(check-expect (tile-location-key START-TILE) "https://tile.openstreetmap.org/15/17416/11852.png")
(check-within (tile-location-x START-TILE) 0.783644 0.000001)
(check-within (tile-location-y START-TILE) 0.294174 0.000001)
(check-expect
 (tile-location-key (position->tile-location DISTP (make-degree-coordinate 180 -90) 15))
 "https://tile.openstreetmap.org/15/0/32767.png")
(check-expect (map altitude->zoom (list -1 0 749.9 750.0 1499 1500 6749 6750 12499 12500 100000))
              (list 19 19 19 18 18 17 11 10 10 9 3))
