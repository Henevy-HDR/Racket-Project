;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-intermediate-lambda-reader.ss" "lang")((modname mapping) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #f #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: mapping.rkt
; Date: 1.12.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: projects flight positions onto OpenStreetMap tiles and loads tiles.


(require 2htdp/image)
(require math/base)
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


(: coordinates->tile-columns (DegreeCoordinate Number -> Posn))
; Projects longitude and latitude to integer Web Mercator tile coordinates.

(define (coordinates->tile-columns coordinates zoom)
  (local [(define n (expt 2 zoom))
          (define longitude (degree-coordinate-x coordinates))
          (define latitude (degree-coordinate-y coordinates))
          ;; Web Mercator wraps longitude and ends short of the poles.
          (define x (- longitude (* 360 (floor (/ (+ longitude 180) 360)))))
          (define y (degrees->radians (max -85.051128 (min 85.051128 latitude))))]
    (make-posn (exact-floor (* n (/ (+ x 180) 360)))
               (exact-floor (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi)))))))

(: get-url (Posn Number -> String))
; interpretation: constructs the URL address of 
; a tile in the OSM website from coordinates and zoom level

(define (get-url coordinates zoom-level)
  (string-append OSM_base_url "/" (number->string zoom-level) "/"
                 (number->string (posn-x coordinates)) "/"
                 (number->string (posn-y coordinates)) image_extension))

(: position->tile-url (Position DegreeCoordinate Number -> String))
(define (position->tile-url distance origin zoom)
  (get-url (coordinates->tile-columns (distance->degree-coord distance origin) zoom) zoom))

(: load-tile-from-url (String -> Image))
; returns the tile for a specific OSM's URL 

(define (load-tile-from-url url)
  (bitmap/url url))


(: deg_coordinates->tile (Position DegreeCoordinate Number -> Image))

(define (deg_coordinates->tile distance coordinates zoom)
  (load-tile-from-url (get-url (coordinates->tile-columns (distance->degree-coord distance coordinates) zoom) zoom))
  )


(: altitude->zoom (Number -> Integer))
;; Altitude is in metres. Higher flight uses wider map coverage.
(define (altitude->zoom altitude)
  (cond
    [(< altitude 12500) (max 10 (- 19 (exact-floor (/ (max 0 altitude) 250))))]
    [(< altitude 15000) 9]
    [(< altitude 30000) 8]
    [(< altitude 50000) 7]
    [(< altitude 70000) 6]
    [(< altitude 85000) 5]
    [(< altitude 100000) 4]
    [else 3]))

(provide deg_coordinates->tile)
(provide altitude->zoom)
(provide position->tile-url)

; tests

(define TESTP (make-degree-coordinate 11.3465 44.4942)) ; test Position
(define DISTP (make-Position 0 0 0)) ; test distance
(check-expect (position->tile-url DISTP TESTP 15)
              "https://tile.openstreetmap.org/15/17416/11852.png")
(check-expect
 (position->tile-url DISTP (make-degree-coordinate 180 -90) 15)
 "https://tile.openstreetmap.org/15/0/32767.png")
(check-expect (map altitude->zoom (list -1 0 749.9 750.0 1499 1500 6749 6750 12499 12500 100000))
              (list 19 19 19 18 18 17 11 10 10 9 3))
