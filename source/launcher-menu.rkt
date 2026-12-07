#reader(lib "htdp-advanced-reader.ss" "lang")((modname launcher-menu) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: launcher-menu.rkt
; Date: 30.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Draws the aircraft selection menu and animates its background.

(require sludges)
(require 2htdp/image)
(require racket/promise)
(require racket/private/reqprov)
(require (only-in racket/base with-handlers exn:fail?))
(require "model.rkt")
(require "mapping.rkt")
(require "map_point_picker.rkt")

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
        (make-menu-option X-2 (bitmap "../resources/images/bell-x2.png"))
        (make-menu-option TEST-PLANE (bitmap "../resources/images/bell-x2.png"))))

(define DESIGN-WIDTH 1280)
(define DESIGN-HEIGHT 800)
(define GRID-SCALE 17/20)
(define GRID-CENTER-X 640)
(define GRID-CENTER-Y 429)

;; Square bounds in the 1280 × 800 menu, centered between each screen edge
;; and the nearest edge of the aircraft grid, with (0, 0) at the top left.
;; Top and left edges are inclusive. Bottom and right edges are exclusive.
(define DEPARTURE-TOP-LEFT (make-posn 16 321))
(define ARRIVAL-TOP-LEFT (make-posn 1047 321))
(define ROUTE-SQUARE-SIZE 217)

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

;; A RouteSquare stores the top-left corner and side length in viewport pixels.
(define-struct route-square ([x Number] [y Number] [side Number]))

(: menu-route-square (Menu Boolean -> RouteSquare))
;; Places the departure or arrival panel beside the grid and returns its bounds.
;; Drawing and mouse input use these same bounds.
(define (menu-route-square menu departure?)
  (local [(define size (menu-size menu))
          (define extra-width (- (menu-width menu) (* size DESIGN-WIDTH)))
          (define top-left (if departure? DEPARTURE-TOP-LEFT ARRIVAL-TOP-LEFT))
          (define x-offset (* extra-width (if departure? 1/4 3/4)))]
    (make-route-square (round (+ (* size (posn-x top-left)) x-offset))
                       (round (+ (/ (menu-height menu) 2)
                                 (* size (- (posn-y top-left) (/ DESIGN-HEIGHT 2)))))
                       (round (* size ROUTE-SQUARE-SIZE)))))

(: render-route-tile ((mixed Boolean Image) DegreeCoordinate PickPoints Number -> Image))
;; Scales the map and marks the selected point only when it is on this tile.
(define (render-route-tile tile selected points side)
  (if (false? tile)
      (square side "solid" (make-color 15 21 27))
      (local [(define zoom (pick-points-zoom points))
              (define view (coordinates->tile-columns (pick-points-center points) zoom))
              (define scaled (scale (/ side (image-width tile)) tile))]
        (if (equal? view (coordinates->tile-columns selected zoom))
            (local [(define pixel (get-tile-pixel-remainder selected zoom))]
              ;; Tile coordinates are in 256 pixels; scale them to the panel.
              (place-image (circle 4 "solid" "red")
                           (* side (/ (posn-x pixel) 256))
                           (* side (/ (posn-y pixel) 256)) scaled))
            scaled))))

(: place-route-square (RouteSquare (mixed Boolean Image) DegreeCoordinate PickPoints String Image -> Image))
;; Adds the label and border, then places the panel at its clickable bounds.
(define (place-route-square bounds tile selected points label scene)
  (local [(define side (route-square-side bounds))]
    (if (= side 0)
        scene
        (place-image/align
         (above (scale (/ side ROUTE-SQUARE-SIZE)
                       (above (text label 20 "white") (rectangle 1 8 "solid" "transparent")))
                (overlay (square side "outline" (make-color 66 83 97))
                         (render-route-tile tile selected points side)))
         (+ (route-square-x bounds) (/ side 2))
         (+ (route-square-y bounds) side) "center" "bottom" scene))))

(: menu-foreground-at-size (Integer Integer Number -> Image))
;; Sizes the static aircraft grid and title.
(define (menu-foreground-at-size width height size)
  (place-image (scale size MENU-FOREGROUND) (/ width 2) (/ height 2)
               (rectangle width height "solid" "transparent")))

;; A Flyby stores a sprite with its trail, cycle duration and start offset (ticks).
;; lane and climb give its midpoint and rise as fractions of screen height; reverse? flips travel.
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

(: dim-color ((predicate color?) -> (predicate color?)))
;; Halves the red, green and blue channels while preserving transparency.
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
;; Progress runs from 0 to 1 on each pass; the margin keeps the wrap offscreen.
(define (place-flyby pass tick size scene)
  (local [(define sprite (scale size (flyby-sprite-image pass)))
          (define margin (+ 1 (/ (image-width sprite) 2)))
          (define width (image-width scene))
          (define progress (/ (modulo (+ tick (flyby-offset pass)) (flyby-ticks pass))
                              (flyby-ticks pass)))
          ;; Travel from -margin to width + margin, reversing when needed.
          (define x (- (* progress (+ width (* 2 margin))) margin))
          ;; The lane is the midpoint; climb is the rise across the whole pass.
          (define y (* (image-height scene)
                       (- (flyby-lane pass) (* (- progress 1/2) (flyby-climb pass)))))]
    (place-image sprite (if (flyby-reverse? pass) (- width x) x) y scene)))

;; A Menu stores the animation tick, viewport, cached foreground and route selections.
;; Both map panels share tile-download, initially #false.
(define-struct menu ([tick Integer] [width Integer] [height Integer]
                    [size Number] [foreground Image] [points PickPoints]
                    [tile-download (mixed Boolean (predicate promise?))]))

(define INITIAL-MENU
  (make-menu 0 DESIGN-WIDTH DESIGN-HEIGHT 1
             (menu-foreground-at-size DESIGN-WIDTH DESIGN-HEIGHT 1)
             INITIAL-PICK-POINTS #false))

(: resize-menu (Menu Integer Integer -> Menu))
;; Fits the foreground to the new viewport while preserving the animation tick.
(define (resize-menu menu width height)
  (local [(define size (min (/ width DESIGN-WIDTH) (/ height DESIGN-HEIGHT)))]
    (make-menu (menu-tick menu) width height size
               (menu-foreground-at-size width height size)
               (menu-points menu) (menu-tile-download menu))))

(: download-map (PickPoints -> (predicate promise?)))
;; Fetches the selected tile in the background; failures yield #false.
(define (download-map points)
  (delay/thread
   (with-handlers ([exn:fail? (lambda (_) #false)])
     (deg_coordinates->tile (make-Position 0 0 0)
                            (pick-points-center points) (pick-points-zoom points)))))

(: with-menu-map (Menu PickPoints (mixed Boolean (predicate promise?)) -> Menu))
;; Changes only the map selections and their shared download.
(define (with-menu-map menu points download)
  (make-menu (menu-tick menu) (menu-width menu) (menu-height menu)
             (menu-size menu) (menu-foreground menu) points download))

(: advance-menu (Menu -> Menu))
;; Advances the animation and starts a download only when none exists.
(define (advance-menu menu)
  (local [(define points (menu-points menu))
          (define download (menu-tile-download menu))]
    (make-menu (add1 (menu-tick menu)) (menu-width menu) (menu-height menu)
               (menu-size menu) (menu-foreground menu) points
               (if (false? download) (download-map points) download))))

(: menu-map-tile (Menu -> (mixed Boolean Image)))
;; Returns a usable tile once the download finishes, or #false while waiting
;; or if the download failed. The draw handler never waits for a download.
(define (menu-map-tile menu)
  (local [(define download (menu-tile-download menu))]
    (if (and (promise? download) (promise-forced? download))
        (local [(define tile (force download))]
          (if (and (image? tile) (> (image-width tile) 1)) tile #false))
        #false)))

(: browse-menu-map (Menu String -> Menu))
;; Pans or zooms via the picker when the previous download has finished.
;; A view change clears the download so the next tick requests the new tile.
(define (browse-menu-map menu key)
  (local [(define points (handle-key (menu-points menu) key))
          (define download (menu-tile-download menu))]
    (if (or (equal? points (menu-points menu))
            (and (promise? download) (not (promise-forced? download))))
        menu
        (with-menu-map menu points #false))))

(: route-square-contains? (RouteSquare Number Number -> Boolean))
;; Tests a viewport point against the square, including its top and left edges.
(define (route-square-contains? bounds x y)
  (local [(define left (route-square-x bounds))
          (define top (route-square-y bounds))
          (define side (route-square-side bounds))]
    (and (<= left x) (< x (+ left side))
         (<= top y) (< y (+ top side)))))

(: select-menu-point (Menu Number Number -> Menu))
;; Converts a click on a loaded route panel to fractions across and down its tile.
;; The left panel selects departure and the right panel selects arrival.
(define (select-menu-point menu x y)
  (local [(define left (menu-route-square menu #true))
          (define right (menu-route-square menu #false))
          (define departure? (route-square-contains? left x y))
          (define bounds (if departure? left right))]
    (if (and (image? (menu-map-tile menu))
             (or departure? (route-square-contains? right x y)))
        (with-menu-map menu
                       (handle-mouse (menu-points menu) departure?
                                     (/ (- x (route-square-x bounds)) (route-square-side bounds))
                                     (/ (- y (route-square-y bounds)) (route-square-side bounds)))
                       (menu-tile-download menu))
        menu)))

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
                   FLYBYS))
          (define background (place-image (menu-foreground menu) (/ width 2) (/ height 2) sky))
          (define tile (menu-map-tile menu))
          (define points (menu-points menu))]
    (place-route-square (menu-route-square menu #false) tile (pick-points-landing points) points
                        "Arrival"
                        (place-route-square (menu-route-square menu #true) tile
                                            (pick-points-takeoff points) points
                                            "Departure" background))))

(provide Menu menu? INITIAL-MENU menu-width menu-height
         resize-menu advance-menu airframe-for-key render-menu)
(provide menu-points select-menu-point browse-menu-map)
