;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-intermediate-lambda-reader.ss" "lang")((modname cloud_animations) (read-case-sensitive #t) (teachpacks ()) (htdp-settings #(#t constructor repeating-decimal #f #t none #f () #f)))
;; the first three lines of this file were inserted by drracket. they record metadata
; filename: cloud_animations.rkt
; date: 1.12.2026
; author: Leonida Ilioska
; purpose: cloud animations when the plane is flying


(require 2htdp/image)
(require 2htdp/universe)
(require sludges)

;; @CLOUD1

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
;cloud1-canvas
(define cloud-canvas
  (rectangle cloud-width cloud-height "solid" "transparent"))

;faint outer layers
;cloud1-halo
(define cloud-halo
  (overlay
   (ellipse 660 130 "solid" cloud-edge-color)
   (ellipse 700 150 "solid" cloud-halo-color)
   (ellipse 740 170 "solid" cloud-halo-color)))

;cloud1-body
(define cloud-body
  (ellipse 560 100 "solid" cloud-body-color))

;cloud1-core-left
(define cloud-core-left
  (overlay
   (ellipse 190 44 "solid" cloud-core-color)
   (ellipse 250 70 "solid" cloud-body-color)))

;cloud1-core-middle
(define cloud-core-middle
  (overlay
   (ellipse 210 58 "solid" cloud-core-color)
   (ellipse 280 90 "solid" cloud-edge-color)))

;cloud1-core-right
(define cloud-core-right
  (overlay
   (ellipse 150 36 "solid" cloud-body-color)
   (ellipse 230 62 "solid" cloud-edge-color)))

;cloud1-wisp-long
(define cloud-wisp-long
  (ellipse 760 8 "solid" cloud-wisp-color))

;cloud1-wisp-medium
(define cloud-wisp-medium
  (ellipse 560 12 "solid" cloud-wisp-color))

;cloud1-wisp-short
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



;; @RANDOM-CLOUD-ANIMATION
;one cloud: random type and random side
;two clouds: random shared type, one moving left and one right
;a new group starts only after the old group leaves and a randomly selected 1.5 to 5 second delay has elapsed.
;each cloud grows from 1% to 100%, reaches the edge and leaves at full size



;; @SETTINGS
(define cloud-animation-width 960)
(define cloud-animation-height 540)
(define cloud-center-x (/ cloud-animation-width 2))
(define cloud-center-y 120)
(define cloud-tick-seconds 1/30)
(define cloud-grow-ticks 150)     ;150 / 30 = 5s from centre to side
(define cloud-exit-ticks 70)      ;another 70 ticks to leave the screen
(define cloud-end-age (+ cloud-grow-ticks cloud-exit-ticks))
(define cloud-start-scale 1/100)
(define cloud-min-wait 45)        ;45 / 30 = 1.5s between groups
(define cloud-max-wait 150)       ;150 / 30 = 5s between groups

;original image constants. freeze caches their pixels; it does not pause
;the animation. scale and place-image can still change their size/location
(define cloud-soft-image (freeze cloud))
(define cloud-defined-image (freeze cloud-defined))
(define cloud-empty-canvas
  (rectangle cloud-animation-width cloud-animation-height
             "solid" "transparent"))
(define cloud-demo-sky
  (rectangle cloud-animation-width cloud-animation-height
             "solid" (make-color 160 213 241)))



;; @DATA
;a moving-cloud is a structure
;a kind: one of "cloud" or "defined"
;a side: one of -1 (left) or 1 (right)
;age: the number of ticks since this cloud was created
;; A MovingCloud is (make-moving-cloud String Integer Integer).
;; kind is "cloud" or "defined"; side is -1 or 1; age is nonnegative.
(define-struct moving-cloud [kind side age])
;; Example of a MovingCloud at the start of a leftward pass.
(define EXAMPLE-MOVING-CLOUD (make-moving-cloud "cloud" -1 0))

;a cloudworld is a structure
;clouds: the current group (empty, one cloud or two matching clouds)
;wait: ticks left until a new group, counted down only when clouds is empty
;paused: space freezes the whole state; stopped: escape ends the demo
;types: (make-cloud-world (listof MovingCloud) Natural Boolean Boolean)
;; A CloudWorld is (make-cloud-world (ListOf MovingCloud) Integer Boolean Boolean).
;; wait is nonnegative; paused and stopped are flags.
(define-struct cloud-world [clouds wait paused stopped])

;the first group
(define start-cloud-world (make-cloud-world empty 1 #false #false))



;; @RANDOM-CHOICES
;types: Natural -> CloudKind
;choices are made once when a group or waiting period is created

;types: natural -> cloudkind
;choice must be 0 or 1
(: choose-cloud-kind (Integer -> String))
;; Selects the soft or defined cloud image from choice 0 or 1.
(define (choose-cloud-kind choice)
  (if (= choice 0) "cloud" "defined"))

;types: natural -> cloudside
(: choose-cloud-side (Integer -> Integer))
;; Selects left (-1) or right (1) from choice 0 or 1.
(define (choose-cloud-side choice)
  (if (= choice 0) -1 1))

;types: natural natural -> natural
;random n produces an integer from 0 through n-1
;adding 45 changes 0..105 into 45..150, inclusive
(: random-cloud-wait (Integer Integer -> Integer))
;; Chooses an inclusive waiting time; minimum must not exceed maximum.
(define (random-cloud-wait minimum maximum)
  (+ minimum (random (+ 1 (- maximum minimum)))))

;types: cloudkind natural cloudside -> (listof movingcloud)
;count must be 1 or 2. selecting kind before building the pair ensures that the two clouds cannot have different types
(: make-cloud-group (String Integer Integer -> (ListOf MovingCloud)))
;; Creates one cloud on the chosen side or two matching clouds on opposite sides.
(define (make-cloud-group kind count side)
  (if (= count 1)
      (list (make-moving-cloud kind side 0))
      (list (make-moving-cloud kind -1 0)
            (make-moving-cloud kind 1 0))))

;types: natural -> (listof movingcloud)
;count must be 1 or 2
(: random-cloud-group (Integer -> (ListOf MovingCloud)))
;; Chooses a cloud kind and side, then constructs the group.
(define (random-cloud-group count)
  (make-cloud-group (choose-cloud-kind (random 2))
                    count
                    (choose-cloud-side (random 2))))



;; @MOTION-AND-SIZE
;movingcloud -> image
(: moving-cloud-image (MovingCloud -> Image))
;; Returns the stored image for the cloud kind.
(define (moving-cloud-image c)
  (if (string=? (moving-cloud-kind c) "cloud")
      cloud-soft-image
      cloud-defined-image))

;types: natural -> number
;progress increases from 0 to 1 during the first 150 ticks
;squaring makes the early motion slow and the later motion faster
(: cloud-progress (Integer -> Number))
;; Returns the normalized movement progress for a nonnegative age.
(define (cloud-progress age)
  (sqr (min 1 (/ age cloud-grow-ticks))))

;types: natural -> number
;0.01 at the centre; exactly 1 at the edge and afterward
(: cloud-scale-at (Integer -> Number))
;; Computes the cloud scale for its age in ticks.
(define (cloud-scale-at age)
  (+ cloud-start-scale
     (* (- 1 cloud-start-scale) (cloud-progress age))))

;types: natural -> number
;0 until the cloud reaches the side; then increases to 1 while leaving
(: cloud-exit-progress (Integer -> Number))
;; Computes the fraction of the cloud exit animation that has elapsed.
(define (cloud-exit-progress age)
  (min 1 (max 0 (/ (- age cloud-grow-ticks) cloud-exit-ticks))))

;types: movingcloud -> number
(: moving-cloud-x (MovingCloud -> Number))
;; Computes the horizontal center of the moving cloud in pixels.
(define (moving-cloud-x c)
  (+ cloud-center-x
     (* (moving-cloud-side c)
        (+ (* cloud-center-x (cloud-progress (moving-cloud-age c)))
           (* (+ (/ (image-width (moving-cloud-image c)) 2) 2)
              (cloud-exit-progress (moving-cloud-age c)))))))

;types: movingcloud -> movingcloud
;make a new cloud record with the same type and side, but one tick older
(: advance-cloud (MovingCloud -> MovingCloud))
;; Returns the same cloud one tick older.
(define (advance-cloud c)
  (make-moving-cloud (moving-cloud-kind c)
                     (moving-cloud-side c)
                     (add1 (moving-cloud-age c))))

;types: movingcloud -> boolean
;at the last retained age the full image is already outside the canvas
(: cloud-active? (MovingCloud -> Boolean))
;; Reports whether the cloud has not passed its final animation tick.
(define (cloud-active? c)
  (<= (moving-cloud-age c) cloud-end-age))



;; @WORLD-UPDATE
;types: cloudworld -> cloudworld
(: cloud-animation-tick (CloudWorld -> CloudWorld))
;; Advances existing clouds or counts down to the next group.
(define (cloud-animation-tick world)
  (cond
    ;paused/stopped worlds are returned unchanged, with no random calls
    [(or (cloud-world-paused world) (cloud-world-stopped world)) world]

    ;clouds are on screen: advance all ages and remove finished clouds
    [(not (empty? (cloud-world-clouds world)))
     (local [(define moved
               (filter cloud-active?
                       (map advance-cloud (cloud-world-clouds world))))]
       (make-cloud-world moved
                         (if (empty? moved)
                             (random-cloud-wait cloud-min-wait cloud-max-wait)
                             0)
                         #false #false))]

    ;the previous group has left: count down the chosen waiting period
    [(> (cloud-world-wait world) 1)
     (make-cloud-world empty (sub1 (cloud-world-wait world)) #false #false)]

    ;the wait is over: choose one new group and store it in the world
    [else
     (make-cloud-world (random-cloud-group (+ 1 (random 2)))
                       0 #false #false)]))

;types: cloudworld keyevent -> cloudworld
(: cloud-animation-key (CloudWorld KeyEvent -> CloudWorld))
;; Processes the pause, reset and stop commands for the cloud demo.
(define (cloud-animation-key world key)
  (cond
    [(key=? key " ")
     (make-cloud-world (cloud-world-clouds world) (cloud-world-wait world)
                       (not (cloud-world-paused world))
                       (cloud-world-stopped world))]
    [(or (key=? key "r") (key=? key "r")) start-cloud-world]
    [(key=? key "escape")
     (make-cloud-world (cloud-world-clouds world) (cloud-world-wait world)
                       (cloud-world-paused world) #true)]
    [else world]))



;; @DRAWING
;types: movingcloud image -> image
(: draw-one-cloud (MovingCloud Image -> Image))
;; Places one scaled cloud on the supplied scene.
(define (draw-one-cloud c scene)
  (place-image (scale (cloud-scale-at (moving-cloud-age c))
                      (moving-cloud-image c))
               (moving-cloud-x c)
               cloud-center-y
               scene))

;types: cloudworld -> image
;transparent layer: place this behind your cockpit and over the sky
(: draw-cloud-layer (CloudWorld -> Image))
;; Draws all active clouds on a transparent canvas.
(define (draw-cloud-layer world)
  (foldr draw-one-cloud cloud-empty-canvas (cloud-world-clouds world)))

;cloudworld -> image
(: draw-cloud-demo (CloudWorld -> Image))
;; Draws the cloud layer over the demo sky.
(define (draw-cloud-demo world)
  (overlay (draw-cloud-layer world) cloud-demo-sky))

;cloudworld -> cloudworld
(: run-cloud-animation (CloudWorld -> CloudWorld))
;; Runs the interactive cloud demo and returns its final world.
(define (run-cloud-animation world)
  (big-bang world
    [on-tick cloud-animation-tick cloud-tick-seconds]
    [on-key cloud-animation-key]
    [to-draw draw-cloud-demo]
    [stop-when cloud-world-stopped]))

;; Use run-cloud-animation with start-cloud-world to open the demo.

(provide CloudWorld start-cloud-world
         cloud-animation-tick
         cloud-animation-key
         draw-cloud-layer
         draw-cloud-demo
         run-cloud-animation
         cloud-world?
         cloud-world-stopped
         cloud-tick-seconds
         cloud-animation-width
         cloud-animation-height)
