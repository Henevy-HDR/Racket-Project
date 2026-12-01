;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname map_point_picker) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: dep_&_arrival_selection.rkt
; Date: 30 Nov
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: implements the functions and the rendering needed
;          to select the beginning and finishing (departure
;          and destination) points (i.e. longitude and latitude)
;          coordinates by Picking on an interactive
;          (pannable and zoomable) map.

(require 2htdp/image)
(require 2htdp/universe)
(require math/base)
(require "model.rkt")
(require "main.rkt")
(require "mapping.rkt")

(require net/url)
(require net/uri-codec)
(require json)


;; Square bounds in the 1280 × 800 menu, centered between each screen edge
;; and the nearest edge of the aircraft grid, with (0, 0) at the top left.
;; Top and left edges are inclusive. Bottom and right edges are exclusive.
(define DEPARTURE-TOP-LEFT (make-posn 16 321)) ; DTL
(define DEPARTURE-BOTTOM-RIGHT (make-posn 233 538)) ; DBR
(define ARRIVAL-TOP-LEFT (make-posn 1047 321)) ; ATL
(define ARRIVAL-BOTTOM-RIGHT (make-posn 1264 538) ; ABR

(: handle-key (pick-points Key -> pick-points))
(define-struct pick-points [(takeoff DegreeCoordinate) (landing DegreeCoordinate) (altering-takeoff-display Boolean) (zoom Number)])
  
(define (handle-key pick_points key)
  (cond
    [(key=? key "c") (not (pick_points-altering-takeoff-display pick_points))]
    [(and (key=? key "+")
          (and (>= 0 pick_points-zoom pick_points) (<= 19 pick_points-zoom pick_points)))
       (make-pick-points (pick-points-takeoff pick_points) (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick-points) (+ 1 (pick-points-zoom pick-points)))]
    [(and (key=? key "-")
          (and (>= 0 pick_points-zoom pick_points) (<= 19 pick_points-zoom pick_points)))
       (make-pick-points (pick-points-takeoff pick_points) (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick-points) (- (pick-points-zoom pick-points) 1))]
    ))






  
  
