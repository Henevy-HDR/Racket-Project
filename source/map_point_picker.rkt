;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname map_point_picker) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))

; Filename: dep_&_arrival_selection.rkt
; Date: 30 Nov
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: implements the functions and the rendering needed
;          to select the beginning and finishing (departure
;          and destination) points (i.e. longitude and latitude)
;          coordinates by Picking on an interactive map.
; TODO: make examples for structs, check if MAP_TILE_SIDE_PX & co is useful
; NOTE: picking starts at takeoff

(require 2htdp/image)
(require 2htdp/universe)
(require math/base)
(require "model.rkt")
(require "mapping.rkt")

(: get-tile-size (Posn -> Number))
; computes the final tile
; size in pixels.
(define (get-tile-size coord)
  (- (posn-y coord) (posn-x coord)))

; A PickPoints is composed of:
; takeoff, landing, center-takeoff-map, center-destination-map: DegreeCoordinate
; altering-takeoff-map?: Integer

(define-struct pick-points
  ([takeoff DegreeCoordinate] [landing DegreeCoordinate]
   [center-takeoff-map DegreeCoordinate] [center-landing-map DegreeCoordinate]
   [altering-takeoff-map? Boolean] [takeoff-landing-zooms Posn]))

; Default locations are tied to MAP_ORIGIN (see mapping.rkt)
(define INITIAL-PICK-POINTS (make-pick-points MAP-ORIGIN MAP-ORIGIN MAP-ORIGIN MAP-ORIGIN #true (make-posn 12 12)))

; interpretation: it represents the state of the currently selected takeoff
; and destination points, plus the display of the maps used to selected them,
; including the degree coordinate of centers of the tiles being displayed in the
; map, whether the user is moving +/-/r/l/u/d in the takeoff map (or not).

(: tile_and_remainder->deg_coord (Posn Integer Number Number -> DegreeCoordinate))
; converts a point inside a tile (defined by rows and columns,
; the two of them being stored in the first Posn field), based
; on the zoom and the inner x and y coordinates (always
; starting from the top-left corner!)
  
(define (tile_and_remainder->deg_coord tile zoom x y)
  (local [(define n (expt 2 zoom))
          (define longitude (- (* 360 (/ (+ (posn-x tile) x) n)) 180))
          (define mercator-y (* pi (- 1 (* 2 (/ (+ (posn-y tile) y) n)))))
          (define latitude (radians->degrees (atan (sinh mercator-y))))]
    (make-degree-coordinate longitude latitude)))

(: handle-mouse (PickPoints Boolean Number Number -> PickPoints))
; Allows to select a point into the tile,
; converting it into decimal degrees.
(define (handle-mouse points departure? x y)
  (local [(define takeoff-center (pick-points-center-takeoff-map points))
          (define landing-center (pick-points-center-landing-map points))
          (define zooms (pick-points-takeoff-landing-zooms points))
          (define takeoff-tile (coordinates->tile-columns takeoff-center (posn-x zooms)))
          (define landing-tile (coordinates->tile-columns landing-center (posn-y zooms)))
          (define altered-takeoff (tile_and_remainder->deg_coord takeoff-tile (posn-x zooms) x y))
          (define altered-landing (tile_and_remainder->deg_coord landing-tile (posn-y zooms) x y))]
    (make-pick-points (if departure? altered-takeoff (pick-points-takeoff points))
                      (if departure? (pick-points-landing points) altered-landing)
                      takeoff-center
                      landing-center
                      (pick-points-altering-takeoff-map? points)
                      zooms)))

(: move-view (PickPoints Integer Integer Integer -> PickPoints))
; shifts the center of a point (the one relative to the takeoff or the destination
; map) by creating a new PickPoint which only changes one of the two centers
; according to the shift_point function
(define (move-view pick_points dx dy zoom-change)
(local [(define takeoff-zoom (posn-x (pick-points-takeoff-landing-zooms pick_points)))
        (define landing-zoom (posn-y (pick-points-takeoff-landing-zooms pick_points)))
        (define updated-takeoff-zoom (max 0 (min 19 (+ takeoff-zoom zoom-change))))
        (define updated-landing-zoom (max 0 (min 19 (+ landing-zoom zoom-change))))]
  (cond
      [(pick-points-altering-takeoff-map? pick_points)
       (make-pick-points (pick-points-takeoff pick_points)
                         (pick-points-landing pick_points)
                         (shift_point (pick-points-center-takeoff-map pick_points)
                                      dx dy updated-takeoff-zoom zoom-change)
                         (pick-points-center-landing-map pick_points)
                         (pick-points-altering-takeoff-map? pick_points)
                         (make-posn updated-takeoff-zoom landing-zoom))]
      [else
       (make-pick-points (pick-points-takeoff pick_points)
                         (pick-points-landing pick_points)
                         (pick-points-center-takeoff-map pick_points)
                         (shift_point (pick-points-center-landing-map pick_points)
                                      dx dy updated-landing-zoom zoom-change)
                         (pick-points-altering-takeoff-map? pick_points)
                         (make-posn takeoff-zoom updated-landing-zoom))])))

(: shift_point (DegreeCoordinate Number Number Number Number -> DegreeCoordinate))
; shifts a decimal degree coordinate by dx tile right/left,
; dy up or down (right and up being positive) and updates the
; zoom based on zoom-change.
(define (shift_point deg_coord dx dy zoom zoom-change)
  (local [(define n (expt 2 zoom))
          (define tile (coordinates->tile-columns-raw deg_coord zoom))
          (define x (- (+ (posn-x tile) dx) (* n (floor (/ (+ (posn-x tile) dx) n)))))
          (define y (max 0
                         (min n (+ (posn-y tile) dy))))
          (define updated-zoom (max 0
                                    (min 19 (+ zoom zoom-change))))
          (define coord (tile_and_remainder->deg_coord (make-posn 0 0) updated-zoom x y))]
    (if (and (= x (posn-x tile)) (= y (posn-y tile)))
        deg_coord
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