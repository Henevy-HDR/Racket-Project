#lang htdp/asl

;; Standard windshield: no 3D scenery or elevation downloads.
;; The interface is identical to the experimental terrain module so the
;; launcher, flight state, controls and cockpit composition remain shared.
(require sludges)
(require "model.rkt")

(: update-terrain! (Aircraft DegreeCoordinate -> Void))
(define (update-terrain! plane departure) (void))

(: render-terrain (Aircraft DegreeCoordinate Image -> Image))
(define (render-terrain plane departure sky) sky)

(: terrain-ready? (DegreeCoordinate -> Boolean))
(define (terrain-ready? departure) #false)

(provide update-terrain! render-terrain terrain-ready?)
