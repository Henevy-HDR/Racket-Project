;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname map_point_picker) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; cose da fare (Per Lorenzo):
; metti una condizione iniziale per cui lo zoom di pick-points
; e' 0 all'inizio


; Filename: dep_&_arrival_selection.rkt
; Date: 30 Nov
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: implements the functions and the rendering needed
;          to select the beginning and finishing (departure
;          and destination) points (i.e. longitude and latitude)
;          coordinates by Picking on an interactive
;          (pannable and zoomable) map.
; TODO: check if PickPoints or pick-points or what

(require 2htdp/image)
(require 2htdp/universe)
(require math/base)
(require "model.rkt")
(require "mapping.rkt")

;; Square bounds in the 1280 × 800 menu, centered between each screen edge
;; and the nearest edge of the aircraft grid, with (0, 0) at the top left.
;; Top and left edges are inclusive. Bottom and right edges are exclusive.
(define DEPARTURE-TOP-LEFT (make-posn 16 321)) ; DTL
(define DEPARTURE-BOTTOM-RIGHT (make-posn 233 538)) ; DBR
(define ARRIVAL-TOP-LEFT (make-posn 1047 321)) ; ATL
(define ARRIVAL-BOTTOM-RIGHT (make-posn 1264 538)) ; ABR

(: handle-key (PickPoints KeyEvent -> PickPoints))
(define-struct pick-points [(takeoff DegreeCoordinate) (landing DegreeCoordinate) (altering-takeoff-display Boolean) (zoom Number)])

  
(define (handle-key pick_points key)
  (cond
    [(key=? key "c") (not (pick-points-altering-takeoff-display pick_points))]
    [(key=? key "+")
     (zoom pick_points #true)]
    [(key=? key "-")
          (zoom pick_points #true)]
    [(key=? key "l") (shift-in-map pick_points "l")]
    [(key=? key "r") (shift-in-map pick_points "r")]
    [(key=? key "u") (shift-in-map pick_points "u")]
    [(key=? key "d") (shift-in-map pick_points "d")]
    
    ))

; Note mouse-y grows towards the bottom, thus we need to negate it
(: handle-mouse (PickPoints Number Number KeyEvent -> PickPoints))
  (define (handle-mouse pick_points mouse-x mouse-y me)
    (cond
       [(mouse=? me "left-down")
        (local [(define y (/ (- mouse-y 321) 256))]
        (cond
         [(and (>= mouse-y 321) (<= mouse-y 538))
         ; Left map box
          (cond
         [(and (>= mouse-x 16) (<= mouse-x 233))
          (local [(define x (/ (- mouse-x 16) 256))]
            (cond
              [(pick-points-altering-takeoff-display pick_points)
               (make-pick-points
                 (distance->degree-coord
                  (make-posn
                   (* (- x 0.5) (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points))
                      (* (- 0.5 y) (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points)))) 0)
                  (pick-points-takeoff pick_points))

                                 (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))]
             [else pick_points]))]
         
         ; Right map box
         [(and (>= mouse-x 1047) (<= mouse-x 1264))
          (local [(define x (/ (- mouse-x 1047) 256))]
            (cond
              [(not pick-points-altering-takeoff-display pick_points)
               (make-pick-points
                (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                   (* (- x 0.5) (meters-per-tile-percentile (degree-coordinate-y (pick-points-landing pick_points)) (pick-points-zoom pick_points))
                      (* (- 0.5 y) (meters-per-tile-percentile (degree-coordinate-y (pick-points-landing pick_points)) (pick-points-zoom pick_points)))))
                  (pick-points-landing pick_points)))

                                 (pick-points-takeoff pick_points)
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))]
              [else pick_points]))]         
         [else pick_points])]
         [else pick_points]))]   
       [else pick_points]))

(: meters-per-tile-percentile (Degree Number -> Number))
(define (meters-per-tile-percentile lat zoom)
  (* 217
     (/
      (* 156543.03392 (cos (degrees->radians lat)))
      (expt 2 zoom))))


(: zoom (PickPoints Boolean -> PickPoints))
(define (zoom pick_points up?)

  (cond
    [(and (>= 0 pick-points-zoom pick_points) (<= 19 pick-points-zoom pick_points))
(cond
     
     [up?
      (make-pick-points (pick-points-takeoff pick_points) (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick_points) (+ 1 (pick-points-zoom pick_points)))]
     [else
      (make-pick-points (pick-points-takeoff pick_points) (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick_points) (- 1 (pick-points-zoom pick_points)))])
     ]
    [else pick_points]
    ))
  
(: shift-in-map (PickPoints String -> PickPoints))
(define (shift-in-map pick_points opt)
  (cond
   [(string=? opt "r")

    (cond
      [(pick-points-altering-takeoff-display pick_points)
               (make-pick-points
                (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
 ;                  (* (+ x 0.33333) (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points))\
                   (* 0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points)))
                   
                      0))
                  
                  
                  (pick-points-takeoff pick_points))
(pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))]

      [(not (pick-points-altering-takeoff-display pick_points))
               (make-pick-points
                (pick-points-takeoff pick_points)

                                 (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                   (* 0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-landing pick_points)) (pick-points-zoom pick_points))) 0
                   )
                  
                  (pick-points-landing pick_points)))
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))])]

   
   [(string=? opt "l")

    (cond
      [(pick-points-altering-takeoff-display pick_points)
               (make-pick-points
                (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                   (* -0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points))) 0)
                  (pick-points-takeoff pick_points)))

                                 (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))]

      [(not (pick-points-altering-takeoff-display pick_points))
               (make-pick-points
                (pick-points-takeoff pick_points)

                                 (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                   (* -0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points))) 0)
                  (pick-points-landing pick_points)))
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))])]

   [(string=? opt "u")

    (cond
      [(pick-points-altering-takeoff-display pick_points)
               (make-pick-points
                (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                  0 (* 0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points))
                      ))
                  (pick-points-takeoff pick_points)))

                                 (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))]

      [(not (pick-points-altering-takeoff-display pick_points))
               (make-pick-points
                (pick-points-takeoff pick_points)

                                 (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                  0 (* 0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points))
                      ))
                  (pick-points-landing pick_points)))
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))])]
   [(string=? opt "d")
    (cond
      [(pick-points-altering-takeoff-display pick_points)
               (make-pick-points
                (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                  0 (* 0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points))
                      ))
                  (pick-points-takeoff pick_points)))

                                 (pick-points-landing pick_points)
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))]

      [(not (pick-points-altering-takeoff-display pick_points))
               (make-pick-points
                (pick-points-takeoff pick_points)

                                 (make-degree-coordinate 
                 (distance->degree-coord
                  (make-posn
                  0 (* 0.33333 (meters-per-tile-percentile (degree-coordinate-y (pick-points-takeoff pick_points)) (pick-points-zoom pick_points)))
                      ))
                  (pick-points-landing pick_points))
                         (pick-points-altering-takeoff-display pick_points)
                         (pick-points-zoom pick_points))])]))


