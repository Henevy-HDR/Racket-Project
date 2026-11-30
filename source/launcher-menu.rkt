#reader(lib "htdp-advanced-reader.ss" "lang")((modname launcher-menu) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))

(require sludges)
(require 2htdp/image)
(require "model.rkt")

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
(define OPTION-WIDTH 450)
(define OPTION-HEIGHT 74)
(define OPTION-CARD
  (overlay (rectangle OPTION-WIDTH OPTION-HEIGHT "outline" (make-color 43 54 63))
           (rectangle OPTION-WIDTH OPTION-HEIGHT "solid" (make-color 15 21 27 242))))
(define KEY-BACKGROUND
  (rectangle 37 37 "solid" (make-color 34 45 54)))

(: render-option (MenuOption Integer -> Image))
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
(define (option-position index)
  (make-posn (+ 405 (* 470 (modulo index 2)))
             (+ 294 (* 90 (quotient index 2)))))

(define TITLE
  (text/font "Racket Fly Simulator" 68 "white" "Avenir Next" 'swiss 'normal 'bold #false))
(define CREDITS
  (text/font "Leonida Ilijoska Lorenzo Felix Edoardo Fiorini" 26
             (make-color 182 197 206) #false 'roman 'italic 'normal #false))

(define MENU-FOREGROUND
  (place-images
   (append (list TITLE CREDITS)
           (build-list (length MENU-OPTIONS)
                       (lambda (index) (render-option (list-ref MENU-OPTIONS index) index))))
   (append (list (make-posn 640 111) (make-posn 640 178))
           (build-list (length MENU-OPTIONS) option-position))
   (rectangle DESIGN-WIDTH DESIGN-HEIGHT "solid" "transparent")))

;; Each flyby carries a trail drawn behind its aircraft. The whole sprite
;; leaves the viewport before the next pass starts.
(define-struct flyby ([sprite-image Image] [ticks Integer] [offset Integer]
                     [lane Number] [climb Number] [reverse? Boolean]))

(: smoke-puff (Integer -> Image))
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

;; The menu caches the scaled foreground while its backdrop animates.
(define-struct menu ([tick Integer] [width Integer] [height Integer]
                    [size Number] [foreground Image]))

(define INITIAL-MENU (make-menu 0 DESIGN-WIDTH DESIGN-HEIGHT 1 MENU-FOREGROUND))

(: resize-menu (Menu Integer Integer -> Menu))
(define (resize-menu menu width height)
  (local [(define size (min (/ width DESIGN-WIDTH) (/ height DESIGN-HEIGHT)))]
    (make-menu (menu-tick menu) width height size
               (scale size MENU-FOREGROUND))))

(: advance-menu (Menu -> Menu))
(define (advance-menu menu)
  (make-menu (add1 (menu-tick menu)) (menu-width menu) (menu-height menu)
             (menu-size menu) (menu-foreground menu)))

(: airframe-for-key (String -> (Maybe Airframe)))
(define (airframe-for-key key)
  (local [(define number (string->number key))]
    (if (and (= (string-length key) 1) (integer? number)
             (<= 1 number (length MENU-OPTIONS)))
        (menu-option-airframe (list-ref MENU-OPTIONS (sub1 number)))
        #false)))

(: render-menu (Menu -> Image))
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

(provide Menu INITIAL-MENU menu-width menu-height
         resize-menu advance-menu airframe-for-key render-menu)
