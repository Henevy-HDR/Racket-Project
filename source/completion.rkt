#lang htdp/asl

; Filename: completion.rkt
; Date: 07.12.2026
; Author: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Celebrates a successful touchdown with fireworks over the cockpit.

(require sludges)
(require 2htdp/image)
(require 2htdp/universe)
(require "model.rkt")
(require "completion-audio.rkt")

;; A Completion stores the aircraft at touchdown, the frozen cockpit image,
;; the start time in milliseconds, and the most recently drawn tick.
(define-struct completion
  ([aircraft Aircraft] [cockpit Image] [started-at Integer] [tick Integer]))

(define COMPLETION-RATE 30)
;; win.mp3 lasts just under 12 seconds.
(define COMPLETION-END (* 12 COMPLETION-RATE))
(define ROCKET-TICKS 14)
(define SPARK-TICKS 42)
(define SPARK-COUNT 20)

;; The centre is given as viewport fractions. Radius uses the 960 x 540 layout.
(define-struct firework
  ([start Integer] [x Number] [y Number] [radius Number]
   [hue (predicate color?)] [phase Number]))

(define GOLD (make-color 255 193 69))
;; A named firework example; FIREWORKS below is the actual animation schedule.
(define EXAMPLE-FIREWORK (make-firework 18 0.50 0.23 130 GOLD 0))
(define CORAL (make-color 255 102 115))
(define ICE (make-color 99 211 255))
(define MINT (make-color 116 241 175))
(define VIOLET (make-color 199 149 255))
(define FIREWORKS
  (list (make-firework 18 0.50 0.23 130 GOLD 0)
        (make-firework 39 0.25 0.37 91 ICE 0.2)
        (make-firework 58 0.75 0.31 110 CORAL 0.4)
        (make-firework 87 0.40 0.42 93 MINT 0.1)
        (make-firework 105 0.65 0.22 105 VIOLET 0.5)
        (make-firework 135 0.20 0.24 105 GOLD 0.3)
        (make-firework 155 0.80 0.37 109 ICE 0)
        (make-firework 183 0.49 0.29 138 CORAL 0.25)
        (make-firework 211 0.29 0.42 106 VIOLET 0.1)
        (make-firework 232 0.70 0.27 125 MINT 0.35)
        (make-firework 258 0.52 0.20 130 ICE 0.18)
        (make-firework 278 0.22 0.32 113 CORAL 0.30)
        (make-firework 292 0.78 0.29 119 VIOLET 0.45)
        (make-firework 310 0.48 0.34 145 GOLD 0.12)))

(: start-completion (Aircraft Image -> Completion))
;; Creates the initial celebration scene and starts the landing music.
;; Effect: starts asynchronous audio playback; no project state variable is mutated.
;; Call once on the transition from airborne flight to a successful touchdown.
(define (start-completion landed-aircraft cockpit)
  (local [(define started-at (current-milliseconds))]
    (begin
      (play-completion-sound)
      (make-completion landed-aircraft cockpit started-at 0))))

(: advance-completion (Completion Integer -> Completion))
;; Uses elapsed time so a slow frame does not drag the fireworks behind the music.
(define (advance-completion scene now)
  (local [(define elapsed (- now (completion-started-at scene)))
          (define tick (min COMPLETION-END (quotient (* COMPLETION-RATE elapsed) 1000)))]
    (if (> tick (completion-tick scene))
        (make-completion (completion-aircraft scene) (completion-cockpit scene)
                         (completion-started-at scene) tick)
        scene)))

(: completion-done? (Completion -> Boolean))
;; Reports whether the celebration has reached its final tick.
(define (completion-done? scene)
  (>= (completion-tick scene) COMPLETION-END))

;; Reuse the burst colour with an opacity based on rocket or spark age.
(: fade ((predicate color?) Number -> (predicate color?)))
;; Returns hue with the supplied opacity fraction between 0 and 1.
(define (fade hue opacity)
  (make-color (color-red hue) (color-green hue) (color-blue hue) (round (* 255 opacity))))

(: draw-rocket (Number Number Integer Number (predicate color?) Image -> Image))
;; Draws the ascending rocket and its trail at the specified animation age.
(define (draw-rocket x y age scale-factor hue scene)
  (local [(define remaining (/ (- age) ROCKET-TICKS))
          (define head-y (+ y (* 180 scale-factor (sqr remaining))))
          (define trail (make-pen (fade hue 0.60) (min 255 (* 2 scale-factor))
                                  "solid" "round" "round"))]
    (place-image (circle (* 3 scale-factor) "solid" (fade hue 1))
                 x head-y
                 (scene+line scene x head-y x (+ head-y (* 24 scale-factor)) trail))))

(: draw-spark (Integer Number Number Number Number Number Number (predicate color?) Image -> Image))
;; Draws one fading spark and its trail on the scene.
(define (draw-spark index x y progress radius scale-factor phase hue scene)
  (local [(define angle (+ phase (* (/ (* 2 pi) SPARK-COUNT) index)))
          (define speed (if (even? index) 1 0.62))
          (define distance (* radius speed (- 1 (sqr (- 1 progress)))))
          (define tail-distance (max 0 (- distance (* 13 scale-factor))))
          (define fall (* 44 scale-factor (sqr progress)))
          (define head-x (+ x (* distance (cos angle))))
          (define head-y (+ y (* distance (sin angle)) fall))
          (define opacity (- 1 progress))
          (define trail (make-pen (fade hue (* 0.55 opacity)) (min 255 (* 2 scale-factor))
                                  "solid" "round" "round"))]
    (place-image (circle (* scale-factor (+ 0.7 (* 2 opacity))) "solid" (fade hue opacity))
                 head-x head-y
                 (scene+line scene
                             (+ x (* tail-distance (cos angle)))
                             (+ y (* tail-distance (sin angle)) fall)
                             head-x head-y trail))))

(: draw-firework (Firework Integer Number Image -> Image))
;; Draws a rocket, an expanding burst, or the unchanged scene according to its age.
(define (draw-firework burst tick scale-factor scene)
  (local [(define age (- tick (firework-start burst)))
          (define x (* (firework-x burst) (image-width scene)))
          (define y (* (firework-y burst) (image-height scene)))
          (define hue (firework-hue burst))]
    (cond
      [(<= (- ROCKET-TICKS) age -1)
       (draw-rocket x y age scale-factor hue scene)]
      [(<= 0 age (sub1 SPARK-TICKS))
       (local [(define progress (/ age SPARK-TICKS))
               (define radius (* scale-factor (firework-radius burst)))]
         (foldl (lambda (index image)
                  (draw-spark index x y progress radius scale-factor
                              (firework-phase burst) hue image))
                scene (build-list SPARK-COUNT (lambda (index) index))))]
      [else scene])))

(define LANDING-BANNER
  (overlay (text "LANDING COMPLETE" 35 (make-color 255 233 180))
           (rectangle 408 64 "solid" (make-color 13 21 31 230))))

(: draw-completion (Completion -> Image))
;; Keeps the cockpit canvas at its original size and draws the celebration over it.
(define (draw-completion scene)
  (local [(define cockpit (completion-cockpit scene))
          (define width (image-width cockpit))
          (define height (image-height cockpit))
          (define size (min (/ width 960) (/ height 540)))
          (define background
            (overlay (rectangle width height "solid" (make-color 10 18 34 128)) cockpit))
          (define fireworks
            (foldl (lambda (burst image)
                     (draw-firework burst (completion-tick scene) size image))
                   background FIREWORKS))]
    (place-image (scale size LANDING-BANNER) (/ width 2) (* height 0.82) fireworks)))

(: run-completion (Aircraft Image -> Completion))
;; Standalone preview. The simulator can use the start, advance, and draw functions
;; in its existing event loop when the completion scene is connected.
(define (run-completion landed-aircraft cockpit)
  (big-bang (start-completion landed-aircraft cockpit)
    (name "Landing complete")
    (on-tick (lambda (scene) (advance-completion scene (current-milliseconds)))
             (/ 1 COMPLETION-RATE))
    (to-draw draw-completion)
    (stop-when completion-done? draw-completion)
    (close-on-stop #true)))

(provide Completion make-completion completion? completion-aircraft
         start-completion advance-completion draw-completion completion-done? run-completion)
