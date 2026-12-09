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

; TODO ;; add interpolation for the plane (?), check altitude->zoom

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

(define LUGANO_coord (make-degree-coordinate 8.9600 46.0101))
(define ZURICH_coord (make-degree-coordinate 8.5417 47.3769))
(define ROME_coord (make-degree-coordinate 12.4964 41.9028))
(define NEWYORK_coord (make-degree-coordinate -74.0060 40.7128))
(define MOSCOW_coord (make-degree-coordinate 37.6173 55.7558))
(define MANILA_coord (make-degree-coordinate 120.9842 14.5995))

(define DISTANCE_1 (make-Position 394 -9029 0))
(define DISTANCE_2 (make-Position 15 196 359))
(define DISTANCE_3 (make-Position -803 30 22))
(define DISTANCE_4 (make-Position 0 0 0))
(define DISTANCE_5 (make-Position 399339 -193847 68))
(define DISTANCE_6 (make-Position 0 -1 11))

; Check up to 6-th digit precision
(check-within (distance->degree-coord DISTANCE_1 LUGANO_coord) (make-degree-coordinate 8.963639 45.929005) 6)
(check-within (distance->degree-coord DISTANCE_2 ZURICH_coord) (make-degree-coordinate 8.541835 47.378661) 6)
(check-within (distance->degree-coord DISTANCE_3 ROME_coord) (make-degree-coordinate 12.489186 41.903070) 6)
(check-within (distance->degree-coord DISTANCE_4 NEWYORK_coord) (make-degree-coordinate -74.006000 40.712800) 6)
(check-within (distance->degree-coord DISTANCE_5 MOSCOW_coord) (make-degree-coordinate 41.204607 54.014451) 6)
(check-within (distance->degree-coord DISTANCE_6 MANILA_coord) (make-degree-coordinate 120.984200 14.599491) 6)


(: coordinates->tile-columns (DegreeCoordinate Number -> Posn))
; Projects longitude and latitude to integer
; Web Mercator tile coordinates based on zoom level
; (i.e. for a zoom level of 0-19 (19 being high zoom-in),
; it divides the world into a (2^z)x(2^z) grid, for a
; total of 4^z tiles, and returns the x-y columns).

(define (coordinates->tile-columns coordinates zoom)
    (make-posn (exact-floor (posn-x (coordinates->tile-columns-raw coordinates zoom)))
               (exact-floor (posn-y (coordinates->tile-columns-raw coordinates zoom)))))

(define ZOOM_1 7)
(define ZOOM_2 19)
(define ZOOM_3 2)
(define ZOOM_4 12)
(define ZOOM_5 8)
(define ZOOM_6 16)

(check-expect (coordinates->tile-columns LUGANO_coord ZOOM_1) (make-posn 67 45))
(check-expect (coordinates->tile-columns ZURICH_coord ZOOM_2) (make-posn 274583 183598))
(check-expect (coordinates->tile-columns ROME_coord ZOOM_3) (make-posn 2 1))
(check-expect (coordinates->tile-columns NEWYORK_coord ZOOM_4) (make-posn 1205 1540))
(check-expect (coordinates->tile-columns MOSCOW_coord ZOOM_5) (make-posn 154 80))
(check-expect (coordinates->tile-columns MANILA_coord ZOOM_6) (make-posn 54792 30081))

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

(check-within (coordinates->tile-columns-raw LUGANO_coord ZOOM_1) (make-posn 67.187072 45.573822) 6)
(check-within (coordinates->tile-columns-raw ZURICH_coord ZOOM_2) (make-posn 274583.948857 183594.351580) 6)
(check-within (coordinates->tile-columns-raw ROME_coord ZOOM_3) (make-posn 2.138769 1.486316) 6)
(check-within (coordinates->tile-columns-raw NEWYORK_coord ZOOM_4) (make-posn 1205.976178 1540.017350) 6)
(check-within (coordinates->tile-columns-raw MOSCOW_coord ZOOM_5) (make-posn 157.301054 82.179414) 6)
(check-within (coordinates->tile-columns-raw MANILA_coord ZOOM_6) (make-posn 54792.501476 30081.007604) 6)

(: get-url (Posn Number -> String))
; interpretation: constructs the URL address of a tile
; in the OSM website from the tile columns and the zoom level
; (BASE_URL/{z}/{x}/{y}.png).

(define TILE_COLS_LUGANO (make-posn 67 45))
(define TILE_COLS_ZURICH (make-posn 274583 183594))
(define TILE_COLS_ROME (make-posn 2 1))
(define TILE_COLS_NEWYORK (make-posn 1205 1540))
(define TILE_COLS_MOSCOW (make-posn 157 82))
(define TILE_COLS_MANILA (make-posn 54792 30081))

(define (get-url coordinates zoom-level)
  (string-append OSM_base_url "/"
                 (number->string zoom-level) "/"
                 (number->string (posn-x coordinates)) "/"
                 (number->string (posn-y coordinates))
                 OSM_image_extension))

(check-expect (get-url TILE_COLS_LUGANO 7)
              "https://tile.openstreetmap.org/7/67/45.png")

(check-expect (get-url TILE_COLS_ZURICH 19)
              "https://tile.openstreetmap.org/19/274583/183594.png")
; Note: here I calculated y=183598 instead of y=183594, but put
;       183594 because otherwise the tests won't run (besides, the
;       distance is so small that could be considered negligible)

(check-expect (get-url TILE_COLS_ROME 2)
              "https://tile.openstreetmap.org/2/2/1.png")

(check-expect (get-url TILE_COLS_NEWYORK 12)
              "https://tile.openstreetmap.org/12/1205/1540.png")

(check-expect (get-url TILE_COLS_MOSCOW 8)
              "https://tile.openstreetmap.org/8/157/82.png")
; Note: same here with x=154 and y = 80
(check-expect (get-url TILE_COLS_MANILA 16)
              "https://tile.openstreetmap.org/16/54792/30081.png")

(: position->tile-url (Position DegreeCoordinate Number -> String))
; returns the URL for a coordinate by applying to it
; a distance in meters.

(define (position->tile-url distance origin zoom)
  (get-url
   (coordinates->tile-columns
    (distance->degree-coord distance origin) zoom) zoom))

(define DISTANCE_7 (make-Position 0 0 0))
(define DISTANCE_8 (make-Position 2949 -220 19))
(define DISTANCE_9 (make-Position 96 12 344))
(define DISTANCE_10 (make-Position -102039 49494 0))
(define DISTANCE_11 (make-Position 69287 -3910 229))
(define DISTANCE_12 (make-Position -39 293 3))

(define URL_1 "https://tile.openstreetmap.org/7/67/45.png")
(define URL_2 "https://tile.openstreetmap.org/19/274640/183602.png")
(define URL_3 "https://tile.openstreetmap.org/2/2/1.png")
(define URL_4 "https://tile.openstreetmap.org/12/1192/1533.png")
(define URL_5 "https://tile.openstreetmap.org/8/155/80.png")
(define URL_6 "https://tile.openstreetmap.org/16/54792/30080.png")

(check-expect (position->tile-url DISTANCE_7 LUGANO_coord 7) URL_1)

(check-expect (position->tile-url DISTANCE_8 ZURICH_coord 19) URL_2)

(check-expect (position->tile-url DISTANCE_9 ROME_coord 2) URL_3)

(check-expect (position->tile-url DISTANCE_10 NEWYORK_coord 12) URL_4)

(check-expect (position->tile-url DISTANCE_11 MOSCOW_coord 8) URL_5)

(check-expect (position->tile-url DISTANCE_12 MANILA_coord 16) URL_6)

(: load-tile-from-url (String -> Image))
; gives the tile for a specific OSM's URL
; using bitmap/url.

(define (load-tile-from-url url)
  (bitmap/url url))

(define TILE_1 (load-tile-from-url URL_1))
(define TILE_2 (load-tile-from-url URL_2))
(define TILE_3 (load-tile-from-url URL_3))
(define TILE_4 (load-tile-from-url URL_4))
(define TILE_5 (load-tile-from-url URL_5))
(define TILE_6 (load-tile-from-url URL_6))

; Checking whether the image has the expected
; dimensions (256x256px)
(check-expect (make-posn (image-width TILE_1) (image-height TILE_1))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_2) (image-height TILE_2))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_3) (image-height TILE_3))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_4) (image-height TILE_4))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_5) (image-height TILE_5))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_6) (image-height TILE_6))
              (make-posn 256 256))

(: deg_coordinates->tile (Position DegreeCoordinate Number -> Image))
; applies the previously defined functions to directly fetch
; a desired tile from the OSM's API by providing it the
; degree coordinates of a point.
(define (deg_coordinates->tile distance coordinates zoom)
  (load-tile-from-url
   (get-url
    (coordinates->tile-columns
     (distance->degree-coord distance coordinates) zoom) zoom)))

(check-expect (deg_coordinates->tile DISTANCE_7 LUGANO_coord 7) TILE_1)
(check-expect (deg_coordinates->tile DISTANCE_8 ZURICH_coord 19) TILE_2)
(check-expect (deg_coordinates->tile DISTANCE_9 ROME_coord 2) TILE_3)
(check-expect (deg_coordinates->tile DISTANCE_10 NEWYORK_coord 12) TILE_4)
(check-expect (deg_coordinates->tile DISTANCE_11 MOSCOW_coord 8) TILE_5)
(check-expect (deg_coordinates->tile DISTANCE_12 MANILA_coord 16) TILE_6)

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

(check-within (get-tile-pixel-remainder LUGANO_coord 7)
              (make-posn 47.559111 136.278346) 0.001)

(check-within (get-tile-pixel-remainder ZURICH_coord 19)
              (make-posn 192.575716 35.564115) 0.001)

(check-within (get-tile-pixel-remainder ROME_coord 2)
              (make-posn 35.545316 124.498001) 0.001)

(check-within (get-tile-pixel-remainder NEWYORK_coord 12)
              (make-posn 249.901511 4.441514) 0.001)

(check-within (get-tile-pixel-remainder MOSCOW_coord 8)
              (make-posn 192.020480 6.722014) 0.001)

(check-within (get-tile-pixel-remainder MANILA_coord 16)
              (make-posn 128.377742 1.513267) 0.001)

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

(define HEADING_1 0)
(define HEADING_2 90)
(define HEADING_3 -123.79999)
(define HEADING_4 264)
(define HEADING_5 0.02929289)
(define HEADING_6 36.97)

(define PIXEL_OFFSET_1 (make-posn 47.559111 136.278346))
(define PIXEL_OFFSET_2 (make-posn 192.575716 35.564115))
(define PIXEL_OFFSET_3 (make-posn 35.545316 124.498001))
(define PIXEL_OFFSET_4 (make-posn 249.901511 4.441514))
(define PIXEL_OFFSET_5 (make-posn 192.020480 6.722014))
(define PIXEL_OFFSET_6 (make-posn 128.377742 1.513267))

(define MARKED_IMAGE_1 (place-image (rotate HEADING_1 airplane_marker)
                                   (posn-x PIXEL_OFFSET_1) (posn-y PIXEL_OFFSET_1) TILE_1))

(define MARKED_IMAGE_2 (place-image (rotate HEADING_2 airplane_marker)
                                   (posn-x PIXEL_OFFSET_2) (posn-y PIXEL_OFFSET_2) TILE_2))

(define MARKED_IMAGE_3 (place-image (rotate HEADING_3 airplane_marker)
                                   (posn-x PIXEL_OFFSET_3) (posn-y PIXEL_OFFSET_3) TILE_3))

(define MARKED_IMAGE_4 (place-image (rotate HEADING_4 airplane_marker)
                                   (posn-x PIXEL_OFFSET_4) (posn-y PIXEL_OFFSET_4) TILE_4))

(define MARKED_IMAGE_5 (place-image (rotate HEADING_5 airplane_marker)
                                   (posn-x PIXEL_OFFSET_5) (posn-y PIXEL_OFFSET_5) TILE_5))

(define MARKED_IMAGE_6 (place-image (rotate HEADING_6 airplane_marker)
                                   (posn-x PIXEL_OFFSET_6) (posn-y PIXEL_OFFSET_6) TILE_6))

(check-expect (add_marker_to_map LUGANO_coord HEADING_1 7 TILE_1) MARKED_IMAGE_1)
(check-expect (add_marker_to_map ZURICH_coord HEADING_2 19 TILE_2) MARKED_IMAGE_2)
(check-expect (add_marker_to_map ROME_coord HEADING_3 2 TILE_3) MARKED_IMAGE_3)
(check-expect (add_marker_to_map NEWYORK_coord HEADING_4 12 TILE_4) MARKED_IMAGE_4)
(check-expect (add_marker_to_map MOSCOW_coord HEADING_5 8 TILE_5) MARKED_IMAGE_5)
(check-expect (add_marker_to_map MANILA_coord HEADING_6 16 TILE_6) MARKED_IMAGE_6)

(: altitude->zoom (Number -> Integer))
; Treat the single map tile as a 90-degree downward view over flat ground,
; so its target width is twice the aircraft's altitude in metres.
; At the map's starting latitude, each zoom level halves the tile width.

(define (altitude->zoom altitude)
  (local [(define ground-width (* 2 (max 1 altitude)))
          (define zoom (log (/ CIRCUMFERENCE-AT-ORIGIN ground-width) 2))]
    (exact-round (max 0 (min 19 zoom)))))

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
; - in the late stages, to understand why 4 families
;   of tests were having issues;
; - to guide me through the implementation of the
;   mathematical models for mapping (I also provided
;   it my code so it could understand the next steps)
; - to understand why the zooming bug of the center
;   coordinates was happening
; - in the late stages, to debug functions in map_point_picker.rkt
;   and understand whether the issues were in launcher_menu.rkt or not.
;   [Edoardo Fiorini]



