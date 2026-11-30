#reader(lib "htdp-advanced-reader.ss" "lang")((modname crash) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: crash.rkt
; Date: 30.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Animates the cockpit impact and displays the game-over screen.

(require sludges)
(require 2htdp/image)
(require "model.rkt")

;; A Crash stores the aircraft at ground contact, the frozen cockpit image
;; at the window's size, the start time in milliseconds, and the last frame.
(define-struct crash ([aircraft Aircraft] [cockpit Image] [started-at Integer] [tick Integer]))

;; The simulator runs at 30 ticks per second. Kaboom has about 1.3 seconds
;; of silence at the start and its audible tail ends around tick 120.
(define FLAMES-START 38)
(define FADE-START 92)
(define FADE-END 120)
(define GAME-OVER-TICK 135)
(define GAME-OVER-TITLE (text "GAME OVER" 76 (make-color 255 227 209)))

;; A Burst stores its starting tick, center as a fraction of the viewport,
;; and maximum radius in the 960-by-540 cockpit layout.
(define-struct burst ([start Integer] [x Number] [y Number] [size Number]))

(define BURSTS
  (list (make-burst 40 0.50 0.62 126)
        (make-burst 44 0.29 0.68 83)
        (make-burst 48 0.73 0.58 106)
        (make-burst 52 0.41 0.42 79)
        (make-burst 57 0.83 0.77 121)
        (make-burst 62 0.16 0.54 98)
        (make-burst 67 0.61 0.69 133)
        (make-burst 72 0.34 0.83 113)
        (make-burst 77 0.69 0.36 88)
        (make-burst 82 0.20 0.74 126)
        (make-burst 88 0.54 0.48 139)
        (make-burst 94 0.77 0.69 104)))
(define BURST-TICKS 25)
(define SPARK-ANGLES (list 12 56 112 167 219 269 321))
(define FLAME-COUNT 11)

(: advance-crash (Crash Integer -> Crash))
;; Chooses the animation frame from elapsed time so the audio stays in sync
;; if drawing runs slower than 30 frames per second.
(define (advance-crash crash now)
  (local [(define elapsed (- now (crash-started-at crash)))
          (define tick (min GAME-OVER-TICK (quotient (* 30 elapsed) 1000)))]
    (if (> tick (crash-tick crash))
        (make-crash (crash-aircraft crash) (crash-cockpit crash)
                    (crash-started-at crash) tick)
        crash)))

(: fireball (Number Number -> Image))
;; Draws an expanding fireball with sparks, a fading glow, and a hot core.
(define (fireball maximum-radius progress)
  (local [(define radius (* maximum-radius (+ 0.30 (* 0.70 progress))))
          (define strength (- 1 progress))
          (define halo (circle radius "solid" (make-color 238 67 13 (round (* 110 strength)))))
          (define lobe (circle (* radius 0.46) "solid"
                               (make-color 254 112 24 (round (* 210 strength)))))
          (define core (circle (* radius 0.33) "solid"
                               (make-color 255 218 95 (round (* 255 strength)))))
          (define spark (ellipse (* radius 0.20) (* radius 0.045) "solid"
                                 (make-color 255 206 89 (round (* 250 strength)))))
          (define spark-distance (* radius (+ 0.66 (* 0.23 progress))))
          (define spark-positions
            (map (lambda (angle)
                   (local [(define radians (* angle (/ pi 180)))]
                     (make-posn (+ radius (* spark-distance (cos radians)))
                                (- radius (* spark-distance (sin radians))))))
                 SPARK-ANGLES))]
    (place-images
     (append (map (lambda (angle) (rotate angle spark)) SPARK-ANGLES)
             (list core lobe lobe lobe))
     (append spark-positions
             (list (make-posn radius radius)
                   (make-posn (* radius 0.72) (* radius 0.84))
                   (make-posn (* radius 1.24) (* radius 0.78))
                   (make-posn (* radius 1.01) (* radius 1.24))))
     halo)))

(: paint-burst (Burst Integer Number Image -> Image))
;; Places the fireball during the ticks when this burst is visible.
(define (paint-burst burst tick scale-factor scene)
  (local [(define age (- tick (burst-start burst)))]
    (if (<= 0 age (sub1 BURST-TICKS))
        (place-image (fireball (* scale-factor (burst-size burst)) (/ age BURST-TICKS))
                     (* (burst-x burst) (image-width scene))
                     (* (burst-y burst) (image-height scene))
                     scene)
        scene)))

(: flame-shape (Number Number Number -> (ListOf Posn)))
;; Traces a flame tongue with an off-center tip.
(define (flame-shape width height lean)
  (list (make-posn 0 height)
        (make-posn (* width 0.14) (* height 0.48))
        (make-posn (* width 0.35) (* height 0.70))
        (make-posn (* width lean) 0)
        (make-posn (* width 0.71) (* height 0.50))
        (make-posn (* width 0.83) (* height 0.70))
        (make-posn width height)))

(: flame (Integer Integer Number Number -> Image))
;; Draws a layered flame. Adjacent tongues flicker out of phase.
(define (flame index tick width height)
  (local [(define phase (+ (* index 2.3) (* tick 0.53)))
          (define lean (+ 0.49 (* 0.13 (sin phase))))
          (define rise (min 1 (/ (- tick FLAMES-START) 9)))
          (define tall (* height rise (+ 0.14 (* 0.055 (sin phase)))))
          (define outer (polygon (flame-shape width tall lean)
                                 "solid" (make-color 211 47 11 220)))
          (define middle (polygon (flame-shape (* width 0.70) (* tall 0.77) lean)
                                  "solid" (make-color 246 110 12 230)))
          (define core (polygon (flame-shape (* width 0.40) (* tall 0.55) lean)
                                "solid" (make-color 255 202 63 245)))]
    (overlay/align "middle" "bottom" core middle outer)))

(: paint-flames (Integer Image -> Image))
;; Layers the fire along the lower edge once the explosions begin.
(define (paint-flames tick scene)
  (if (<= tick FLAMES-START)
      scene
      (local [(define spacing (/ (image-width scene) FLAME-COUNT))
              (define height (image-height scene))]
        (place-images/align
         (build-list FLAME-COUNT
                     (lambda (i) (flame i tick (* spacing 1.52) height)))
         (build-list FLAME-COUNT
                     (lambda (i) (make-posn (* (+ i 1/2) spacing) height)))
         "middle" "bottom" scene))))

(: draw-crash (Crash -> Image))
;; Jolts the frozen cockpit, draws the explosions and flames, then fades to black.
(define (draw-crash crash)
  (local [(define cockpit (crash-cockpit crash))
          (define tick (crash-tick crash))
          (define width (image-width cockpit))
          (define height (image-height cockpit))
          (define size (min (/ width 960) (/ height 540)))
          (define x-center (/ width 2))
          (define y-center (/ height 2))
          (define black (rectangle width height "solid" "black"))]
    (if (>= tick FADE-END)
        (local [(define title-alpha
                  (round (* 255 (/ (- GAME-OVER-TICK tick) (- GAME-OVER-TICK FADE-END)))))]
          (overlay (rectangle width height "solid" (make-color 0 0 0 title-alpha))
                   (place-image (scale size GAME-OVER-TITLE) x-center y-center black)))
        (local [(define shake (* size 22 (max 0 (- 1 (/ tick 20)))))
                (define wobble (sin (* tick 1.8)))
                (define shifted (place-image cockpit
                                             (+ x-center (* shake wobble))
                                             (+ y-center (* shake 0.65 (cos (* tick 1.1))))
                                             black))
                (define flash (round (* 105 (max 0 (- 1 (/ tick 6))))))
                (define lit (overlay (rectangle width height "solid" (make-color 236 112 22 flash))
                                     shifted))
                (define blasts (foldl (lambda (burst scene) (paint-burst burst tick size scene))
                                      lit BURSTS))
                (define dark (round (* 255 (max 0 (/ (- tick FADE-START) (- FADE-END FADE-START))))))]
          (overlay (rectangle width height "solid" (make-color 0 0 0 dark))
                   (paint-flames tick blasts))))))

(define CRASH-EXAMPLE (make-crash AIRCRAFT-LEVEL (rectangle 320 180 "solid" "gray") 1000 0))
(define GAME-OVER-EXAMPLE
  (make-crash (crash-aircraft CRASH-EXAMPLE) (crash-cockpit CRASH-EXAMPLE)
              (crash-started-at CRASH-EXAMPLE) GAME-OVER-TICK))

(check-expect (crash-tick (advance-crash CRASH-EXAMPLE 2400)) 42)
(check-expect (advance-crash CRASH-EXAMPLE 5500) GAME-OVER-EXAMPLE)
(check-expect (advance-crash GAME-OVER-EXAMPLE 7000) GAME-OVER-EXAMPLE)
(check-expect (image-width (draw-crash CRASH-EXAMPLE)) 320)
(check-expect (image-height (draw-crash GAME-OVER-EXAMPLE)) 180)

(provide Crash make-crash crash? crash-aircraft advance-crash draw-crash)
