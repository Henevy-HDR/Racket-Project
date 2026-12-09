;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname mapping) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: mapping.rkt
; Date: 1.12.2026
; Author: Edoardo Fiorini
; Purpose: projects a geographical (decimal degree) coordinate
;          into a map with a certain zoom, using the API of
;          the Web Mercator-based OpenStreetMap mapping system
;          to fetch the correct tile.
;          Also, it provides functions to add an airplane-marker
;          in the exact place of the map where the point is located.

; Geographical conventions
; a) When a (x, y) degree coordinate is given, it
; always has to be interpreted as x = longitude and
; y = latitude
; b) Positive-negative orientation:
; x: positive east, negative west
; y: positive north, negative south

(require 2htdp/image)
(require math/base)
(require "model.rkt")

; Graphical assets
; Airplane marker icon
(define airplane_marker (scale 0.05 (bitmap "../resources/images/airplane_marker.png")))

; OSM (Open Street Map) constants
; Base URL for API
(define OSM_base_url "https://tile.openstreetmap.org")
; Image extension for tiles
(define OSM_image_extension ".png")

; Startup coordinates
; Standard takeoff location for flight
(define MAP-ORIGIN (make-degree-coordinate 11.3465 44.4942))

; MAP-ORIGIN's parallel circumference using the WGS 84
; (i.e. longitude-latitude reference) equatorial radius in metres.
(define CIRCUMFERENCE-AT-ORIGIN
  (* 2 pi 6378137 (cos (degrees->radians (degree-coordinate-y MAP-ORIGIN)))))

(: distance->degree-coord (Position DegreeCoordinate -> DegreeCoordinate))
; computes the new degree coordinates (from the initial longitudine-latitude
; ones) applying an x-y distance in meters to it, using the local flat-Earth approximation.

(define (distance->degree-coord posn initial-degree-posn)
  (make-degree-coordinate
   (+ (degree-coordinate-x initial-degree-posn)
      ;; Longitude degrees become narrower as latitude increases.
      (/ (Position-x posn)
         (* 111320 (cos (degrees->radians
                         (max -85.051128 (min 85.051128
                                              (degree-coordinate-y initial-degree-posn))))))))
   (+ (degree-coordinate-y initial-degree-posn)
                          (/ (Position-y posn) 111320))))

(: coordinates->tile-columns (DegreeCoordinate Number -> Posn))
; Projects longitude and latitude to integer
; Web Mercator tile coordinates based on zoom level
; (i.e. for a zoom level of 0-19 (19 being high zoom-in),
; it divides the world into a (2^z)x(2^z) grid, for a
; total of 4^z tiles, and returns the x-y columns).

(define (coordinates->tile-columns coordinates zoom)
    (make-posn (exact-floor (posn-x (coordinates->tile-columns-raw coordinates zoom)))
               (exact-floor (posn-y (coordinates->tile-columns-raw coordinates zoom)))))

(: coordinates->tile-columns-raw (DegreeCoordinate Number -> Posn))
; returns the raw (i.e. not floored to the nearest
; integer) longitude and latitude columns.

(define (coordinates->tile-columns-raw coordinates zoom)
  (local [(define n (expt 2 zoom))
          (define longitude (degree-coordinate-x coordinates))
          (define latitude (degree-coordinate-y coordinates))
          (define x (- longitude (* 360 (floor (/ (+ longitude 180) 360)))))
          (define y (degrees->radians (max -85.051128 (min 85.051128 latitude))))]
    (make-posn (* n (/ (+ x 180) 360))
               (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi))))))

(: get-url (Posn Number -> String))
; interpretation: constructs the URL address of a tile
; in the OSM website from the tile columns and the zoom level
; (BASE_URL/{z}/{x}/{y}.png).

(define (get-url coordinates zoom-level)
  (string-append OSM_base_url "/"
                 (number->string zoom-level) "/"
                 (number->string (posn-x coordinates)) "/"
                 (number->string (posn-y coordinates))
                 OSM_image_extension))

(: position->tile-url (Position DegreeCoordinate Number -> String))
; returns the URL for a coordinate by applying to it
; a distance in meters.

(define (position->tile-url distance origin zoom)
  (get-url
   (coordinates->tile-columns
    (distance->degree-coord distance origin) zoom) zoom))

(: load-tile-from-url (String -> Image))
; gives the tile for a specific OSM's URL
; using bitmap/url.

(define (load-tile-from-url url)
  (bitmap/url url))

(: deg_coordinates->tile (Position DegreeCoordinate Number -> Image))
; applies the previously defined functions to directly fetch
; a desired tile from the OSM's API by providing it the
; degree coordinates of a point.
(define (deg_coordinates->tile distance coordinates zoom)
  (load-tile-from-url
   (get-url
    (coordinates->tile-columns
     (distance->degree-coord distance coordinates) zoom) zoom)))

(: get-tile-pixel-remainder (DegreeCoordinate Number -> Posn))
; Calculates the pixel offset of the actual point
; within the standard-OSM 256-pixel tile, starting from the top-left
; corner (i.e. says where in the larger tile-area the
; coordinate really lies).

(define (get-tile-pixel-remainder coordinates zoom)
  (local [
          (define tile-x (posn-x (coordinates->tile-columns-raw coordinates zoom)))
          (define tile-y (posn-y (coordinates->tile-columns-raw coordinates zoom)))]
    (make-posn (* 256 (- tile-x (floor tile-x)))
               (* 256 (- tile-y (floor tile-y))))))

(: add_marker_to_map (DegreeCoordinate Number Number Image -> Image))
; Overlays airplane marker (rotated by the heading of the aicraft) on
; the map with a displacement in pixel equal to what was floored out
; before in order to get the x-y tile columns.
; Note: place-image offsets from the center point, with
; x: positive right, negative left
; y: positive down, negative up

(define (add_marker_to_map coordinates dir zoom img)
  (place-image  (rotate dir airplane_marker)
               (posn-x (get-tile-pixel-remainder coordinates zoom))
               (posn-y (get-tile-pixel-remainder coordinates zoom)) img))

(: altitude->zoom (Number -> Integer))
; Treat the single map tile as a 90-degree downward view over flat ground,
; so its target width is twice the aircraft's altitude in metres.
; At the map's starting latitude, each zoom level halves the tile width.

(: distance-to-point (DegreeCoordinate DegreeCoordinate -> Number))
; calculates the distance in meters using Haversine formula
(define (distance-to-point point1 point2)
                   (local [(define lon1 (degree-coordinate-x point1))
                           (define lat1 (degree-coordinate-y point1))
                           (define lon2 (degree-coordinate-x point2))
                           (define lat2 (degree-coordinate-y point2))
                           (define phi1 (* lat1 (/ pi 180)))
                           (define phi2 (* lat2 (/ pi 180)))
                           (define delta-phi (* (- lat2 lat1) (/ pi 180)))
                           (define delta-lambda (* (- lon2 lon1) (/ pi 180)))
                           (define a (+ (expt (sin (/ delta-phi 2)) 2) (* (cos phi1) (cos phi2) (expt (sin (/ delta-lambda 2)) 2))))
                           (define c (* 2 (atan (sqrt a) (sqrt (- 1 a)))))
                           (define Earth-radius 6371000)]
                     (* Earth-radius c)))

(: has_aircraft_arrived? (DegreeCoordinate DegreeCoordinate Number -> Boolean))
; determines whether the aircraft has reached a certain
; radial distance from a certain point

(define (has_aircraft_arrived? a b r)
(not (> (- (distance-to-point a b) r) 0)))

(define (altitude->zoom altitude)
  (local [(define ground-width (* 2 (max 1 altitude)))
          (define zoom (log (/ CIRCUMFERENCE-AT-ORIGIN ground-width) 2))]
    (exact-round (max 0 (min 19 zoom)))))

(provide MAP-ORIGIN)
(provide deg_coordinates->tile)
(provide altitude->zoom)
(provide position->tile-url)
(provide add_marker_to_map distance->degree-coord)
(provide coordinates->tile-columns get-tile-pixel-remainder)
(provide coordinates->tile-columns-raw)
(provide has_aircraft_arrived?)

; Note on AI for mapping.rkt and map_point_picker.rkt.
; I used Claude Pro and ChatGpt to 
; perform the following operations:
; - automate repetitive tasks (like filling 6 test
;   statements for already specified values);
; - independently perform the mathematical calculations
;   for the tests with my formulas;
; - in the late stages, to understand why 5 families
;   of tests were having issues;
; - to guide me through the implementation of the
;   mathematical models for mapping (I also provided
;   it my code so it could understand the next steps)
; - to understand why the zooming bug of the center
;   coordinates was happening
; - in the late stages, to debug functions in map_point_picker.rkt
;   and to detect whether the issues were in launcher_menu.rkt or not.
; - gather all tests to put them in test.rkt.
;   [Edoardo Fiorini]



