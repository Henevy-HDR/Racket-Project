;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname model) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: model.rkt
; Date: 12 Nov
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: contains all the struct definitions and the program's 
;          logic functions.
; TODO: comments and examples for the structs 

(require sludges)

;; Local X (east) and Y (north) in metres; heading clockwise from north.
;; An aircraft's position heading agrees with its aircraft heading.
;; A Position is (make-Position Number Number Degree).
(define-struct Position
  ([x Number]
   [y Number]
   [heading Degree]))

;; Geographic longitude and latitude are signed, unlike the aircraft heading.
(define-struct degree-coordinate [(x Number) (y Number)])

(define-type Degree (number-from-<to 0 360))
;; A Degree is a Number in [0, 360), measured clockwise from north.

(define-type Throttle (integer-from-to 0 100))
;; A Throttle is an Integer in [0, 100], representing engine power percent.

;; IT IS TRHOTTLE NOT INDEXPOWER IT IS THROTTLE NOT INDEX POWER
;; memo use define-type with integer from to and enum and one of, no define yet pwease 

;; An Aircraft is
;; (make-aircraft Position Number Number Degree Number Number Number Throttle).
;; Altitude is in metres; airspeed and vertical speed are in metres/second.
;; Pitch and roll are degrees; positive values mean nose-up and right bank.
;; Airspeed is non-negative and at least the absolute vertical speed.
(define-struct aircraft [(position Position)
                         (altitude Number)
                         (airspeed Number)
                         (heading Degree)
                         (pitch Number)
                         (roll Number)
                         (vspeed Number)
                         (throttle Throttle)])

;; Examples of the structured data consumed by the cockpit drawing functions.
(define POSITION-ORIGIN (make-Position 0 0 0))
(define POSITION-EAST (make-Position 100 200 90))
(define AIRCRAFT-LEVEL
  (make-aircraft POSITION-ORIGIN 1000 140 0 0 0 0 50))
(define AIRCRAFT-CLIMBING
  (make-aircraft POSITION-EAST 1500 150 90 5 15 3 75))

;; An Airframe is
;; (make-airframe String Number Number Number Number Number Number Number Number Number).
;; It describes a type of plane: the fixed numbers that the physics engine
;; needs, which never change during a flight.
;; name: name shown in the launcher menu.
;; mass: aircraft mass in kilograms.
;; max-thrust: engine thrust at full throttle in newtons.
;; wing-area: wing reference area in m2.
;; drag-coefficient: zero-lift drag coefficient (CD0).
;; induced-drag-factor: k in CD = CD0 + k * CL2.
;; zero-aoa-lift: lift coefficient at zero angle of attack.
;; lift-slope: change in lift coefficient per radian of angle of attack.
;; critical-aoa: stall angle of attack in radians.
;; cruise-speed: airspeed in m/s at which a flight starts.
;;
;; How the values were chosen (approximate public figures, simplified model):
;; - mass, wing-area and max-thrust come from published specifications.
;;   Propeller planes get a constant thrust estimated from engine power
;;   (thrust = power * propeller efficiency / speed), since the model has
;;   no propeller.
;; - induced-drag-factor k = 1 / (pi * AR * e), where AR = span2 / wing-area
;;   is the aspect ratio and e is the span efficiency (0.75 to 0.95).
;; - lift-slope = 2 * pi * AR / (2 + sqrt(AR2 + 4)), the finite-wing lift
;;   slope: long thin wings give more lift per degree than short wide ones.
;; - zero-aoa-lift = weight / (0.5 * air density * cruise-speed2 * wing-area),
;;   so every plane holds level flight at its cruise speed with zero pitch.
;; - cruise-speed is a low-altitude speed, because the physics uses constant
;;   sea-level air density.

(define-struct airframe [(name String)
                         (mass Number)
                         (max-thrust Number)
                         (wing-area Number)
                         (drag-coefficient Number)
                         (induced-drag-factor Number)
                         (zero-aoa-lift Number)
                         (lift-slope Number)
                         (critical-aoa Number)
                         (cruise-speed Number)])

;; Examples: the plane types the player can choose in the launcher.

;; Stealth bomber, flying wing: huge wing, very low drag, 4 x 77 kN engines.
(define B2-SPIRIT
  (make-airframe "Northrop B-2 Spirit" 125634 307800 477.52 0.008 0.065
                 0.105 4.47 (/ (* 15 pi) 180) 200))

;; Airliner: long efficient wing (AR 9.4), 2 x 121 kN engines.
(define BOEING-737
  (make-airframe "Boeing 737-800" 70000 242000 124.6 0.022 0.042
                 0.46 5.09 (/ (* 15 pi) 180) 140))

;; WWII fighter: elliptical wing (best span efficiency), 1,565 hp Merlin.
(define SPITFIRE
  (make-airframe "Supermarine Spitfire Mk IX" 3400 9000 22.48 0.021 0.060
                 0.2 4.43 (/ (* 16 pi) 180) 110))

;; Light plane: four-seat trainer, 180 hp engine.
(define CESSNA-172
  (make-airframe "Cessna 172 Skyhawk" 1111 2500 16.2 0.028 0.057
                 0.305 4.82 (/ (* 16 pi) 180) 60))

;; Ultralight: open aluminium-tube frame with a fabric wing, 40 hp engine.
;; The open frame and bracing wires give it by far the highest drag.
(define QUICKSILVER-MX
  (make-airframe "Quicksilver MX Sprint" 230 900 14.9 0.070 0.064
                 0.62 4.67 (/ (* 14 pi) 180) 20))

;; Tube-and-fabric classic: welded steel-tube fuselage, 65 hp engine.
(define PIPER-CUB
  (make-airframe "Piper J-3 Cub" 550 1200 16.6 0.037 0.062
                 0.49 4.72 (/ (* 15 pi) 180) 33))

;; Something cool: Mach 3 reconnaissance jet, 2 x 151 kN afterburning J58s.
;; Its short delta wing (AR 1.7) has a low lift slope and high induced drag,
;; but it stalls late and has the most thrust for its weight.
(define SR-71
  (make-airframe "Lockheed SR-71 Blackbird" 55000 302000 167 0.020 0.23
                 0.084 2.33 (/ (* 18 pi) 180) 250))

;; Rocket research plane.
(define X-2
  (make-airframe "Bell X-2" 11300 66700 24.2 0.025 0.12
                 0.085 3.3 (/ (* 22 pi) 180) 300))    


;; Use enum for specific literal values
(define-type FlightStatus (enum "flying" "crushed"))

;; Hyphenated struct name generates the CamelCase signature `WorldState`
(define-struct world-state [(aircraft Aircraft)
                            (destination Position)
                            (status FlightStatus)])

(define-type InstrumentType
  (enum "altimeter"
        "airspeed"
        "compass"
        "horizon"
        "vertical-speed"
        "throttle"
        ))

(define-struct instrument [(type InstrumentType)
                           (position Position)
                           (size Number)]) 

; MODULE EXPORTS
(provide Aircraft Position Degree Throttle FlightStatus WorldState InstrumentType Instrument)
(provide make-Position Position? Position-x Position-y Position-heading)
(provide POSITION-ORIGIN POSITION-EAST AIRCRAFT-LEVEL AIRCRAFT-CLIMBING)
(provide make-aircraft aircraft?)
(provide aircraft-position aircraft-altitude)
(provide aircraft-airspeed aircraft-heading)
(provide aircraft-pitch aircraft-roll) 
(provide aircraft-vspeed aircraft-throttle)
(provide Airframe make-airframe airframe?)
(provide airframe-name airframe-mass airframe-max-thrust airframe-wing-area)
(provide airframe-drag-coefficient airframe-induced-drag-factor)
(provide airframe-zero-aoa-lift airframe-lift-slope)
(provide airframe-critical-aoa airframe-cruise-speed)
(provide B2-SPIRIT BOEING-737 SPITFIRE CESSNA-172)
(provide QUICKSILVER-MX PIPER-CUB SR-71 X-2)
(provide DegreeCoordinate
         make-degree-coordinate
         degree-coordinate?
         degree-coordinate-x
         degree-coordinate-y)
