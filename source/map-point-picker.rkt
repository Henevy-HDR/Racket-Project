;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname map-point-picker) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))

; Filename: map-point-picker.rkt
; Date: 30.11.2026
; Author: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix
; Purpose: implements the functions and the rendering needed
;          to select the beginning and finishing (departure
;          and destination) points (i.e. longitude and latitude)
;          coordinates by Picking on an interactive map.

(require 2htdp/image)
(require 2htdp/universe)
(require math/base)
(require "model.rkt")
(require "mapping.rkt")

; A PickPoints is a structure:
;   (make-pick-points DegreeCoordinate DegreeCoordinate
;                     DegreeCoordinate DegreeCoordinate Boolean Posn)
; interpretation: the state of the route picker.
; - takeoff, landing: the selected departure and arrival points
; - center-takeoff-map, center-landing-map: the centre of the tile shown
;   in the takeoff and landing map panels
; - altering-takeoff-map?: #true when the arrow, + and - keys move the takeoff
;   panel, #false when they move the landing panel ("c" switches panels)
; - takeoff-landing-zooms: the zoom level of each panel,
;   x for the takeoff panel and y for the landing panel

(define-struct pick-points
  ([takeoff DegreeCoordinate] [landing DegreeCoordinate]
   [center-takeoff-map DegreeCoordinate] [center-landing-map DegreeCoordinate]
   [altering-takeoff-map? Boolean] [takeoff-landing-zooms Posn]))

(define PICK-POINT-EXAMPLE-1 (make-pick-points (make-degree-coordinate 8.9600 46.0101) (make-degree-coordinate 12.4964 41.9028)
                                               (make-degree-coordinate 8.9600 46.0101) (make-degree-coordinate 12.4964 41.9028)
                                               #true (make-posn 5 12)))
(define PICK-POINT-EXAMPLE-2 (make-pick-points (make-degree-coordinate -74.0060 40.7128) (make-degree-coordinate 120.9842 14.5995)
                                               (make-degree-coordinate -74.0060 40.7128) (make-degree-coordinate 120.9842 14.5995)
                                               #false (make-posn 19 14)))
(define PICK-POINT-EXAMPLE-3 (make-pick-points (make-degree-coordinate 37.6173 55.7558) (make-degree-coordinate 8.5417 47.3769)
                                               (make-degree-coordinate 37.6173 55.7558) (make-degree-coordinate 8.5417 47.3769)
                                               #true (make-posn 3 3)))


; Default locations are tied to MAP-ORIGIN (see mapping.rkt)
(define INITIAL-PICK-POINTS (make-pick-points MAP-ORIGIN MAP-ORIGIN MAP-ORIGIN MAP-ORIGIN #true (make-posn 12 12)))

(: tile-and-remainder->deg-coord (Posn Integer Number Number -> DegreeCoordinate))
; converts a point inside a tile (defined by rows and columns,
; the two of them being stored in the first Posn field), based
; on the zoom and the inner x and y coordinates (always
; starting from the top-left corner!)

(define (tile-and-remainder->deg-coord tile zoom x y)
  (local [(define n (expt 2 zoom))
          (define longitude (- (* 360 (/ (+ (posn-x tile) x) n)) 180))
          (define mercator-y (* pi (- 1 (* 2 (/ (+ (posn-y tile) y) n)))))
          (define latitude (radians->degrees (atan (sinh mercator-y))))]
    (make-degree-coordinate longitude latitude)))

(define TILE-1 (make-posn 1 3))
(define TILE-2 (make-posn 492 399))
(define TILE-3 (make-posn -189 20))

(define ZOOM-1 2)
(define ZOOM-2 15)
(define ZOOM-3 8)

(check-within (tile-and-remainder->deg-coord TILE-1 ZOOM-1 0 0) (make-degree-coordinate -90 -66.5132) 0.1)
(check-within (tile-and-remainder->deg-coord TILE-2 ZOOM-2 73 -12) (make-degree-coordinate -173.7927 84.6705) 0.1)
(check-within (tile-and-remainder->deg-coord TILE-3 ZOOM-3 4 5) (make-degree-coordinate -440.1563 80.8728) 0.1)

(define LUGANO-COORD (make-degree-coordinate 8.9600 46.0101))
(define ZURICH-COORD (make-degree-coordinate 8.5417 47.3769))
(define ROME-COORD (make-degree-coordinate 12.4964 41.9028))
(define NEW-YORK-COORD (make-degree-coordinate -74.0060 40.7128))
(define MOSCOW-COORD (make-degree-coordinate 37.6173 55.7558))
(define MANILA-COORD (make-degree-coordinate 120.9842 14.5995))

(: handle-mouse (PickPoints Boolean Number Number -> PickPoints))
; Allows to select a point into the tile, converting it into decimal
; degrees, and re-centers the edited map on the tile that now
; contains the selected point (so it keeps being visible on later
; zoom/pan). The other map's center is left untouched.
(define (handle-mouse points departure? x y)
  (local [(define takeoff-center (pick-points-center-takeoff-map points))
          (define landing-center (pick-points-center-landing-map points))
          (define zooms (pick-points-takeoff-landing-zooms points))
          (define takeoff-tile (coordinates->tile-columns takeoff-center (posn-x zooms)))
          (define landing-tile (coordinates->tile-columns landing-center (posn-y zooms)))
          (define altered-takeoff (tile-and-remainder->deg-coord takeoff-tile (posn-x zooms) x y))
          (define altered-landing (tile-and-remainder->deg-coord landing-tile (posn-y zooms) x y))]
    (make-pick-points (if departure? altered-takeoff (pick-points-takeoff points))
                      (if departure? (pick-points-landing points) altered-landing)
                      (if departure? altered-takeoff takeoff-center)
                      (if departure? landing-center altered-landing)
                      (pick-points-altering-takeoff-map? points)
                      zooms)))

(: move-view (PickPoints Integer Integer Integer -> PickPoints))
; shifts the center of a point (the one relative to the takeoff or the destination
; map) by creating a new PickPoint which only changes one of the two centers
; according to the shift-point function
(define (move-view points dx dy zoom-change)
(local [(define takeoff-zoom (posn-x (pick-points-takeoff-landing-zooms points)))
        (define landing-zoom (posn-y (pick-points-takeoff-landing-zooms points)))
        (define updated-takeoff-zoom (max 0 (min 19 (+ takeoff-zoom zoom-change))))
        (define updated-landing-zoom (max 0 (min 19 (+ landing-zoom zoom-change))))]
  (cond
      [(pick-points-altering-takeoff-map? points)
       (make-pick-points (pick-points-takeoff points)
                         (pick-points-landing points)
                         (shift-point (pick-points-center-takeoff-map points)
                                      dx dy updated-takeoff-zoom 0)
                         (pick-points-center-landing-map points)
                         (pick-points-altering-takeoff-map? points)
                         (make-posn updated-takeoff-zoom landing-zoom))]
      [else
       (make-pick-points (pick-points-takeoff points)
                         (pick-points-landing points)
                         (pick-points-center-takeoff-map points)
                         (shift-point (pick-points-center-landing-map points)
                                      dx dy updated-landing-zoom 0)
                         (pick-points-altering-takeoff-map? points)
                         (make-posn takeoff-zoom updated-landing-zoom))])))

(define PICK-POINTS-1 (make-pick-points LUGANO-COORD ZURICH-COORD LUGANO-COORD ZURICH-COORD #true (make-posn 7 7)))
(define PICK-POINTS-2 (make-pick-points LUGANO-COORD ZURICH-COORD LUGANO-COORD ZURICH-COORD #false (make-posn 7 7)))
(define PICK-POINTS-3 (make-pick-points ROME-COORD MOSCOW-COORD ROME-COORD MOSCOW-COORD #false (make-posn 13 14)))
(define PICK-POINTS-4 (make-pick-points ROME-COORD MOSCOW-COORD ROME-COORD MOSCOW-COORD #true (make-posn 13 14)))

(define PICK-POINTS-CHECK-1 (make-pick-points LUGANO-COORD ZURICH-COORD (make-degree-coordinate 8.96 44.0222) ZURICH-COORD #true (make-posn 7 7)))
(define PICK-POINTS-CHECK-2 (make-pick-points LUGANO-COORD ZURICH-COORD LUGANO-COORD (make-degree-coordinate 14.1667 47.3769) #false (make-posn 7 7)))(define PICK-POINTS-CHECK-3 (make-pick-points ROME-COORD MOSCOW-COORD ROME-COORD (make-degree-coordinate 37.6612 55.7186) #false (make-posn 13 14)))

(check-within (move-view PICK-POINTS-1 0 1 0) PICK-POINTS-CHECK-1 0.1)
(check-within (move-view PICK-POINTS-2 2 0 0) PICK-POINTS-CHECK-2 0.1)
(check-within (move-view PICK-POINTS-3 2 3 0) PICK-POINTS-CHECK-3 0.1)

(: shift-point (DegreeCoordinate Number Number Number Number -> DegreeCoordinate))
; shifts a decimal degree coordinate by dx tile right/left,
; dy up or down (right and up being positive) and updates the
; zoom based on zoom-change.
(define (shift-point coordinate dx dy zoom zoom-change)
  (local [(define n (expt 2 zoom))
          (define tile (coordinates->tile-columns-raw coordinate zoom))
          (define x (- (+ (posn-x tile) dx) (* n (floor (/ (+ (posn-x tile) dx) n)))))
          (define y (max 0
                         (min n (+ (posn-y tile) dy))))
          (define updated-zoom (max 0
                                    (min 19 (+ zoom zoom-change))))
          (define coord (tile-and-remainder->deg-coord (make-posn 0 0) updated-zoom x y))]
    (if (and (= x (posn-x tile)) (= y (posn-y tile)))
        coordinate
        coord)))

(: change-editing-point (PickPoints -> PickPoints))
; inverts whether the takeoff or the landing display
; is being edited or not.
(define (change-editing-point points)
(make-pick-points (pick-points-takeoff points)
                         (pick-points-landing points)
                         (pick-points-center-takeoff-map points)
                         (pick-points-center-landing-map points)
                         (not (pick-points-altering-takeoff-map? points))
                         (pick-points-takeoff-landing-zooms points)))

(check-expect (change-editing-point PICK-POINTS-1) PICK-POINTS-2)
(check-expect (change-editing-point PICK-POINTS-3) PICK-POINTS-4)

(: handle-key (PickPoints KeyEvent -> PickPoints))
; implements moving and zooming in the map
; by zooming in by 1 or out by 1 (keys "+"
; and "-"), by one tile left or right ("left"
; and "right") and up or down (where up is
; equivalent to north, "up" and "down").

(define (handle-key points key)
  (cond
    [(key=? key "c") (change-editing-point points)]
    [(key=? key "left") (move-view points -1 0 0)]
    [(key=? key "right") (move-view points 1 0 0)]
    [(key=? key "up") (move-view points 0 -1 0)]
    [(key=? key "down") (move-view points 0 1 0)]
    [(key=? key "+") (move-view points 0 0 1)]
    [(key=? key "-") (move-view points 0 0 -1)]
    [else points]))

(provide PickPoints INITIAL-PICK-POINTS handle-mouse handle-key
         pick-points-takeoff pick-points-landing pick-points-center-takeoff-map
         pick-points-center-landing-map pick-points-takeoff-landing-zooms
         pick-points-altering-takeoff-map?)

; Note on AI for mapping.rkt and map-point-picker.rkt.
; I used Claude Pro and ChatGpt to
; perform the following operations:
; - automate repetitive tasks (like filling 6 test
;   statements for already specified values);
; - independently perform the mathematical calculations
;   for the tests with my formulas;
; - in the late stages, to understand why 5 families
;   of tests were having issues and debug them;
; - to guide me through the implementation of the
;   mathematical models for mapping (I also provided
;   it my code so it could understand the next steps)
; - to understand why the zooming bug of the center
;   coordinates was happening
; - in the late stages, to debug functions in map-point-picker.rkt
;   and understand whether the issues were in launcher-menu.rkt or not.
; - gather all tests to put them in test.rkt.
;   [Edoardo Fiorini]
