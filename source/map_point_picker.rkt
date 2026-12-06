;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname map_point_picker) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: map_point_picker.rkt
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Browses a shared map tile and selects departure and arrival points.

(require 2htdp/universe)
(require math/base)
(require "model.rkt")
(require "mapping.rkt")

;; A PickPoints stores both route endpoints and the view shared by the two panels.
(define-struct pick-points
  ([takeoff DegreeCoordinate] [landing DegreeCoordinate]
   [center DegreeCoordinate] [zoom Integer]))

(define INITIAL-PICK-POINTS (make-pick-points MAP-ORIGIN MAP-ORIGIN MAP-ORIGIN 12))

(: tile-point (Posn Integer Number Number -> DegreeCoordinate))
;; Converts fractions x and y across and down the tile to longitude and latitude.
(define (tile-point tile zoom x y)
  (local [(define n (expt 2 zoom))
          (define longitude (- (* 360 (/ (+ (posn-x tile) x) n)) 180))
          (define mercator-y (* pi (- 1 (* 2 (/ (+ (posn-y tile) y) n)))))
          (define latitude (radians->degrees (atan (sinh mercator-y))))]
    (make-degree-coordinate longitude latitude)))

(: handle-mouse (PickPoints Boolean Number Number -> PickPoints))
;; Records the clicked point as departure when departure? is true, or as arrival.
(define (handle-mouse points departure? x y)
  (local [(define center (pick-points-center points))
          (define zoom (pick-points-zoom points))
          (define tile (coordinates->tile-columns center zoom))
          (define selected (tile-point tile zoom x y))]
    (make-pick-points (if departure? selected (pick-points-takeoff points))
                      (if departure? (pick-points-landing points) selected)
                      center zoom)))

(: move-view (PickPoints Integer Integer Integer -> PickPoints))
;; Moves by a whole-tile offset at the current zoom, then applies the zoom change.
;; Tile columns wrap at the date line. Tile rows and zoom stop at their limits.
(define (move-view points dx dy zoom-change)
  (local [(define zoom (pick-points-zoom points))
          (define n (expt 2 zoom))
          (define tile (coordinates->tile-columns (pick-points-center points) zoom))
          (define x (modulo (+ (posn-x tile) dx) n))
          (define y (max 0 (min (sub1 n) (+ (posn-y tile) dy))))
          (define next-zoom (max 0 (min 19 (+ zoom zoom-change))))]
    (if (and (= x (posn-x tile)) (= y (posn-y tile)) (= zoom next-zoom))
        points
        (make-pick-points (pick-points-takeoff points) (pick-points-landing points)
                          (tile-point (make-posn x y) zoom 1/2 1/2) next-zoom))))

(: handle-key (PickPoints KeyEvent -> PickPoints))
;; Arrow keys pan by one tile. Plus and minus change zoom by one level.
(define (handle-key points key)
  (cond
    [(key=? key "left") (move-view points -1 0 0)]
    [(key=? key "right") (move-view points 1 0 0)]
    [(key=? key "up") (move-view points 0 -1 0)]
    [(key=? key "down") (move-view points 0 1 0)]
    [(key=? key "+") (move-view points 0 0 1)]
    [(key=? key "-") (move-view points 0 0 -1)]
    [else points]))

(provide PickPoints INITIAL-PICK-POINTS handle-mouse handle-key
         pick-points-takeoff pick-points-landing pick-points-center pick-points-zoom)
