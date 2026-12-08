#lang htdp/asl

;; Standard windshield: no 3D scenery or elevation downloads.
;; The interface is identical to the experimental terrain module so the
;; launcher, flight state, controls and cockpit composition remain shared.
(require sludges)
(require "model.rkt")

(: update-terrain! (Aircraft DegreeCoordinate -> Void))
;; Standard branch: intentionally performs no terrain requests and changes no state.
(define (update-terrain! plane departure) (void))

(: render-terrain (Aircraft DegreeCoordinate Image -> Image))
;; Returns the supplied sky unchanged because this branch has no 3D scenery.
(define (render-terrain plane departure sky) sky)

(: terrain-ready? (DegreeCoordinate -> Boolean))
;; Reports that geographic terrain is never available in the standard branch.
(define (terrain-ready? departure) #false)

(provide update-terrain! render-terrain terrain-ready?)
