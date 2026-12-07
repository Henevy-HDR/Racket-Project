;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname map_point_picker) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: map_point_picker.rkt
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Browses two independent map views and selects the route endpoints.

(require 2htdp/universe)
(require math/base)
(require "model.rkt")
(require "mapping.rkt")

;; Each map has its own center and zoom. The boolean selects the map that
;; receives keyboard input; clicking a panel selects its geographic endpoint.
(define-struct pick-points
  ([takeoff DegreeCoordinate] [landing DegreeCoordinate]
   [center-takeoff-map DegreeCoordinate] [center-landing-map DegreeCoordinate]
   [altering-takeoff-map? Boolean] [takeoff-landing-zooms Posn]))

(define INITIAL-PICK-POINTS
  (make-pick-points MAP-ORIGIN MAP-ORIGIN MAP-ORIGIN MAP-ORIGIN #true (make-posn 12 12)))

(: pick-points-center (PickPoints Boolean -> DegreeCoordinate))
(define (pick-points-center points departure?)
  (if departure? (pick-points-center-takeoff-map points)
      (pick-points-center-landing-map points)))

(: pick-points-zoom (PickPoints Boolean -> Integer))
(define (pick-points-zoom points departure?)
  (if departure? (posn-x (pick-points-takeoff-landing-zooms points))
      (posn-y (pick-points-takeoff-landing-zooms points))))

(: tile-point (Posn Integer Number Number -> DegreeCoordinate))
;; Converts fractions x and y across and down the tile to longitude and latitude.
(define (tile-point tile zoom x y)
  (local [(define n (expt 2 zoom))
          (define longitude (- (* 360 (/ (+ (posn-x tile) x) n)) 180))
          (define mercator-y (* pi (- 1 (* 2 (/ (+ (posn-y tile) y) n)))))
          (define latitude (radians->degrees (atan (sinh mercator-y))))]
    (make-degree-coordinate longitude latitude)))

(: handle-mouse (PickPoints Boolean Number Number -> PickPoints))
;; Convert a click using only the clicked panel's center and zoom.
(define (handle-mouse points departure? x y)
  (local [(define zoom (pick-points-zoom points departure?))
          (define tile (coordinates->tile-columns (pick-points-center points departure?) zoom))
          (define selected (tile-point tile zoom x y))]
    (make-pick-points (if departure? selected (pick-points-takeoff points))
                      (if departure? (pick-points-landing points) selected)
                      (pick-points-center-takeoff-map points)
                      (pick-points-center-landing-map points)
                      (pick-points-altering-takeoff-map? points)
                      (pick-points-takeoff-landing-zooms points))))

(: move-view (PickPoints Integer Integer Integer -> PickPoints))
;; Pan at the OLD zoom; zoom-only input preserves the geographic center.
;; This keeps the map in the same geographic region when zooming.
(define (move-view points dx dy zoom-change)
  (local [(define departure? (pick-points-altering-takeoff-map? points))
          (define zoom (pick-points-zoom points departure?))
          (define n (expt 2 zoom))
          (define tile (coordinates->tile-columns (pick-points-center points departure?) zoom))
          (define x (modulo (+ (posn-x tile) dx) n))
          (define y (max 0 (min (sub1 n) (+ (posn-y tile) dy))))
          (define next-zoom (max 0 (min 19 (+ zoom zoom-change))))
          (define center (if (and (= dx 0) (= dy 0))
                             (pick-points-center points departure?)
                             (tile-point (make-posn x y) zoom 1/2 1/2)))]
    (if (and (= x (posn-x tile)) (= y (posn-y tile)) (= zoom next-zoom))
        points
        (make-pick-points (pick-points-takeoff points) (pick-points-landing points)
                          (if departure? center (pick-points-center-takeoff-map points))
                          (if departure? (pick-points-center-landing-map points) center)
                          departure?
                          (make-posn (if departure? next-zoom (pick-points-zoom points #true))
                                     (if departure? (pick-points-zoom points #false) next-zoom))))))

(: change-editing-point (PickPoints -> PickPoints))
;; Switch the keyboard-controlled map without changing either view.
(define (change-editing-point points)
  (make-pick-points (pick-points-takeoff points) (pick-points-landing points)
                    (pick-points-center-takeoff-map points)
                    (pick-points-center-landing-map points)
                    (not (pick-points-altering-takeoff-map? points))
                    (pick-points-takeoff-landing-zooms points)))

(: handle-key (PickPoints KeyEvent -> PickPoints))
;; C switches panels; arrows pan and plus/minus zoom the active panel.
(define (handle-key points key)
  (cond
    [(or (key=? key "c") (key=? key "C")) (change-editing-point points)]
    [(key=? key "left") (move-view points -1 0 0)]
    [(key=? key "right") (move-view points 1 0 0)]
    [(key=? key "up") (move-view points 0 -1 0)]
    [(key=? key "down") (move-view points 0 1 0)]
    [(key=? key "+") (move-view points 0 0 1)]
    [(key=? key "-") (move-view points 0 0 -1)]
    [else points]))

(provide PickPoints INITIAL-PICK-POINTS handle-mouse handle-key
         pick-points-takeoff pick-points-landing pick-points-center pick-points-zoom
         pick-points-center-takeoff-map pick-points-center-landing-map
         pick-points-altering-takeoff-map? pick-points-takeoff-landing-zooms)
