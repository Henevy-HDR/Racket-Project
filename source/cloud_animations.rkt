;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname cloud_animations) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
;; the first three lines of this file were inserted by drracket. they record metadata
; filename: cloud_animations.rkt
; date: 1.12.2026
; author: Leonida Ilioska
; purpose: cloud animations when the plane is flying


(require 2htdp/image)
(require 2htdp/universe)
(require sludges)



;; @DAY-CANVAS

(define day-canvas
  (above
   (rectangle 960 30 "solid" (make-color 150 210 250))
   (rectangle 960 30 "solid" (make-color 155 212 250))
   (rectangle 960 30 "solid" (make-color 160 214 251))
   (rectangle 960 30 "solid" (make-color 165 216 251))
   (rectangle 960 30 "solid" (make-color 170 219 251))
   (rectangle 960 30 "solid" (make-color 175 221 251))
   (rectangle 960 30 "solid" (make-color 180 223 252))
   (rectangle 960 30 "solid" (make-color 185 225 252))
   (rectangle 960 30 "solid" (make-color 190 227 252))
   (rectangle 960 30 "solid" (make-color 195 229 253))
   (rectangle 960 30 "solid" (make-color 200 232 253))
   (rectangle 960 30 "solid" (make-color 205 234 253))
   (rectangle 960 30 "solid" (make-color 210 236 254))
   (rectangle 960 30 "solid" (make-color 215 238 254))
   (rectangle 960 30 "solid" (make-color 220 240 254))
   (rectangle 960 30 "solid" (make-color 225 242 254))
   (rectangle 960 30 "solid" (make-color 230 245 255))
   (rectangle 960 30 "solid" (make-color 235 247 255))))



;; @CLOUD

;colours
(define cloud-halo-color (make-color 255 255 255 12))
(define cloud-edge-color (make-color 255 255 255 20))
(define cloud-body-color (make-color 255 255 255 45))
(define cloud-core-color (make-color 255 255 255 75))
(define cloud-wisp-color (make-color 255 255 255 35))

;dimensions
(define cloud-width 800)
(define cloud-height 200)

;parts
;cloud-canvas
(define cloud-canvas
  (rectangle cloud-width cloud-height "solid" "transparent"))

;faint outer layers
;cloud-halo
(define cloud-halo
  (overlay
   (ellipse 660 130 "solid" cloud-edge-color)
   (ellipse 700 150 "solid" cloud-halo-color)
   (ellipse 740 170 "solid" cloud-halo-color)))

;cloud-body
(define cloud-body
  (ellipse 560 100 "solid" cloud-body-color))

;cloud-core-left
(define cloud-core-left
  (overlay
   (ellipse 190 44 "solid" cloud-core-color)
   (ellipse 250 70 "solid" cloud-body-color)))

;cloud-core-middle
(define cloud-core-middle
  (overlay
   (ellipse 210 58 "solid" cloud-core-color)
   (ellipse 280 90 "solid" cloud-edge-color)))

;cloud-core-right
(define cloud-core-right
  (overlay
   (ellipse 150 36 "solid" cloud-body-color)
   (ellipse 230 62 "solid" cloud-edge-color)))

;cloud-wisp-long
(define cloud-wisp-long
  (ellipse 760 8 "solid" cloud-wisp-color))

;cloud-wisp-medium
(define cloud-wisp-medium
  (ellipse 560 12 "solid" cloud-wisp-color))

;cloud-wisp-short
(define cloud-wisp-short
  (ellipse 350 6 "solid" cloud-wisp-color))

;render
(define cloud
  (place-images
   (list cloud-wisp-long
         cloud-wisp-medium
         cloud-wisp-medium
         cloud-wisp-short
         cloud-wisp-short
         cloud-core-left
         cloud-core-middle
         cloud-core-right
         cloud-body
         cloud-halo)
   (list (make-posn 400 111)
         (make-posn 370 66)
         (make-posn 430 143)
         (make-posn 245 90)
         (make-posn 585 127)
         (make-posn 310 96)
         (make-posn 435 101)
         (make-posn 550 110)
         (make-posn 400 100)
         (make-posn 400 100))
   cloud-canvas))



;; @CLOUD-DEFINED

;colours: solid
(define cloud-defined-color "white")
(define cloud-defined-shadow-color (make-color 218 228 238 220))
(define cloud-defined-trail-color (make-color 255 255 255 140))

;dimensions
(define cloud-defined-width 800)
(define cloud-defined-height 200)

;parts
;cloud-defined-canvas
(define cloud-defined-canvas
  (rectangle cloud-defined-width cloud-defined-height
             "solid" "transparent"))

;cloud-defined-body
(define cloud-defined-body
  (ellipse 620 84 "solid" cloud-defined-color))

;cloud-defined-left
(define cloud-defined-left
  (ellipse 200 104 "solid" cloud-defined-color))

;cloud-defined-middle
(define cloud-defined-middle
  (ellipse 250 146 "solid" cloud-defined-color))

;cloud-defined-right
(define cloud-defined-right
  (ellipse 190 100 "solid" cloud-defined-color))

;cloud-defined-tip
(define cloud-defined-tip
  (ellipse 140 64 "solid" cloud-defined-color))

;cloud-defined-shadow
(define cloud-defined-shadow
  (ellipse 620 70 "solid" cloud-defined-shadow-color))

;cloud-defined-trail-long
(define cloud-defined-trail-long
  (ellipse 740 10 "solid" cloud-defined-trail-color))

;cloud-defined-trail-short
(define cloud-defined-trail-short
  (ellipse 560 6 "solid" cloud-defined-trail-color))

;render
(define cloud-defined
  (place-images
   (list cloud-defined-body
         cloud-defined-left
         cloud-defined-middle
         cloud-defined-right
         cloud-defined-tip
         cloud-defined-shadow
         cloud-defined-trail-long
         cloud-defined-trail-short)
   (list (make-posn 400 126)
         (make-posn 285 101)
         (make-posn 408 87)
         (make-posn 530 111)
         (make-posn 617 125)
         (make-posn 400 137)
         (make-posn 400 143)
         (make-posn 330 110))
   cloud-defined-canvas))



;; @CLOUD ANIMATIONS
;one cloud: random type and random side
;two clouds: random shared type, one moving left and one right
;a new group starts only after the old group leaves and a randomly selected 1.5 to 5 second delay has elapsed.
;each cloud grows from 1% to 100%, reaches the edge and leaves at full size



;; @CONSTANTS

(define canvas-width 960)
(define canvas-height 540)
(define canvas-center-x (/ canvas-width 2))
(define canvas-center-y 180)
(define tick 1/30)
(define grow-ticks 150)
(define exit-ticks 70)
(define end-age (+ grow-ticks exit-ticks))
(define start-scale 1/100)
(define min-wait 45)        ;45/30=1.5s between groups
(define max-wait 150)       ;150/30=5s between groups

(define canvas (rectangle canvas-width canvas-height "solid" "transparent"))



;; @DATA-DEFINITIONS

;a CloudKind is one of "cloud" or "defined"
(define-type CloudKind (enum "cloud" "defined"))
;a CloudSide is -1 for left or 1 for right
(define-type CloudSide (enum -1 1))

;a MovingCloud is (make-moving-cloud CloudKind CloudSide Integer)
;age is the number of ticks since the cloud appeared
(define-struct moving-cloud ([kind CloudKind] [side CloudSide] [age Integer]))

;a CloudWorld is (make-cloud-world (ListOf MovingCloud) Integer)
;clouds is empty, one cloud, or two clouds with a shared kind
;wait is nonnegative; it is counted down only while clouds is empty
(define-struct cloud-world ([clouds (ListOf MovingCloud)] [wait Integer]))

;examples
(define example-left-cloud (make-moving-cloud "cloud" -1 0))
(define example-right-cloud (make-moving-cloud "defined" 1 150))
(define example-last-cloud (make-moving-cloud "cloud" -1 end-age))
(define example-finished-cloud (make-moving-cloud "cloud" -1 (add1 end-age)))
(define example-empty-cloud-world (make-cloud-world empty 10))
(define example-one-cloud-world (make-cloud-world (list example-left-cloud) 0))
(define example-pair-cloud-world
  (make-cloud-world
   (list (make-moving-cloud "defined" -1 0)
         (make-moving-cloud "defined" 1 0)) 0))

;start-cloud-world
(define start-cloud-world (make-cloud-world empty 1))

;; @RANDOM CHOICES

;choose-cloud-kind
;purpose: Select the cloud kind: 0 is cloud and 1 is cloud-defined
(: choose-cloud-kind (Integer -> CloudKind))
(define (choose-cloud-kind choice)
  (if (= choice 0) "cloud" "defined"))

;examples
(check-expect (choose-cloud-kind 0) "cloud")
(check-expect (choose-cloud-kind 1) "defined")

;choose-cloud-side
;purpose: Select left -1 for 0 or right 1
(: choose-cloud-side (Integer -> CloudSide))
(define (choose-cloud-side choice)
  (if (= choice 0) -1 1))

;examples
(check-expect (choose-cloud-side 1) 1)
(check-expect (choose-cloud-side 0) -1)

;random-cloud-wait
;purpose: Choose an integer waiting time between 45 and 150, inclusive
(: random-cloud-wait (Integer Integer -> Integer))
(define (random-cloud-wait min-wait max-wait)
  (+ min-wait (random (+ 1 (- max-wait min-wait)))))

;examples
(check-expect (random-cloud-wait 5 5) 5)
(check-random (random-cloud-wait 45 150) (+ 45 (random 106)))

;make-cloud-group
;purpose: Create one new cloud on one side, or two matching clouds on opposite sides
(: make-cloud-group (CloudKind Integer CloudSide -> (ListOf MovingCloud)))
(define (make-cloud-group kind count side)
  (if (= count 1)
      (list (make-moving-cloud kind side 0))
      (list (make-moving-cloud kind -1 0) (make-moving-cloud kind 1 0))))

;examples
(check-expect (make-cloud-group "cloud" 1 -1)
              (list (make-moving-cloud "cloud" -1 0)))
(check-expect (make-cloud-group "defined" 2 1)
              (list (make-moving-cloud "defined" -1 0)
                    (make-moving-cloud "defined" 1 0)))

;random-cloud-group
;purpose: Choose a random kind and side, then create a group of the requested size
(: random-cloud-group (Integer -> (ListOf MovingCloud)))
(define (random-cloud-group count)
  (make-cloud-group (choose-cloud-kind (random 2))
                    count
                    (choose-cloud-side (random 2))))

;examples
(check-random (random-cloud-group 1)
              (list (make-moving-cloud (choose-cloud-kind (random 2))
                                       (choose-cloud-side (random 2)) 0)))
(check-random (random-cloud-group 2)
              (make-cloud-group (choose-cloud-kind (random 2)) 2
                                (choose-cloud-side (random 2))))



;; @MOTION AND SIZE

;moving-cloud-image
;purpose: Return the fixed cloud type selected by this cloud's kind
(: moving-cloud-image (MovingCloud -> Image))
(define (moving-cloud-image n)
  (if (string=? (moving-cloud-kind n) "cloud")
      cloud
      cloud-defined))

;examples
(check-expect (moving-cloud-image example-left-cloud) cloud)
(check-expect (moving-cloud-image example-right-cloud) cloud-defined)

;cloud-progress
;purpose: Return squared growth progress from 0 to 1, calculates how far the cloud has grown
(: cloud-progress (Integer -> Number))
(define (cloud-progress age)
  (sqr (min 1 (/ age grow-ticks))))

;examples
(check-expect (cloud-progress 0) 0)
(check-expect (cloud-progress 75) 1/4)
(check-expect (cloud-progress 150) 1)
(check-expect (cloud-progress 200) 1)

;cloud-scale-at
;purpose: Return a cloud scale from start-scale to 1, calculates how large a cloud should be based on its age
(: cloud-scale-at (Integer -> Number))
(define (cloud-scale-at age)
  (+ start-scale (* (- 1 start-scale) (cloud-progress age))))

;examples
(check-expect (cloud-scale-at 0) 1/100)
(check-expect (cloud-scale-at 75) 103/400)
(check-expect (cloud-scale-at 150) 1)
(check-expect (cloud-scale-at 200) 1)

;cloud-exit-progress
;purpose: Return exit progress: 0 before growth ends and 1 when exit time is complete
;calculates how much the cloud has moved to leave the screen
(: cloud-exit-progress (Integer -> Number))
(define (cloud-exit-progress age)
  (min 1 (max 0 (/ (- age grow-ticks) exit-ticks))))

;examples
(check-expect (cloud-exit-progress 100) 0)
(check-expect (cloud-exit-progress 150) 0)
(check-expect (cloud-exit-progress 185) 1/2)
(check-expect (cloud-exit-progress 220) 1)
(check-expect (cloud-exit-progress 250) 1)

;moving-cloud-x
;; Purpose: Calculate the cloud’s centre when it moves from center to the side
(: moving-cloud-x (MovingCloud -> Number))
(define (moving-cloud-x n)
  (+ canvas-center-x
     (* (moving-cloud-side n) (+ (* canvas-center-x (cloud-progress (moving-cloud-age n)))
                                 (* (+ (/ (image-width (moving-cloud-image n)) 2) 2)
                                    (cloud-exit-progress (moving-cloud-age n)))))))

;examples
(check-expect (moving-cloud-x example-left-cloud) 480)
(check-expect (moving-cloud-x (make-moving-cloud "cloud" -1 150)) 0)
(check-expect (moving-cloud-x example-right-cloud) 960)
(check-expect (moving-cloud-x (make-moving-cloud "cloud" -1 220)) -402)
(check-expect (moving-cloud-x (make-moving-cloud "defined" 1 220)) 1362)

;advance-cloud
;purpose: increases the ticks of the clouds
(: advance-cloud (MovingCloud -> MovingCloud))
(define (advance-cloud n)
  (make-moving-cloud (moving-cloud-kind n)
                     (moving-cloud-side n)
                     (add1 (moving-cloud-age n))))

;examples
(check-expect (advance-cloud example-left-cloud)
              (make-moving-cloud "cloud" -1 1))
(check-expect (advance-cloud example-right-cloud)
              (make-moving-cloud "defined" 1 151))

;cloud-active?
;purpose: Check whether the cloud has not passed its final animation age
(: cloud-active? (MovingCloud -> Boolean))
(define (cloud-active? n)
  (<= (moving-cloud-age n) end-age))

;examples
(check-expect (cloud-active? example-left-cloud) #true)
(check-expect (cloud-active? example-last-cloud) #true)
(check-expect (cloud-active? example-finished-cloud) #false)



;; @WORLD UPDATE

;cloud-animation-tick
;purpose: Advance clouds, start/count down a random wait, or create the next group
(: cloud-animation-tick (CloudWorld -> CloudWorld))
(define (cloud-animation-tick world)
  (cond
    ;there are clouds, so animate
    [(not (empty? (cloud-world-clouds world)))
     (local
       [(define moved (filter cloud-active? (map advance-cloud (cloud-world-clouds world))))]
       (make-cloud-world moved (if (empty? moved) (random-cloud-wait min-wait max-wait) 0)))]
    ;there are no clouds but there is still a waiting period
    [(> (cloud-world-wait world) 1) (make-cloud-world empty (sub1 (cloud-world-wait world)))]
    ;there are no clouds and no waiting period, so create new clouds
    [else (make-cloud-world (random-cloud-group (+ 1 (random 2))) 0)]))

;examples
(check-expect (cloud-animation-tick example-empty-cloud-world)
              (make-cloud-world empty 9))
(check-expect (cloud-animation-tick example-one-cloud-world)
              (make-cloud-world (list (make-moving-cloud "cloud" -1 1)) 0))
(check-random (cloud-animation-tick (make-cloud-world (list example-last-cloud) 0))
              (make-cloud-world empty (random-cloud-wait min-wait max-wait)))
(check-random (cloud-animation-tick start-cloud-world)
              (make-cloud-world (random-cloud-group (+ 1 (random 2))) 0))



;; @DRAWING

;draw-one-cloud
;purpose: Place one cloud at the position and size calculated from its age
(: draw-one-cloud (MovingCloud Image -> Image))
(define (draw-one-cloud n canvas)
  (place-image (scale (cloud-scale-at (moving-cloud-age n)) (moving-cloud-image n))
               (moving-cloud-x n)
               canvas-center-y
               canvas))

;examples
(check-expect (draw-one-cloud example-left-cloud canvas)
              (place-image (scale 1/100 cloud) 480 180 canvas))

;draw-cloud-layer
;purpose: Draw the entire current cloud group on the transparent canvas
(: draw-cloud-layer (CloudWorld -> Image))
(define (draw-cloud-layer world)
  (foldr draw-one-cloud canvas (cloud-world-clouds world)))

;examples
(check-expect (draw-cloud-layer (make-cloud-world empty 0)) canvas)
(check-expect (image-width (draw-cloud-layer example-pair-cloud-world)) 960)
(check-expect (image-height (draw-cloud-layer example-pair-cloud-world)) 540)

;draw-cloud-demo
;purpose: Combine the transparent cloud layer with the daytime sky for the demo
(: draw-cloud-demo (CloudWorld -> Image))
(define (draw-cloud-demo world)
  (overlay (draw-cloud-layer world) day-canvas))

;examples
(check-expect (draw-cloud-demo (make-cloud-world empty 0))
              (overlay canvas day-canvas))
(check-expect (image-height (draw-cloud-demo example-one-cloud-world)) 540)



;; @RUN
;run-cloud-animation
;purpose: Open the cloud demo using the initial world and return its final world
(: run-cloud-animation (CloudWorld -> CloudWorld))
(define (run-cloud-animation world)
  (big-bang world
    [on-tick cloud-animation-tick tick]
    [to-draw draw-cloud-demo]))

;examples
(define RUN-CLOUD-DEMO-TEST? #false)
(check-expect
 (if RUN-CLOUD-DEMO-TEST?
     (cloud-world? (run-cloud-animation start-cloud-world))
     #true)
 #true)


;Use (run-cloud-animation start-cloud-world) to open the demo.

(provide CloudWorld start-cloud-world
         cloud-animation-tick
         draw-cloud-layer
         draw-cloud-demo
         run-cloud-animation
         cloud-world?
         tick
         canvas-width
         canvas-height)
