;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname mapping) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: mapping.rkt
; Date: 1.12.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: projects flight positions onto OpenStreetMap tiles and loads tiles.


(require 2htdp/image)
(require math/base)
(require net/url)
(require json)
(require "model.rkt")

(define airplane_marker (scale 0.05 (bitmap "../resources/images/airplane_marker.png")))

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
      (/ (Position-x posn)
         (* 111320 (cos (degrees->radians
                         (max -85.051128 (min 85.051128
                                              (degree-coordinate-y initial-degree-posn))))))))
   (+ (degree-coordinate-y initial-degree-posn)
                          (/ (Position-y posn) 111320))
                          ))


(: coordinates->tile-columns-raw (DegreeCoordinate Number -> Posn))
;; Web Mercator tile coordinates, including the fractional position in the tile.
;; Longitude wraps at the date line; latitude is limited to the Mercator map.
(define (coordinates->tile-columns-raw coordinates zoom)
  (local [(define n (expt 2 zoom))
          (define longitude (degree-coordinate-x coordinates))
          (define latitude (degree-coordinate-y coordinates))
          (define x (- longitude (* 360 (floor (/ (+ longitude 180) 360)))))
          (define y (degrees->radians (max -85.051128 (min 85.051128 latitude))))]
    (make-posn (* n (/ (+ x 180) 360))
               (* 0.5 n (- 1 (/ (log (+ (tan y) (/ 1 (cos y)))) pi))))))

(: coordinates->tile-columns (DegreeCoordinate Number -> Posn))
;; The integer parts identify the tile to download.
(define (coordinates->tile-columns coordinates zoom)
  (local [(define raw (coordinates->tile-columns-raw coordinates zoom))]
    (make-posn (exact-floor (posn-x raw)) (exact-floor (posn-y raw)))))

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


;; add interpolation for the plane
(: get-tile-pixel-remainder (DegreeCoordinate Number -> Posn))
;; The fractional parts of the same projection give the marker's pixel offset.
(define (get-tile-pixel-remainder coordinates zoom)
  (local [(define raw (coordinates->tile-columns-raw coordinates zoom))
          (define x (posn-x raw))
          (define y (posn-y raw))]
    (make-posn (* 256 (- x (floor x)))
               (* 256 (- y (floor y))))))

(: add_marker_to_map (DegreeCoordinate Number Number Image -> Image))
; add rotated airplane-marker to the map
(define (add_marker_to_map coordinates dir zoom img)
  (place-image  (rotate dir airplane_marker) ; NOTE: offset bases the displacement from the CENTER
               (posn-x (get-tile-pixel-remainder coordinates zoom))
               (posn-y (get-tile-pixel-remainder coordinates zoom)) img))


(define EARTH-RADIUS 6371000) ; mean Earth radius in metres

(: distance-to-point (DegreeCoordinate DegreeCoordinate -> Number))
;; Haversine distance on a spherical Earth. Coordinates store longitude in x
;; and latitude in y, in degrees. Convert to radians before using trig functions.
(define (distance-to-point point1 point2)
  (local [(define lat1 (degrees->radians (degree-coordinate-y point1)))
          (define lat2 (degrees->radians (degree-coordinate-y point2)))
          (define dlat (- lat2 lat1))
          (define dlon (degrees->radians (- (degree-coordinate-x point2)
                                           (degree-coordinate-x point1))))
          (define a (+ (sqr (sin (/ dlat 2)))
                       (* (cos lat1) (cos lat2) (sqr (sin (/ dlon 2))))))
          ;; Clamp rounding errors near antipodal points before taking square roots.
          (define h (max 0 (min 1 a)))]
    (* 2 EARTH-RADIUS (asin (sqrt h)))))

(: has_aircraft_arrived? (DegreeCoordinate DegreeCoordinate Number -> Boolean))
;; Is the aircraft within r metres of the destination (including the boundary)?
;; This checks position only; main.rkt also requires a safe touchdown.
(define (has_aircraft_arrived? a b r)
  (<= (distance-to-point a b) r))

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
(provide add_marker_to_map distance->degree-coord)
(provide coordinates->tile-columns get-tile-pixel-remainder)

(provide coordinates->tile-columns-raw distance-to-point has_aircraft_arrived?)
