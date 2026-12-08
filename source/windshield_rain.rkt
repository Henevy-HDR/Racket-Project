;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-intermediate-lambda-reader.ss" "lang")((modname windshield_rain) (read-case-sensitive #t) (teachpacks ()) (htdp-settings #(#t constructor repeating-decimal #f #t none #f () #f)))
; filename: windshield_rain.rkt
; date: 1.12.2026
; author: Leonida Ilioska
; purpose: rain animations


(require 2htdp/universe)
(require 2htdp/image)
(require sludges)


;; @CLOUDY-DAY-CANVAS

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




;; @WINDSHIELD-RAIN

;constants
(define rain-width 960)
(define rain-height 540)
(define rain-rate 1/30)
(define rain-max-beads 210)
(define rain-empty (rectangle rain-width rain-height "solid" "transparent"))



;; @WATER-DATA
;a glassbead is (make-glass-bead number number natural natural natural natural (listof posn) natural)
;x,y: head of the bead; size: 0..3; age/life/hold: animation ticks;
;trail: newest point first; phase: individual wobble offset.
;; A GlassBead is (make-glass-bead Number Number Integer Integer Integer
;; Integer (ListOf Posn) Integer). Size is 0..3; age/life/hold are nonnegative.
(define-struct glass-bead [x y size age life hold trail phase])

;; A Windshield stores active droplets, the animation tick, rain strength,
;; whether the demo is paused, the wiper switch, the sweep phase, and whether
;; the demo has stopped. Strength is 0 for dry, and 1 through 3 for rain.
;; The sweep phase tracks blade movement until the blades park.
;; A Windshield is (make-windshield (ListOf GlassBead) Integer Integer
;; Boolean Boolean Integer Boolean); frame and phase are nonnegative.
(define-struct windshield [beads frame strength paused wipers wiper-phase stopped])

(define dry-windshield (make-windshield empty 0 0 #false #false 0 #false))

;distance and boundaries use the positions of the cockpit graphics
;the opaque foreground supplies the exact final mask
;these approximate bounds avoid spawning invisible droplets behind the dashboard and poles
(: rain-panel-top (Number -> Number))
;; Estimates the upper edge of the dashboard at horizontal pixel x.
(define (rain-panel-top x)
  (- 440 (* 250 (sqrt (max 0 (- 1 (sqr (/ (- x 480) 600))))))))

(: rain-roof-bottom (Number -> Number))
;; Estimates the lower edge of the roof at horizontal pixel x.
(define (rain-roof-bottom x)
  (+ -200 (* 250 (sqrt (max 0 (- 1 (sqr (/ (- x 480) 600))))))))

(: on-glass? (Number Number -> Boolean))
;; Checks whether a point lies on the glass and clears the center pillar.
(define (on-glass? x y)
  (and (> x 20) (< x 940)
       (> y (+ 5 (rain-roof-bottom x)))
       (> y 5) (< y (- (rain-panel-top x) 7))
       (> x (+ 140 (* -0.364 y)))
       (< x (+ 820 (* 0.364 y)))
       (or (< x 461) (> x 499))))

(: rain-size (Integer -> Integer))
;; Maps a random draw in [0, 99] to one of four droplet sizes.
(define (rain-size n)
  (cond [(< n 48) 0] [(< n 78) 1] [(< n 94) 2] [else 3]))

(: new-bead-at (Number Number -> GlassBead))
;; Creates a fresh droplet with a random size, lifetime and time before sliding.
(define (new-bead-at x y)
  (local [(define size (rain-size (random 100)))]
    (make-glass-bead x y size 0 (+ 100 (random 160))
                     (+ 12 (* 16 (- 3 size)) (random 30))
                     empty (random 360))))

(: new-glass-bead (Integer -> GlassBead))
;; Samples a position until it lands on visible glass. The build-list index is unused.
;; Each draw has a positive chance of landing on the glass.
;; Probabilistic termination: with independent draws and positive success
;; probability p, the chance of no success after n attempts is (1-p)^n,
;; which approaches zero. There is no deterministic finite attempt bound.
(define (new-glass-bead ignored)
  (local [(define x (+ 25 (random 910)))
          (define y (+ 8 (random 272)))]
    (if (on-glass? x y)
        (new-bead-at x y)
        (new-glass-bead ignored))))

(: initial-glass-bead (Integer -> GlassBead))
;; Seeds the demo with a droplet at a random age so all drops age independently.
(define (initial-glass-bead index)
  (local [(define bead (new-glass-bead index))]
    (make-glass-bead (glass-bead-x bead) (glass-bead-y bead)
                     (glass-bead-size bead) (random 70)
                     (glass-bead-life bead) (glass-bead-hold bead)
                     empty (glass-bead-phase bead))))

(define start-windshield
  (make-windshield (build-list 110 initial-glass-bead) 0 2 #false #false 0 #false))



;; @DROPLET-GRAPHICS
;sprites are prepared once
;translucent rims, a dark lower edge and a tiny bright glint suggest a water lens without turning droplets solid white
(: bead-radius (Integer -> Number))
;; Converts a size index from 0 to 3 into a radius in pixels.
(define (bead-radius size)
  (list-ref (list 1.1 1.8 2.8 4.0) size))

(: water-sprite (Number Number -> Image))
;; Builds a droplet sprite from a pixel radius and opacity in [0, 1].
(define (water-sprite radius opacity)
  (freeze
   (place-images
    (list (ellipse (* radius 0.75) (* radius 0.3) "solid"
                   (make-color 245 251 255 (round (* opacity 190))))
          (ellipse (* radius 1.55) (* radius 2.05) "outline"
                   (make-pen (make-color 215 235 245 (round (* opacity 105)))
                             0.65 "solid" "round" "round"))
          (ellipse (* radius 1.7) (* radius 2.2) "solid"
                   (make-color 100 139 157 (round (* opacity 26))))
          (ellipse (* radius 1.9) (* radius 2.35) "outline"
                   (make-pen (make-color 27 48 60 (round (* opacity 82)))
                             0.7 "solid" "round" "round")))
    (list (make-posn (- 8 (* radius 0.25)) (- 9 (* radius 0.65)))
          (make-posn 8 9) (make-posn 8 9) (make-posn 8 9.5))
    (rectangle 16 20 "solid" "transparent"))))

(define water-sprites
  (build-list
   12
   (lambda (index)
     (water-sprite (bead-radius (modulo index 4))
                   (list-ref (list 1 0.55 0.25) (quotient index 4))))))

(: bead-sprite (GlassBead -> Image))
;; Selects a cached sprite by size and fades it near the end of its lifetime.
(define (bead-sprite bead)
  (list-ref
   water-sprites
   (+ (glass-bead-size bead)
      (* 4 (cond [(> (glass-bead-age bead) (- (glass-bead-life bead) 6)) 2]
                 [(> (glass-bead-age bead) (- (glass-bead-life bead) 15)) 1]
                 [else 0])))))



;; @DROPLET-MOVEMENT
;a small drop sticks first; a larger drop begins to run sooner.
;running drops accelerate, drift toward the sides and leave a short trail.
(: bead-slip (GlassBead -> Number))
;; Returns a movement factor that rises from 0 to 1 after the bead starts sliding.
(define (bead-slip bead)
  (min 1 (max 0 (/ (- (glass-bead-age bead) (glass-bead-hold bead)) 25))))

(: bead-dx (GlassBead -> Number))
;; Computes horizontal drift in pixels per tick, with wobble and outward motion.
(define (bead-dx bead)
  (* (bead-slip bead)
     (+ (* (/ (- (glass-bead-x bead) 480) 220)
           (+ 0.35 (* 0.3 (glass-bead-size bead))))
        (* 0.18 (sin (/ (+ (glass-bead-age bead)
                           (glass-bead-phase bead)) 12))))))

(: bead-dy (GlassBead -> Number))
;; Computes downward drift in pixels per tick. Larger beads slide faster.
(define (bead-dy bead)
  (* (bead-slip bead) (+ 0.55 (* 0.75 (glass-bead-size bead)))))

(: keep-trail ((ListOf %item) Integer -> (ListOf %item)))
;; Keeps at most amount items from the front of the list.
;; The list and the nonnegative limit both shrink until one is exhausted.
(define (keep-trail points amount)
  (cond [(or (empty? points) (= amount 0)) empty]
        [else (cons (first points) (keep-trail (rest points) (sub1 amount)))]))

(: advance-bead (GlassBead -> GlassBead))
;; Moves and ages one droplet. A sliding bead of nonzero size records a trail
;; point every other tick, keeping at most seven points.
(define (advance-bead bead)
  (make-glass-bead
   (+ (glass-bead-x bead) (bead-dx bead))
   (+ (glass-bead-y bead) (bead-dy bead))
   (glass-bead-size bead)
   (add1 (glass-bead-age bead))
   (glass-bead-life bead)
   (glass-bead-hold bead)
   (if (and (> (bead-slip bead) 0) (> (glass-bead-size bead) 0)
            (= (modulo (glass-bead-age bead) 2) 0))
       (keep-trail (cons (make-posn (glass-bead-x bead) (glass-bead-y bead))
                         (glass-bead-trail bead)) 7)
       (glass-bead-trail bead))
   (glass-bead-phase bead)))

(: bead-alive? (GlassBead -> Boolean))
;; Keeps droplets that are within their lifetime and still on visible glass.
(define (bead-alive? bead)
  (and (< (glass-bead-age bead) (glass-bead-life bead))
       (on-glass? (glass-bead-x bead) (glass-bead-y bead))))



;; @WIPERS
;two blades sweep over the outside of the glass. angles are in degrees.
;their pivots are hidden by the cockpit panel.
(define wiper-period 90)
(define wiper-length 230)
(define wiper-left-x 250)
(define wiper-right-x 710)
(define wiper-pivot-y 280)

(: wiper-angle (Integer -> Number))
;; Returns the blade angle in degrees for a tick in the out-and-back sweep.
(define (wiper-angle frame)
  (local [(define phase (modulo frame wiper-period))]
    (* 150 (/ (min phase (- wiper-period phase)) (/ wiper-period 2)))))

(: wiper-x (Number Number Number -> Number))
;; Finds the x coordinate along a blade from its pivot, distance and angle.
(define (wiper-x pivot radius angle)
  (+ pivot (* radius (cos (* pi (/ angle 180))))))

(: wiper-y (Number Number -> Number))
;; Finds the y coordinate along a blade from its distance and angle.
(define (wiper-y radius angle)
  (- wiper-pivot-y (* radius (sin (* pi (/ angle 180))))))

(: in-wiper-sweep? (Number Number Number Integer -> Boolean))
;; Tests whether the blade crossed a point between the previous and current ticks.
(define (in-wiper-sweep? x y pivot frame)
  (local [(define dx (- x pivot))
          (define dy (- wiper-pivot-y y))
          (define distance (sqrt (+ (sqr dx) (sqr dy))))
          (define angle (* (/ 180 pi) (acos (/ dx (max 1 distance)))))
          (define previous (wiper-angle (modulo (sub1 frame) wiper-period)))
          (define current (wiper-angle frame))]
    (and (>= dy 0) (> distance 100) (< distance (+ wiper-length 5))
         (>= angle (- (min previous current) 3))
         (<= angle (+ (max previous current) 3)))))

(: wiped-point? (Number Number Integer -> Boolean))
;; Checks whether either blade crossed the point during this tick.
(define (wiped-point? x y frame)
  (or (in-wiper-sweep? x y wiper-left-x frame)
      (in-wiper-sweep? x y wiper-right-x frame)))

(: clear-trail (GlassBead Integer -> GlassBead))
;; Erases the trail if a blade crossed any of its points during this tick.
(define (clear-trail bead frame)
  (make-glass-bead
   (glass-bead-x bead) (glass-bead-y bead) (glass-bead-size bead)
   (glass-bead-age bead) (glass-bead-life bead) (glass-bead-hold bead)
   (if (ormap (lambda (point)
                 (wiped-point? (posn-x point) (posn-y point) frame))
               (glass-bead-trail bead))
       empty
       (glass-bead-trail bead))
   (glass-bead-phase bead)))

(: wipe-beads ((ListOf GlassBead) Integer -> (ListOf GlassBead)))
;; Removes swept droplets and clears swept trails on the surviving droplets.
(define (wipe-beads beads frame)
  (map (lambda (bead) (clear-trail bead frame))
       (filter (lambda (bead)
                 (not (wiped-point? (glass-bead-x bead)
                                    (glass-bead-y bead) frame)))
               beads)))

(: draw-one-wiper (Number Number Image -> Image))
;; Draws a wiper arm and blade at the given pivot and angle in degrees.
(define (draw-one-wiper pivot angle scene)
  (scene+line
   (scene+line
    (scene+line scene pivot wiper-pivot-y
                (wiper-x pivot 185 angle) (wiper-y 185 angle)
                (make-pen (make-color 22 30 35 220) 4 "solid" "round" "round"))
    pivot (- wiper-pivot-y 1)
    (wiper-x pivot 185 angle) (- (wiper-y 185 angle) 1)
    (make-pen (make-color 127 142 149 190) 1 "solid" "round" "round"))
   (wiper-x pivot 115 angle) (wiper-y 115 angle)
   (wiper-x pivot wiper-length angle) (wiper-y wiper-length angle)
   (make-pen (make-color 12 20 25 245) 6 "solid" "round" "round")))

(: wipers-moving? (Windshield -> Boolean))
;; Reports whether the switch is on or the blades are finishing their sweep.
(define (wipers-moving? world)
  (or (windshield-wipers world) (> (windshield-wiper-phase world) 0)))

(: draw-wipers (Windshield Image -> Image))
;; Draws both moving blades at their current sweep angle.
(define (draw-wipers world scene)
  (if (wipers-moving? world)
      (draw-one-wiper wiper-left-x (wiper-angle (windshield-wiper-phase world))
        (draw-one-wiper wiper-right-x (wiper-angle (windshield-wiper-phase world)) scene))
      scene))



;; @ANIMATION-UPDATE
(: rain-arrivals (Windshield -> Integer))
;; Determines the number of new droplets for the current strength and tick.
(define (rain-arrivals world)
  (cond [(zero? (windshield-strength world)) 0]
        [(= (windshield-strength world) 1)
         (if (= (modulo (windshield-frame world) 3) 0) 1 0)]
        [(= (windshield-strength world) 2) 1]
        [else 3]))

(: next-rain-beads (Windshield Integer -> (ListOf GlassBead)))
;; Moves existing droplets, adds new arrivals, and sweeps the glass if needed.
(define (next-rain-beads world next-phase)
  (local [(define moved (filter bead-alive? (map advance-bead (windshield-beads world))))
          (define arrived (build-list (rain-arrivals world) new-glass-bead))
          (define beads (keep-trail (append arrived moved) rain-max-beads))]
    (if (wipers-moving? world)
        (wipe-beads beads next-phase)
        beads)))

(: windshield-tick (Windshield -> Windshield))
;; Advances the rain and wipers one tick while the windshield is running.
(define (windshield-tick world)
  (if (or (windshield-paused world) (windshield-stopped world))
      world
      (local [(define next-phase
                (if (wipers-moving? world)
                    (modulo (add1 (windshield-wiper-phase world)) wiper-period)
                    0))]
        (make-windshield (next-rain-beads world next-phase) (add1 (windshield-frame world))
                         (windshield-strength world) #false
                         (windshield-wipers world) next-phase #false))))

(: set-rain-strength (Windshield Integer -> Windshield))
;; Changes the rain strength to a value from 0 through 3.
(define (set-rain-strength world strength)
  (make-windshield (windshield-beads world) (windshield-frame world)
                   strength (windshield-paused world) (windshield-wipers world)
                   (windshield-wiper-phase world) (windshield-stopped world)))

(: toggle-wipers (Windshield -> Windshield))
;; Flips the wiper switch. The current sweep phase is kept until the blades park.
(define (toggle-wipers world)
  (make-windshield (windshield-beads world) (windshield-frame world)
                   (windshield-strength world) (windshield-paused world)
                   (not (windshield-wipers world)) (windshield-wiper-phase world)
                   (windshield-stopped world)))

(: windshield-key (Windshield KeyEvent -> Windshield))
;; Handles demo controls for pause, wipers, rain strength, reset and stop.
(define (windshield-key world key)
  (cond
    [(key=? key " ")
     (make-windshield (windshield-beads world) (windshield-frame world)
                      (windshield-strength world) (not (windshield-paused world))
                      (windshield-wipers world) (windshield-wiper-phase world)
                      (windshield-stopped world))]
    [(or (key=? key "w") (key=? key "W")) (toggle-wipers world)]
    [(or (key=? key "1") (key=? key "2") (key=? key "3"))
     (set-rain-strength world (string->number key))]
    [(or (key=? key "r") (key=? key "R"))
     (make-windshield empty 0 (windshield-strength world) #false
                      (windshield-wipers world) 0 #false)]
    [(key=? key "escape")
     (make-windshield (windshield-beads world) (windshield-frame world)
                      (windshield-strength world) (windshield-paused world)
                      (windshield-wipers world) (windshield-wiper-phase world) #true)]
    [else world]))



;; @RAIN-IN-THE-AIR
;faint, quick streaks provide depth behind the slower water on the glass.
;their positions are computed from the animation frame, not wall-clock time.
(: air-streak (Integer Integer Image -> Image))
;; Places a streak whose position depends on its index and the current frame.
(define (air-streak index frame scene)
  (local [(define x (- (modulo (+ (* index 139) (* frame (- (modulo index 7) 3))) 1080) 60))
          (define y (- (modulo (+ (* index 71) (* frame (+ 12 (modulo index 11)))) 390) 35))
          (define dx (* 0.045 (- x 480)))
          (define dy (+ 13 (modulo index 22)))]
    (scene+line scene x y (+ x dx) (+ y dy)
                (make-pen (make-color 214 232 242 38) 0.8 "solid" "round" "round"))))

(: draw-air-streaks (Integer Integer Image -> Image))
;; Draws count airborne streaks behind the windshield.
;; The nonnegative count decreases by one on each call until it reaches zero.
(define (draw-air-streaks count frame scene)
  (if (= count 0) scene
      (air-streak count frame (draw-air-streaks (sub1 count) frame scene))))



;; @WATER-RENDERING
(define trail-dark (make-color 25 55 72 23))
(define trail-light (make-color 218 239 249 32))

(: draw-water-trail ((ListOf Posn) Integer Image -> Image))
;; Draws a shaded segment between each pair of adjacent trail points.
;; Each call drops the first point and stops when fewer than two points remain.
(define (draw-water-trail points size scene)
  (cond
    [(or (empty? points) (empty? (rest points))) scene]
    [else
     (scene+line
      (scene+line
       (draw-water-trail (rest points) size scene)
       (posn-x (first points)) (posn-y (first points))
       (posn-x (second points)) (posn-y (second points))
       (make-pen trail-dark (+ 1 (* size 0.8)) "solid" "round" "round"))
      (+ (posn-x (first points)) 0.7) (posn-y (first points))
      (+ (posn-x (second points)) 0.7) (posn-y (second points))
      (make-pen trail-light (max 0.6 (* size 0.5)) "solid" "round" "round"))]))

(: draw-bead-trail (GlassBead Image -> Image))
;; Connects the droplet head to its stored trail points.
(define (draw-bead-trail bead scene)
  (if (empty? (glass-bead-trail bead)) scene
      (draw-water-trail
       (cons (make-posn (glass-bead-x bead) (glass-bead-y bead))
             (glass-bead-trail bead))
       (glass-bead-size bead) scene)))

(: draw-impact (GlassBead Image -> Image))
;; Draws an expanding splash during the first five ticks of a droplet’s life.
(define (draw-impact bead scene)
  (if (< (glass-bead-age bead) 5)
      (place-image
       (ellipse (+ 4 (* 1.6 (glass-bead-age bead)))
                (+ 2 (* 0.8 (glass-bead-age bead)))
                "outline"
                (make-pen (make-color 226 244 252
                                     (- 100 (* 18 (glass-bead-age bead))))
                          0.7 "solid" "round" "round"))
       (glass-bead-x bead) (glass-bead-y bead) scene)
      scene))

(: draw-one-bead (GlassBead Image -> Image))
;; Places the droplet and its splash at the droplet’s current position.
(define (draw-one-bead bead scene)
  (place-image (bead-sprite bead) (glass-bead-x bead) (glass-bead-y bead)
               (draw-impact bead scene)))

(: draw-windshield-water (Windshield -> Image))
;; Draws trails, droplets and blades on a transparent layer for the cockpit.
(define (draw-windshield-water world)
  (draw-wipers
   world
   (foldr draw-one-bead
          (foldr draw-bead-trail rain-empty (windshield-beads world))
          (windshield-beads world))))

(: draw-windshield (Windshield -> Image))
;; Draws the complete rain demo over an overcast sky.
(define (draw-windshield world)
  (overlay
   (draw-windshield-water world)
   (draw-air-streaks (* 22 (windshield-strength world))
                     (windshield-frame world) cloudy-day)))

(: run-windshield (Windshield -> Windshield))
;; Opens the standalone rain demo and returns its final state.
(define (run-windshield world)
  (big-bang world
    [on-tick windshield-tick rain-rate]
    [on-key windshield-key]
    [to-draw draw-windshield]
    [stop-when windshield-stopped]))

;; Use run-windshield with start-windshield to open the demo.

(provide Windshield start-windshield
         dry-windshield
         set-rain-strength
         toggle-wipers
         windshield-wipers
         windshield-wiper-phase
         windshield-tick
         windshield-key
         draw-windshield-water
         draw-air-streaks
         draw-windshield
         run-windshield
         windshield?
         windshield-stopped
         windshield-frame
         windshield-strength
         rain-rate
         rain-width
         rain-height
         cloudy-day)
