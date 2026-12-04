;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-intermediate-lambda-reader.ss" "lang")((modname windshield_rain) (read-case-sensitive #t) (teachpacks ()) (htdp-settings #(#t constructor repeating-decimal #f #t none #f () #f)))
;; the first three lines of this file were inserted by drracket. they record metadata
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
(define-struct glass-bead [x y size age life hold trail phase])

;strength: 0 for dry, 1 through 3 for rain.
;wipers is the switch setting; wiper-phase tracks a sweep until the blades park.
(define-struct windshield [beads frame strength paused wipers wiper-phase stopped])

(define dry-windshield (make-windshield empty 0 0 #false #false 0 #false))

;distance and boundaries use the positions of the cockpit graphics
;the opaque foreground supplies the exact final mask
;these approximate bounds avoid spawning invisible droplets behind the dashboard and poles
(define (rain-panel-top x)
  (- 440 (* 250 (sqrt (max 0 (- 1 (sqr (/ (- x 480) 600))))))))

(define (rain-roof-bottom x)
  (+ -200 (* 250 (sqrt (max 0 (- 1 (sqr (/ (- x 480) 600))))))))

(define (on-glass? x y)
  (and (> x 20) (< x 940)
       (> y (+ 5 (rain-roof-bottom x)))
       (> y 5) (< y (- (rain-panel-top x) 7))
       (> x (+ 140 (* -0.364 y)))
       (< x (+ 820 (* 0.364 y)))
       (or (< x 461) (> x 499))))

;small droplets are common; large running beads are less common.
(define (rain-size n)
  (cond [(< n 48) 0] [(< n 78) 1] [(< n 94) 2] [else 3]))

(define (new-bead-at x y)
  (local [(define size (rain-size (random 100)))]
    (make-glass-bead x y size 0 (+ 100 (random 160))
                     (+ 12 (* 16 (- 3 size)) (random 30))
                     empty (random 360))))

(define (new-glass-bead ignored)
  (local [(define x (+ 25 (random 910)))
          (define y (+ 8 (random 272)))]
    (if (on-glass? x y)
        (new-bead-at x y)
        (new-glass-bead ignored))))

;seed a little water before the first frame, so the glass starts damp.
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
(define (bead-radius size)
  (list-ref (list 1.1 1.8 2.8 4.0) size))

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
(define (bead-slip bead)
  (min 1 (max 0 (/ (- (glass-bead-age bead) (glass-bead-hold bead)) 25))))

(define (bead-dx bead)
  (* (bead-slip bead)
     (+ (* (/ (- (glass-bead-x bead) 480) 220)
           (+ 0.35 (* 0.3 (glass-bead-size bead))))
        (* 0.18 (sin (/ (+ (glass-bead-age bead)
                           (glass-bead-phase bead)) 12))))))

(define (bead-dy bead)
  (* (bead-slip bead) (+ 0.55 (* 0.75 (glass-bead-size bead)))))

(define (keep-trail points amount)
  (cond [(or (empty? points) (= amount 0)) empty]
        [else (cons (first points) (keep-trail (rest points) (sub1 amount)))]))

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

(define (wiper-angle frame)
  (local [(define phase (modulo frame wiper-period))]
    (* 150 (/ (min phase (- wiper-period phase)) (/ wiper-period 2)))))

(define (wiper-x pivot radius angle)
  (+ pivot (* radius (cos (* pi (/ angle 180))))))

(define (wiper-y radius angle)
  (- wiper-pivot-y (* radius (sin (* pi (/ angle 180))))))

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

(define (wiped-point? x y frame)
  (or (in-wiper-sweep? x y wiper-left-x frame)
      (in-wiper-sweep? x y wiper-right-x frame)))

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

(define (wipe-beads beads frame)
  (map (lambda (bead) (clear-trail bead frame))
       (filter (lambda (bead)
                 (not (wiped-point? (glass-bead-x bead)
                                    (glass-bead-y bead) frame)))
               beads)))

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

(define (wipers-moving? world)
  (or (windshield-wipers world) (> (windshield-wiper-phase world) 0)))

(define (draw-wipers world scene)
  (if (wipers-moving? world)
      (draw-one-wiper wiper-left-x (wiper-angle (windshield-wiper-phase world))
        (draw-one-wiper wiper-right-x (wiper-angle (windshield-wiper-phase world)) scene))
      scene))



;; @ANIMATION-UPDATE
(define (rain-arrivals world)
  (cond [(zero? (windshield-strength world)) 0]
        [(= (windshield-strength world) 1)
         (if (= (modulo (windshield-frame world) 3) 0) 1 0)]
        [(= (windshield-strength world) 2) 1]
        [else 3]))

(define (next-rain-beads world next-phase)
  (local [(define moved (filter bead-alive? (map advance-bead (windshield-beads world))))
          (define arrived (build-list (rain-arrivals world) new-glass-bead))
          (define beads (keep-trail (append arrived moved) rain-max-beads))]
    (if (wipers-moving? world)
        (wipe-beads beads next-phase)
        beads)))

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

(define (set-rain-strength world strength)
  (make-windshield (windshield-beads world) (windshield-frame world)
                   strength (windshield-paused world) (windshield-wipers world)
                   (windshield-wiper-phase world) (windshield-stopped world)))

(define (toggle-wipers world)
  (make-windshield (windshield-beads world) (windshield-frame world)
                   (windshield-strength world) (windshield-paused world)
                   (not (windshield-wipers world)) (windshield-wiper-phase world)
                   (windshield-stopped world)))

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
(define (air-streak index frame scene)
  (local [(define x (- (modulo (+ (* index 139) (* frame (- (modulo index 7) 3))) 1080) 60))
          (define y (- (modulo (+ (* index 71) (* frame (+ 12 (modulo index 11)))) 390) 35))
          (define dx (* 0.045 (- x 480)))
          (define dy (+ 13 (modulo index 22)))]
    (scene+line scene x y (+ x dx) (+ y dy)
                (make-pen (make-color 214 232 242 38) 0.8 "solid" "round" "round"))))

(define (draw-air-streaks count frame scene)
  (if (= count 0) scene
      (air-streak count frame (draw-air-streaks (sub1 count) frame scene))))



;; @WATER-RENDERING
(define trail-dark (make-color 25 55 72 23))
(define trail-light (make-color 218 239 249 32))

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

(define (draw-bead-trail bead scene)
  (if (empty? (glass-bead-trail bead)) scene
      (draw-water-trail
       (cons (make-posn (glass-bead-x bead) (glass-bead-y bead))
             (glass-bead-trail bead))
       (glass-bead-size bead) scene)))

;a tiny short-lived expanding splash marks the moment a drop hits the glass.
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

(define (draw-one-bead bead scene)
  (place-image (bead-sprite bead) (glass-bead-x bead) (glass-bead-y bead)
               (draw-impact bead scene)))

;use this transparent layer when combining the rain with another world.
(define (draw-windshield-water world)
  (draw-wipers
   world
   (foldr draw-one-bead
          (foldr draw-bead-trail rain-empty (windshield-beads world))
          (windshield-beads world))))

(define (draw-windshield world)
  (overlay
   (draw-windshield-water world)
   (draw-air-streaks (* 22 (windshield-strength world))
                     (windshield-frame world) cloudy-day)))

(define (run-windshield world)
  (big-bang world
    [on-tick windshield-tick rain-rate]
    [on-key windshield-key]
    [to-draw draw-windshield]
    [stop-when windshield-stopped]))



;; @CHECK-EXPECTS
(check-expect (windshield-frame (windshield-tick (make-windshield empty 7 2 #true #false 0 #false))) 7)
(check-expect (windshield-wipers (windshield-key start-windshield "w")) #true)
(check-expect (windshield-strength (windshield-key start-windshield "3")) 3)
(check-expect (windshield-beads (windshield-key start-windshield "r")) empty)
(check-expect (windshield-stopped (windshield-key start-windshield "escape")) #true)
(check-expect (windshield-key start-windshield "x") start-windshield)
(check-expect (on-glass? 480 100) #false)
(check-expect (on-glass? 300 100) #true)
(check-expect (wiper-angle 0) 0)
(check-expect (wiper-angle 45) 150)
(check-expect (wiper-angle 90) 0)

(define bead-in-sweep (make-glass-bead 250 120 1 0 100 30 empty 0))
(define bead-outside-sweep (make-glass-bead 330 120 1 0 100 30 empty 0))
(check-expect (wipe-beads (list bead-in-sweep bead-outside-sweep) 27)
              (list bead-outside-sweep))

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
