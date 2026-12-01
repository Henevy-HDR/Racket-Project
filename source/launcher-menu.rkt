#reader(lib "htdp-advanced-reader.ss" "lang")((modname launcher-menu) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: launcher-menu.rkt
; Date: 30.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Draws the aircraft selection menu and animates its background.

(require sludges)
(require 2htdp/image)
(require "model.rkt")

;; A MenuOption pairs an airframe with its thumbnail in the selection grid.
(define-struct menu-option ([airframe Airframe] [silhouette Image]))

;; The order here determines both the displayed number and the launch key.
(define MENU-OPTIONS
  (list (make-menu-option B2-SPIRIT (bitmap "../resources/images/b2-spirit.png"))
        (make-menu-option BOEING-737 (bitmap "../resources/images/boeing-737-800.png"))
        (make-menu-option SPITFIRE (bitmap "../resources/images/spitfire-mk-ix.png"))
        (make-menu-option CESSNA-172 (bitmap "../resources/images/cessna-172.png"))
        (make-menu-option QUICKSILVER-MX (bitmap "../resources/images/quicksilver-mx-sprint.png"))
        (make-menu-option PIPER-CUB (bitmap "../resources/images/piper-j3-cub.png"))
        (make-menu-option SR-71 (bitmap "../resources/images/sr71-blackbird.png"))
        (make-menu-option X-2 (bitmap "../resources/images/bell-x2.png"))))

(define DESIGN-WIDTH 1280)
(define DESIGN-HEIGHT 800)
(define GRID-SCALE 17/20)
(define GRID-CENTER-X 640)
(define GRID-CENTER-Y 429)

;; Square bounds in the 1280 × 800 menu, centered between each screen edge
;; and the nearest edge of the aircraft grid, with (0, 0) at the top left.
;; Top and left edges are inclusive. Bottom and right edges are exclusive.
(define DEPARTURE-TOP-LEFT (make-posn 16 321))
(define DEPARTURE-BOTTOM-RIGHT (make-posn 233 538))
(define ARRIVAL-TOP-LEFT (make-posn 1047 321))
(define ARRIVAL-BOTTOM-RIGHT (make-posn 1264 538))

(define OPTION-WIDTH 450)
(define OPTION-HEIGHT 74)
(define OPTION-CARD
  (overlay (rectangle OPTION-WIDTH OPTION-HEIGHT "outline" (make-color 43 54 63))
           (rectangle OPTION-WIDTH OPTION-HEIGHT "solid" (make-color 15 21 27 242))))
(define KEY-BACKGROUND
  (rectangle 37 37 "solid" (make-color 34 45 54)))

(: render-option (MenuOption Integer -> Image))
;; Draws the aircraft card with its silhouette, name, and key (index plus one).
(define (render-option option index)
  (place-image/align
   (text (airframe-name (menu-option-airframe option)) 22 "white")
   165 (/ OPTION-HEIGHT 2) "left" "middle"
   (place-images
    (list (overlay (text (number->string (add1 index)) 20 "white") KEY-BACKGROUND)
          (scale 2/5 (menu-option-silhouette option)))
    (list (make-posn 42 (/ OPTION-HEIGHT 2)) (make-posn 112 (/ OPTION-HEIGHT 2)))
    OPTION-CARD)))

(: option-position (Integer -> Posn))
;; Finds the card center for a zero-based index, filling each row left to right.
(define (option-position index)
  (make-posn (+ GRID-CENTER-X (* GRID-SCALE (- (* 470 (modulo index 2)) 235)))
             (+ GRID-CENTER-Y (* GRID-SCALE (- (* 90 (quotient index 2)) 135)))))

(define TITLE
  (text/font "Racket Fly Simulator" 69 "white" "Avenir Next" 'swiss 'normal 'bold #false))
(define LOGO (bitmap "../resources/images/logo.png"))
(define TITLE-WITH-LOGO
  (beside (scale (/ 100 (image-height LOGO)) LOGO)
          (rectangle 22 1 "solid" "transparent")
          TITLE))
(define CREDITS
  (text/font "Homemade with passion by: Leonida Ilioska, Edoardo Fiorini and Lorenzo Felix" 26
             (make-color 182 197 206) #false 'roman 'italic 'normal #false))

(define MENU-FOREGROUND
  (place-images
   (append (list TITLE-WITH-LOGO CREDITS)
           (build-list (length MENU-OPTIONS)
                       (lambda (index)
                         (scale GRID-SCALE (render-option (list-ref MENU-OPTIONS index) index)))))
   (append (list (make-posn 640 111) (make-posn 640 178))
           (build-list (length MENU-OPTIONS) option-position))
   (rectangle DESIGN-WIDTH DESIGN-HEIGHT "solid" "transparent")))

(: place-route-square (Posn Posn Number Number Image -> Image))
;; Scales the design bounds, adds the horizontal offset, and rounds the position
;; and dimensions to scene pixels. The opposite corner is (x + width, y + height).
(define (place-route-square top-left bottom-right size x-offset scene)
  (local [(define x (round (+ (* size (posn-x top-left)) x-offset)))
          (define y (round (+ (/ (image-height scene) 2)
                             (* size (- (posn-y top-left) (/ DESIGN-HEIGHT 2))))))
          (define width (round (* size (- (posn-x bottom-right) (posn-x top-left)))))
          (define height (round (* size (- (posn-y bottom-right) (posn-y top-left)))))
          (define panel
            (overlay (rectangle (max 0 (- width 2)) (max 0 (- height 2))
                                "solid" (make-color 15 21 27))
                     (rectangle width height "solid" (make-color 66 83 97))))]
    (place-image/align panel x y "left" "top" scene)))

(: menu-foreground-at-size (Integer Integer Number -> Image))
;; Builds the foreground with each square centered in the space beside the grid.
(define (menu-foreground-at-size width height size)
  (local [(define extra-width (- width (* size DESIGN-WIDTH)))
          ;; Split the extra width between the two side gaps and center
          ;; each square within its expanded gap.
          (define departure-offset (/ extra-width 4))
          (define arrival-offset (- extra-width departure-offset))
          (define foreground
            (place-image (scale size MENU-FOREGROUND) (/ width 2) (/ height 2)
                         (rectangle width height "solid" "transparent")))]
    (place-route-square ARRIVAL-TOP-LEFT ARRIVAL-BOTTOM-RIGHT size arrival-offset
                        (place-route-square DEPARTURE-TOP-LEFT DEPARTURE-BOTTOM-RIGHT
                                            size departure-offset foreground))))

;; A Flyby describes one looping background pass. The sprite includes its trail.
;; ticks is the cycle duration and offset staggers the start, both in ticks.
;; lane locates the pass midpoint and climb gives its rise as fractions of screen height.
;; reverse? marks a pass that travels from right to left.
(define-struct flyby ([sprite-image Image] [ticks Integer] [offset Integer]
                     [lane Number] [climb Number] [reverse? Boolean]))

(: smoke-puff (Integer -> Image))
;; Draws a puff for a zero-based trail index. Older puffs are larger and fainter.
(define (smoke-puff age)
  (circle (+ 3.8 (* age 0.21)) "solid" (make-color 138 157 170 (- 69 (* age 3)))))

(define SMOKE-PUFF-COUNT 21)
(define SMOKE-PUFFS (build-list SMOKE-PUFF-COUNT smoke-puff))
(define SMOKE-POSITIONS
  (build-list SMOKE-PUFF-COUNT
              (lambda (age)
                (make-posn (- 162 (* age 7.5))
                           (+ 35 (* 4 (sin (/ age 6))))))))

;; Halves each color channel while preserving the silhouette's transparency.
(define (dim-color color)
  (make-color (quotient (color-red color) 2)
              (quotient (color-green color) 2)
              (quotient (color-blue color) 2)
              (color-alpha color)))

(: flyby-sprite (Image Boolean Number -> Image))
;; Combines a dimmed silhouette and its trail, then orients it for the pass.
;; The angle is in degrees and reverse? flips the sprite horizontally before rotation.
(define (flyby-sprite silhouette reverse? angle)
  (local [(define dimmed
            (color-list->bitmap (map dim-color (image->color-list silhouette))
                                (image-width silhouette) (image-height silhouette)))
          (define sprite
            (place-image (scale 11/50 dimmed) 187 35
                         (place-images SMOKE-PUFFS SMOKE-POSITIONS
                                       (rectangle 220 70 "solid" "transparent"))))]
    (rotate angle (if reverse? (flip-horizontal sprite) sprite))))

(define FLYBYS
  (list (make-flyby (flyby-sprite (menu-option-silhouette (first MENU-OPTIONS)) #false 5)
                    330 86 0.23 0.14 #false)
        (make-flyby (flyby-sprite (menu-option-silhouette (list-ref MENU-OPTIONS 6)) #true -7)
                    390 212 0.83 0.20 #true)
        (make-flyby (flyby-sprite (menu-option-silhouette (list-ref MENU-OPTIONS 2)) #false 11)
                    460 392 0.57 0.27 #false)))

(: place-flyby (Flyby Integer Number Image -> Image))
;; Places the scaled sprite on its path at the given tick. It wraps once offscreen.
(define (place-flyby pass tick size scene)
  (local [(define sprite (scale size (flyby-sprite-image pass)))
          (define margin (+ 1 (/ (image-width sprite) 2)))
          (define width (image-width scene))
          (define height (image-height scene))
          (define progress (/ (modulo (+ tick (flyby-offset pass)) (flyby-ticks pass))
                              (flyby-ticks pass)))
          (define x (- (* progress (+ width (* 2 margin))) margin))
          (define y (* height (- (flyby-lane pass) (* (- progress 1/2) (flyby-climb pass)))))]
    (place-image sprite (if (flyby-reverse? pass) (- width x) x) y scene)))

;; A Menu stores the animation tick, viewport dimensions in scene units, and
;; the scale and cached foreground image for that viewport.
(define-struct menu ([tick Integer] [width Integer] [height Integer]
                    [size Number] [foreground Image]))

(define INITIAL-MENU
  (make-menu 0 DESIGN-WIDTH DESIGN-HEIGHT 1
             (menu-foreground-at-size DESIGN-WIDTH DESIGN-HEIGHT 1)))

(: resize-menu (Menu Integer Integer -> Menu))
;; Fits the foreground to the new viewport while preserving the animation tick.
(define (resize-menu menu width height)
  (local [(define size (min (/ width DESIGN-WIDTH) (/ height DESIGN-HEIGHT)))]
    (make-menu (menu-tick menu) width height size
               (menu-foreground-at-size width height size))))

(: advance-menu (Menu -> Menu))
;; Advances the background animation by one tick.
(define (advance-menu menu)
  (make-menu (add1 (menu-tick menu)) (menu-width menu) (menu-height menu)
             (menu-size menu) (menu-foreground menu)))

(: airframe-for-key (String -> (Maybe Airframe)))
;; Looks up the aircraft for a displayed number key. Other keys yield #false.
(define (airframe-for-key key)
  (local [(define number (string->number key))]
    (if (and (= (string-length key) 1) (integer? number)
             (<= 1 number (length MENU-OPTIONS)))
        (menu-option-airframe (list-ref MENU-OPTIONS (sub1 number)))
        #false)))

(: render-menu (Menu -> Image))
;; Draws the animated flybys on black with the title, credits, and grid above them.
(define (render-menu menu)
  (local [(define width (menu-width menu))
          (define height (menu-height menu))
          (define sky
            (foldl (lambda (pass scene) (place-flyby pass (menu-tick menu) (menu-size menu) scene))
                   (rectangle width height "solid" "black")
                   FLYBYS))]
    (place-image (menu-foreground menu) (/ width 2) (/ height 2) sky)))

(check-expect (map airframe-for-key (list "1" "2" "3" "4" "5" "6" "7" "8"))
              (list B2-SPIRIT BOEING-737 SPITFIRE CESSNA-172 QUICKSILVER-MX PIPER-CUB SR-71 X-2))
(check-expect (airframe-for-key "9") #false)
(check-expect (airframe-for-key "left") #false)
(check-expect (airframe-for-key "0") #false)
(check-expect (image-width (render-menu (resize-menu INITIAL-MENU 1920 1080))) 1920)
(check-expect (image-height (render-menu (resize-menu INITIAL-MENU 1440 900))) 900)

(provide Menu menu? INITIAL-MENU menu-width menu-height
         resize-menu advance-menu airframe-for-key render-menu)
