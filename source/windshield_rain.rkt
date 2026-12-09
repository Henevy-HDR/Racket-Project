;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname windshield_rain) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
;; the first three lines of this file were inserted by drracket. they record metadata
; filename: cloud_animations.rkt
; date: 8.12.2026
; author: Leonida Ilioska
; purpose: rain and wipers animation

(require 2htdp/image)
(require 2htdp/universe)
(require sludges)


;; @CLOUDY-DAY
(define cloudy-day
  (above
   (rectangle 960 30 "solid" (make-color 111 133 150))
   (rectangle 960 30 "solid" (make-color 115 136 153))
   (rectangle 960 30 "solid" (make-color 118 140 156))
   (rectangle 960 30 "solid" (make-color 122 143 158))
   (rectangle 960 30 "solid" (make-color 126 146 161))
   (rectangle 960 30 "solid" (make-color 130 149 164))
   (rectangle 960 30 "solid" (make-color 133 153 167))
   (rectangle 960 30 "solid" (make-color 137 156 170))
   (rectangle 960 30 "solid" (make-color 141 159 173))
   (rectangle 960 30 "solid" (make-color 145 163 175))
   (rectangle 960 30 "solid" (make-color 148 166 178))
   (rectangle 960 30 "solid" (make-color 152 169 181))
   (rectangle 960 30 "solid" (make-color 156 173 184))
   (rectangle 960 30 "solid" (make-color 159 176 187))
   (rectangle 960 30 "solid" (make-color 163 179 190))
   (rectangle 960 30 "solid" (make-color 167 182 192))
   (rectangle 960 30 "solid" (make-color 171 186 195))
   (rectangle 960 30 "solid" (make-color 174 189 198))))

;; @CONSTANTS
(define canvas-width 960)
(define canvas-height 540)
(define tick 1/30)
(define wiper-period 90)
(define wiper-length 230)
(define wiper-pivot-y 280)
(define canvas (rectangle canvas-width canvas-height "solid" "transparent"))



;; @STRUCTS

;raindrop
(define-struct raindrop ([x Number] [y Number] [speed Number]))

;windshield
;strength: 0 means dry (no new drops), 1 to 3 means rain (more streaks in the air)
(define-struct windshield
  ([beads (ListOf Raindrop)] [frame Integer] [strength Integer] [wipers Boolean] [wiper-phase Integer]))



;; @DROPS

;new-drop
;purpose: Create a raindrop with a random position and speed
(: new-drop (Integer -> Raindrop))
(define (new-drop index)
  (make-raindrop (+ 30 (random 900)) (+ 10 (random 250)) (+ 2 (random 4))))

;examples
(check-random (new-drop 0)
              (make-raindrop (+ 30 (random 900)) (+ 10 (random 250)) (+ 2 (random 4))))
(check-random (new-drop 5)
              (make-raindrop (+ 30 (random 900)) (+ 10 (random 250)) (+ 2 (random 4))))

;dry-windshield
;defines an initially empty rain state
(define dry-windshield (make-windshield empty 0 0 #false 0))

;start-windshield
;defines a rainy starting state containing 60 drops
(define start-windshield (make-windshield (build-list 60 new-drop) 0 2 #false 0))

;advance-drop
;purpose: Move one drop down and slightly towards the side
(: advance-drop (Raindrop -> Raindrop))
(define (advance-drop drop)
  (make-raindrop (+ (raindrop-x drop) (if (< (raindrop-x drop) 480) -1 1))
                 (+ (raindrop-y drop) (raindrop-speed drop))
                 (raindrop-speed drop)))

;examples
(check-expect (advance-drop (make-raindrop 100 20 2)) (make-raindrop 99 22 2))
(check-expect (advance-drop (make-raindrop 480 50 4)) (make-raindrop 481 54 4))

;drop-visible?
;purpose: Check whether a drop is still inside the rain area
(: drop-visible? (Raindrop -> Boolean))
(define (drop-visible? drop)
  (and (> (raindrop-x drop) 0) (< (raindrop-x drop) canvas-width) (< (raindrop-y drop) 280)))

;examples
(check-expect (drop-visible? (make-raindrop 0 100 3)) #false)
(check-expect (drop-visible? (make-raindrop 959 279 3)) #true)



;; @WIPERS

;wiper-angle
;purpose: Calculate the wiper angle from its sweep phase
(: wiper-angle (Integer -> Number))
(define (wiper-angle phase)
  (* 150 (/ (min phase (- wiper-period phase)) (/ wiper-period 2))))

;examples
(check-expect (wiper-angle 0) 0)
(check-expect (wiper-angle 27) 90)
(check-expect (wiper-angle 63) 90)

;wipers-moving?
;purpose: Check whether the wipers are on or finishing a sweep
(: wipers-moving? (Windshield -> Boolean))
(define (wipers-moving? world)
  (or (windshield-wipers world) (> (windshield-wiper-phase world) 0)))

;examples
(check-expect (wipers-moving? (make-windshield empty 0 0 #false 0)) #false)
(check-expect (wipers-moving? (make-windshield empty 0 0 #true 0)) #true)
(check-expect (wipers-moving? (make-windshield empty 0 0 #false 20)) #true)

;wiped-by?
;purpose: Check whether one wiper touches a drop
(: wiped-by? (Raindrop Number Integer -> Boolean))
(define (wiped-by? drop pivot phase)
  (local [(define dx (- (raindrop-x drop) pivot))
          (define dy (- wiper-pivot-y (raindrop-y drop)))
          (define distance (sqrt (+ (sqr dx) (sqr dy))))
          (define angle (* (/ 180 pi) (acos (/ dx (max 1 distance)))))]
    (and (>= dy 0)
         (> distance 100)
         (< distance wiper-length)
         (<= (abs (- angle (wiper-angle phase))) 6))))

;examples
(check-expect (wiped-by? (make-raindrop 250 130 3) 250 27) #true)
(check-expect (wiped-by? (make-raindrop 250 130 3) 250 0) #false)
(check-expect (wiped-by? (make-raindrop 250 230 3) 250 27) #false)

;wipe-drops
;purpose: Remove the drops touched by either wiper
(: wipe-drops ((ListOf Raindrop) Integer -> (ListOf Raindrop)))
(define (wipe-drops drops phase)
  (filter (lambda (drop)
            (not (or (wiped-by? drop 250 phase) (wiped-by? drop 710 phase))))
          drops))

;examples
(check-expect (wipe-drops empty 27) empty)
(check-expect
 (wipe-drops (list (make-raindrop 250 130 3)
                   (make-raindrop 710 130 3)
                   (make-raindrop 480 100 3)) 27)
 (list (make-raindrop 480 100 3)))



;; @UPDATE

;windshield-tick
;purpose: Move the drops, add a new drop when raining and update the wipers
(: windshield-tick (Windshield -> Windshield))
(define (windshield-tick world)
  (local [(define moved (filter drop-visible? (map advance-drop (windshield-beads world))))
          ;a dry windshield gets no new drops
          (define drops
            (if (zero? (windshield-strength world)) moved (cons (new-drop 0) moved)))
          (define phase
            (cond
              [(not (wipers-moving? world)) 0]
              [(>= (windshield-wiper-phase world) (sub1 wiper-period)) 0]
              [else (add1 (windshield-wiper-phase world))]))]
    (make-windshield
     (if (wipers-moving? world)
         (wipe-drops drops phase)
         drops)
     (add1 (windshield-frame world))
     (windshield-strength world)
     (windshield-wipers world)
     phase)))

;examples
(check-expect (windshield-tick dry-windshield)
              (make-windshield empty 1 0 #false 0))
(check-expect
 (windshield-tick (make-windshield (list (make-raindrop 100 100 3)
                                        (make-raindrop 700 279 3)) 5 0 #false 0))
 (make-windshield (list (make-raindrop 99 103 3)) 6 0 #false 0))
(check-expect (windshield-tick (make-windshield empty 0 0 #true 10))
              (make-windshield empty 1 0 #true 11))



;; @CONTROLS

;set-rain-strength
;purpose: Set the rain strength: 0 is dry and 1 to 3 is rain
(: set-rain-strength (Windshield Integer -> Windshield))
(define (set-rain-strength world strength)
  (make-windshield (windshield-beads world) (windshield-frame world) strength
                   (windshield-wipers world) (windshield-wiper-phase world)))

;examples
(check-expect (set-rain-strength dry-windshield 3)
              (make-windshield empty 0 3 #false 0))
(check-expect (set-rain-strength (make-windshield empty 10 2 #true 30) 0)
              (make-windshield empty 10 0 #true 30))

;toggle-wipers
;purpose: Switch the wipers on or off
(: toggle-wipers (Windshield -> Windshield))
(define (toggle-wipers world)
  (make-windshield (windshield-beads world) (windshield-frame world)
                   (windshield-strength world)
                   (not (windshield-wipers world)) (windshield-wiper-phase world)))

;examples
(check-expect (toggle-wipers (make-windshield empty 5 2 #true 30))
              (make-windshield empty 5 2 #false 30))
(check-expect (toggle-wipers (toggle-wipers start-windshield)) start-windshield)

;windshield-key
;purpose: Switch the wipers on or off when w or W is pressed
(: windshield-key (Windshield KeyEvent -> Windshield))
(define (windshield-key world key)
  (cond
    [(or (key=? key "w") (key=? key "W")) (toggle-wipers world)]
    [else world]))

;examples
(check-expect (windshield-key dry-windshield "w")
              (make-windshield empty 0 0 #true 0))
(check-expect (windshield-key (make-windshield empty 3 2 #true 20) "W")
              (make-windshield empty 3 2 #false 20))



;; @DRAWING

;drop-image
(define drop-image (ellipse 3 7 "solid" (make-color 220 240 255 150)))

;wiper-image
(define wiper-image
  (overlay/align "right" "middle"
                 (overlay/align "right" "middle"
                                (rectangle (/ wiper-length 2) 6 "solid" "black")
                                (rectangle wiper-length 3 "solid" "dimgray"))
                 (rectangle (* 2 wiper-length) 12 "solid" "transparent")))

;rain-streak
(define rain-streak
  (line 0 15 (make-color 220 240 255 55)))

;draw-one-drop
;purpose: Draw one drop at its current position on cloudy-day
(: draw-one-drop (Raindrop Image -> Image))
(define (draw-one-drop drop cloudy-day)
  (place-image drop-image (raindrop-x drop) (raindrop-y drop) cloudy-day))

;examples
(check-expect (draw-one-drop (make-raindrop 100 50 3) canvas)
              (place-image drop-image 100 50 canvas))
(check-expect (draw-one-drop (make-raindrop 700 200 5) cloudy-day)
              (place-image drop-image 700 200 cloudy-day))

;draw-one-wiper
;purpose: Rotate and draw one wiper at its pivot on cloudy-day
(: draw-one-wiper (Number Number Image -> Image))
(define (draw-one-wiper pivot angle cloudy-day)
  (place-image (rotate angle wiper-image) pivot wiper-pivot-y cloudy-day))

;examples
(check-expect (draw-one-wiper 250 0 canvas)
              (place-image wiper-image 250 280 canvas))
(check-expect (draw-one-wiper 710 90 cloudy-day)
              (place-image (rotate 90 wiper-image) 710 280 cloudy-day))

;draw-wipers
;purpose: Draw both wipers on the image while they are moving on cloudy-day
(: draw-wipers (Windshield Image -> Image))
(define (draw-wipers world cloudy-day)
  (if (wipers-moving? world)
      (draw-one-wiper 250 (wiper-angle (windshield-wiper-phase world))
        (draw-one-wiper 710 (wiper-angle (windshield-wiper-phase world)) cloudy-day))
      cloudy-day))

;examples
(check-expect (draw-wipers dry-windshield cloudy-day) cloudy-day)
(check-expect (draw-wipers (make-windshield empty 0 0 #true 27) canvas)
              (place-image (rotate 90 wiper-image) 250 280
                           (place-image (rotate 90 wiper-image) 710 280 canvas)))

;draw-windshield-and-drop
;purpose: Draw the drops and wipers on a transparent canvas
(: draw-windshield-and-drop (Windshield -> Image))
(define (draw-windshield-and-drop world)
  (draw-wipers world (foldr draw-one-drop canvas (windshield-beads world))))

;examples
(check-expect (draw-windshield-and-drop dry-windshield) canvas)
(check-expect
 (draw-windshield-and-drop (make-windshield (list (make-raindrop 100 50 3)) 0 0 #false 0))
 (place-image drop-image 100 50 canvas))

;draw-rain-streaks
;purpose: Draw moving rain lines on the supplied image
(: draw-rain-streaks (Integer Integer Image -> Image))
(define (draw-rain-streaks count frame cloudy-day)
  (if (= count 0)
      cloudy-day
      (place-image
       rain-streak
       (modulo (* count 137) canvas-width)
       (modulo (+ (* count 79) (* frame 12)) canvas-height)
       (draw-rain-streaks (sub1 count) frame cloudy-day))))

;examples
(check-expect (draw-rain-streaks 0 10 cloudy-day) cloudy-day)
(check-expect (draw-rain-streaks 1 0 cloudy-day)
              (place-image rain-streak 137 79 cloudy-day))
(check-expect (draw-rain-streaks 1 40 cloudy-day)
              (place-image rain-streak 137 19 cloudy-day))

;draw-windshield
;purpose: Combine the rain lines, drops and wipers with the cloudy sky
(: draw-windshield (Windshield -> Image))
(define (draw-windshield world)
  (overlay (draw-windshield-and-drop world)
           (draw-rain-streaks (* 22 (windshield-strength world))
                              (windshield-frame world) cloudy-day)))

;examples
(check-expect (draw-windshield dry-windshield) (overlay canvas cloudy-day))
(check-expect
 (draw-windshield (make-windshield (list (make-raindrop 100 50 3)) 0 0 #false 0))
 (overlay (place-image drop-image 100 50 canvas) cloudy-day))



;; @RUN

;run-windshield
;purpose: Start the rain animation with the supplied initial state
(: run-windshield (Windshield -> Windshield))
(define (run-windshield world)
  (big-bang world
    [on-tick windshield-tick tick]
    [on-key windshield-key]
    [to-draw draw-windshield]))

;examples
;Set this to #true to test the demo, then close its window to finish the test.
(define RUN-RAIN-DEMO-TEST? #false)
(check-expect
 (if RUN-RAIN-DEMO-TEST?
     (windshield? (run-windshield start-windshield))
     #true)
 #true)



;; @CHECK-EXPECT

(check-expect (advance-drop (make-raindrop 200 100 3)) (make-raindrop 199 103 3))
(check-expect (advance-drop (make-raindrop 700 100 5)) (make-raindrop 701 105 5))
(check-expect (drop-visible? (make-raindrop 100 100 3)) #true)
(check-expect (drop-visible? (make-raindrop 100 280 3)) #false)
(check-expect (wiper-angle 45) 150)
(check-expect (toggle-wipers (make-windshield empty 0 0 #false 0)) (make-windshield empty 0 0 #true 0))
(check-expect (windshield-key (make-windshield empty 0 0 #false 0) "x") (make-windshield empty 0 0 #false 0))
(check-expect (windshield-wiper-phase (windshield-tick (make-windshield empty 0 0 #true 89))) 0)
(check-expect (windshield-beads (windshield-tick dry-windshield)) empty)
(check-expect (length (windshield-beads (windshield-tick (set-rain-strength dry-windshield 2)))) 1)
(check-expect (windshield-strength (set-rain-strength dry-windshield 2)) 2)

(provide Windshield
         start-windshield
         dry-windshield
         windshield?
         windshield-frame
         windshield-strength
         set-rain-strength
         windshield-wipers
         windshield-wiper-phase
         windshield-tick
         windshield-key
         toggle-wipers
         draw-windshield-and-drop
         draw-rain-streaks
         draw-windshield
         run-windshield
         cloudy-day)