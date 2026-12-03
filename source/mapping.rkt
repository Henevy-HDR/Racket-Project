;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname mapping) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: mapping.rkt
; Date: 1.12.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
<<<<<<< HEAD
; Purpose: implements the logic to load tiles from OSM
;          (OpenStreetMap) for a certain coordinate and render
;          a map in a tile-sized block format with the aircraft marker
;          (and a red dot at its precise center) displayed at the center.
; TODO: (maybe) create a custom struct for tile columns
;               break functions into smaller ones (eg the
;               x-y ones can be broken into x+y+total)
=======
; Purpose: projects flight positions onto OpenStreetMap tiles and loads tiles.

>>>>>>> a3cf2c95484f64551f27f504bdab8a2e6c81fdbd

(require 2htdp/image)
(require math/base)
(require net/url)
(require json)
(require "model.rkt")
<<<<<<< HEAD

; CONSTANTS
; Display-settings constants
(define zoom-level Number)
; specifies the zoom level for the map, which
; ranges from 0 (the whole world) to 19 (building-level
; zooming)

; Display constants
(define empty-tile (rectangle 100 50 "outline" "black"))
(define red_dot_marker (circle 6 "solid" "red"))
(define airplane_marker (overlay red_dot_marker (scale 0.05 (bitmap "images/airplane_marker.png"))))

=======
>>>>>>> a3cf2c95484f64551f27f504bdab8a2e6c81fdbd

; OSM constants
(define OSM_base_url "https://tile.openstreetmap.org")

(define image_extension ".png")
(define MAP-ORIGIN (make-degree-coordinate 11.3465 44.4942))
;; Local parallel circumference using the WGS 84 equatorial radius in metres.
(define CIRCUMFERENCE-AT-ORIGIN
  (* 2 pi 6378137 (cos (degrees->radians (degree-coordinate-y MAP-ORIGIN)))))

; Open Topo Data (OTD) constants
(define OTD_head_url "https://api.opentopodata.org/v1/srtm90m?locations=")
(define OTD_tail_url "&interpolation=bilinear")



; PART I: functionds for displaying map (numbers -> map)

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
<<<<<<< HEAD
          (define x (degree-coordinate-x coordinates))
          (define y (degrees->radians (degree-coordinate-y coordinates)))]
    (make-posn
     (exact-floor (* n (/ (+ x 180) 360)))
     (exact-floor (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi))))
     )
    )
  )
(define (coordinates->tile-columns-2 coordinates zoom)
  (local [(define n (expt 2 zoom))
          (define x (degree-coordinate-x coordinates))
          (define y (degrees->radians (degree-coordinate-y coordinates)))]
    (make-posn
      (* n (/ (+ x 180) 360))
     (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi)))
     )
    )
  )

(: get-tile-pixel-remainder (DegreeCoordinate Number -> Posn))
; takes the lon and lat coordinates of a point and returns the
; x-y displacement in pixel from the top-left O(0, 0) zero point.

(define (get-tile-pixel-remainder coordinates zoom)
(local [(define n (expt 2 zoom))
          (define x (degree-coordinate-x coordinates))
          (define y (degrees->radians (degree-coordinate-y coordinates)))]
    (make-posn
     (* 256
        (- (* n (/ (+ x 180) 360)) (exact-floor (* n (/ (+ x 180) 360)))))
     (* 256
        (- (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi)))
        (exact-floor (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi)))))
     ))
    )
  )
=======
          (define longitude (degree-coordinate-x coordinates))
          (define latitude (degree-coordinate-y coordinates))
          ;; Web Mercator wraps longitude and ends short of the poles.
          (define x (- longitude (* 360 (floor (/ (+ longitude 180) 360)))))
          (define y (degrees->radians (max -85.051128 (min 85.051128 latitude))))]
    (make-posn (exact-floor (* n (/ (+ x 180) 360)))
               (exact-floor (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi)))))))
>>>>>>> a3cf2c95484f64551f27f504bdab8a2e6c81fdbd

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

(: add_marker_to_map (DegreeCoordinate Number Number Image -> Image))
; add rotated airplane-marker to the map
(define (add_marker_to_map coordinates dir zoom img)
  (place-image  (rotate dir airplane_marker) ; NOTE: offset bases the displacement from the CENTER
               (posn-x (get-tile-pixel-remainder coordinates zoom))
               (posn-y (get-tile-pixel-remainder coordinates zoom)) img))


<<<<<<< HEAD
(: altitude->zoom (Number -> Number))
; takes altitude (0m <-> +infinity) and
; returns a zoom value from 0 to 19

(define (altitude->zoom z)
(cond
  [(and (>= z 0) (< z 10000)) (- 19 (floor (/ z 1000)))]
  [(and (>= z 10000) (< z 12500)) 10]
  [(and (>= z 12500) (< z 15000)) 9]
  [(and (>= z 12500) (< z 30000)) 8]
  [(and (>= z 30000) (< z 50000)) 7]
  [(and (>= z 50000) (< z 70000)) 6]
  [(and (>= z 70000) (< z 85000)) 5]
  [(and (>= z 85000) (< z 100000)) 4]
  [(>= z 100000) 3]
  ))

(: display_map (Position DegreeCoordinate Number Number -> Image))
; Display map with marker based on initial
; coordinate and x-y distance from it

(define (display_map distance coordinates altitude heading)
  (begin
    (display "distance: ") (display distance) (newline)
    (display "coordinates: ") (display coordinates) (newline)
    (display "altitude: ") (display altitude) (newline)
    (add_marker_to_map (distance->degree-coord distance coordinates)
                        (* heading -1)
                        (altitude->zoom altitude)
                        (deg_coordinates->tile distance coordinates (altitude->zoom altitude)))))


(: coordinates->altitude (DegreeCoordinate -> Number))
; fetches the altitude in meters based on the provided
; coordinates (data provided by Open Topo Data (www.opentopodata.org)
; Note: the standard API link (no token required) is the following:
; https://api.opentopodata.org/v1/srtm90m?locations=Y,X&interpolation=cubic
; where Y are the decimal degrees of the latitude and X of the longitude
; (positives: north, east).
; Note 2: interpolation type used: bilinear (approximation using the 4
;         nearest surrounding altitude data

(define (coordinates->altitude coordinates)
0
  )

(: make-topodata-url (DegreeCoordinate -> String))
; takes decimal degree coordinates and returns the
; OTD request link.

(define (make-topodata-url coordinates)
(string-append OTD_head_url (number->string (exact->inexact (/ (round (* (degree-coordinate-y coordinates) 1000)) 1000))) ","
                 (number->string (exact->inexact (/ (round (* (degree-coordinate-x coordinates) 1000)) 1000))) OTD_tail_url))

(define-type Jsexpr (predicate jsexpr?)) ;; CHECK IF IT'S OKAY (???)

(: make-api-request (String -> Jsexpr))
; make an API request to the provided link
; and return the result with a JSON expression

(define (make-api-request url)
(hash-ref (first
  (hash-ref
  (read-json (get-pure-port
 (string->url url))) 'results)) 'elevation))


;(define BOLOGNA (make-degree-coordinate 11.3465 44.4942))
;(define SKOPIA (make-degree-coordinate 21.4250 41.9950))
;(define CURACAO (make-degree-coordinate -68.9361 12.1069))



(provide deg_coordinates->tile)
(provide altitude->zoom)
(provide add_marker_to_map)
(provide display_map)
(provide distance->degree-coord Position DegreeCoordinate)
=======
(: altitude->zoom (Number -> Integer))
;; Treat the single map tile as a 90-degree downward view over flat ground,
;; so its target width is twice the aircraft's altitude in metres.
;; At the map's starting latitude, each zoom level halves the tile width.
(define (altitude->zoom altitude)
  (local [(define ground-width (* 2 (max 1 altitude)))
          (define zoom (log (/ CIRCUMFERENCE-AT-ORIGIN ground-width) 2))]
    (exact-round (max 0 (min 19 zoom)))))

(provide MAP-ORIGIN)
(provide deg_coordinates->tile)
(provide altitude->zoom)
(provide position->tile-url)
>>>>>>> a3cf2c95484f64551f27f504bdab8a2e6c81fdbd
