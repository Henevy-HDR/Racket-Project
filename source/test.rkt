;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname test) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: physics-test.rkt
; Date: 12 Nov
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: advances an aircraft through physics ticks and checks
;          that its state changes as expected.

(require sludges)
(require "model.rkt")
(require "physics.rkt")

; 1. TEST CONFIGURATION

(define DT (/ 1 30))

(: test-plane (Number Number Throttle -> Aircraft))
;; Creates an aircraft with the specified pitch, roll and throttle.
(define (test-plane pitch roll throttle)
  (make-aircraft (make-Position 0 0 0)
                 1000 140 0
                 pitch roll 0 throttle))

(define START (test-plane 0 0 100))


; 2. SIMULATION FUNCTION

(: simulate (Airframe Aircraft Integer Number -> Aircraft))
;; Advances an aircraft of the given plane type by a number of ticks.
;; Assumes ticks is a non-negative integer.
;; Termination: ticks decreases by one on each call and stops at 0.
(define (simulate plane-type plane ticks dt)
  (if (= ticks 0)
      plane
      (simulate plane-type
                (step-aircraft plane-type plane dt)
                (sub1 ticks)
                dt)))


; 3. TEST SCENARIOS

; a. Engine power
(define FULL (simulate BOEING-737 START 30 DT))
(define HALF (simulate BOEING-737 (test-plane 0 0 50) 30 DT))
(define IDLE (simulate BOEING-737 (test-plane 0 0 0) 30 DT))

; b. Pitch and vertical motion
(define CLIMB (simulate BOEING-737 (test-plane 5 0 100) 30 DT))
(define DIVE (simulate BOEING-737 (test-plane -5 0 100) 30 DT))

; c. Banking
(define RIGHT (simulate BOEING-737 (test-plane 0 15 50) 30 DT))
(define LEFT (simulate BOEING-737 (test-plane 0 -15 50) 30 DT))

; d. Stall
(define SHALLOW
  (step-aircraft BOEING-737 (test-plane 5 0 100) DT))

(define STALLED
  (step-aircraft BOEING-737 (test-plane 30 0 100) DT))

; e. Free fall
(define STOPPED
  (make-aircraft (make-Position 0 0 0)
                 1000 0 0 0 45 0 0))

(define FALLING (step-aircraft BOEING-737 STOPPED DT))

; f. Heading wraparound
(define WRAP
  (simulate
   BOEING-737
   (make-aircraft (make-Position 0 0 359)
                  1000 140 359 0 45 0 50)
   30 DT))

; g. Eastward flight
(define EAST
  (simulate
   BOEING-737
   (make-aircraft (make-Position 0 0 90)
                  1000 140 90 0 0 0 100)
   30 DT))


; 4. ADVANCED PHYSICS TESTS

; a. Simulation consistency

(check-within (simulate BOEING-737 START 0 DT)
              START 0.000001)

(check-within (simulate BOEING-737 START 1 DT)
              (step-aircraft BOEING-737 START DT)
              0.000001)

(check-within (simulate BOEING-737 START 30 DT)
              (simulate BOEING-737 (simulate BOEING-737 START 10 DT) 20 DT)
              0.000001)


; b. Throttle response

(check-expect
 (> (aircraft-airspeed FULL)
    (aircraft-airspeed HALF))
 #true)

(check-expect
 (> (aircraft-airspeed HALF)
    (aircraft-airspeed IDLE))
 #true)


; c. Climbing and diving

(check-expect
 (> (aircraft-altitude CLIMB)
    (aircraft-altitude FULL))
 #true)

(check-expect
 (< (aircraft-altitude DIVE)
    (aircraft-altitude FULL))
 #true)

(check-expect
 (> (aircraft-vspeed CLIMB) 0)
 #true)

(check-expect
 (< (aircraft-vspeed DIVE) 0)
 #true)


; d. Symmetrical banking

(check-expect (> (aircraft-heading RIGHT) 0) #true)
(check-expect (> (aircraft-heading LEFT) 350) #true)

(check-within
 (+ (aircraft-heading RIGHT)
    (aircraft-heading LEFT))
 360 0.001)

(check-within
 (+ (Position-x (aircraft-position RIGHT))
    (Position-x (aircraft-position LEFT)))
 0 0.001)

(check-within
 (aircraft-altitude RIGHT)
 (aircraft-altitude LEFT)
 0.001)

(check-within
 (aircraft-airspeed RIGHT)
 (aircraft-airspeed LEFT)
 0.001)


; e. Stall behavior

(check-expect
 (> (aircraft-vspeed SHALLOW)
    (aircraft-vspeed STALLED))
 #true)


; f. Free fall from rest

(check-within
 (aircraft-vspeed FALLING)
 (- (* 9.80665 DT))
 0.001)

(check-within
 (aircraft-altitude FALLING)
 (- 1000 (* 9.80665 DT DT))
 0.001)

(check-expect (aircraft-heading FALLING) 0)


; g. Heading normalization

(check-expect
 (> (aircraft-heading WRAP) 0)
 #true)

(check-expect
 (< (aircraft-heading WRAP) 10)
 #true)


; h. Coordinate system

(check-within
 (Position-x (aircraft-position EAST))
 (Position-y (aircraft-position FULL))
 0.001)

(check-within
 (Position-y (aircraft-position EAST))
 0 0.001)


; i. Numerical timestep convergence

(define COARSE (simulate BOEING-737 START 30 (/ 1 30)))
(define FINE (simulate BOEING-737 START 60 (/ 1 60)))

(check-within
 (aircraft-airspeed COARSE)
 (aircraft-airspeed FINE)
 0.01)

(check-within
 (aircraft-altitude COARSE)
 (aircraft-altitude FINE)
 0.05)

(check-within
 (Position-y (aircraft-position COARSE))
 (Position-y (aircraft-position FINE))
 0.1)


; j. Physical invariants

(: valid-motion? (Aircraft -> Boolean))
;; Checks velocity, heading and Position consistency constraints.
(define (valid-motion? plane)
  (and (>= (aircraft-airspeed plane) 0)
       (Position? (aircraft-position plane))
       (= (Position-heading (aircraft-position plane))
          (aircraft-heading plane))
       (>= (aircraft-heading plane) 0)
       (< (aircraft-heading plane) 360)
       (<= (abs (aircraft-vspeed plane))
           (+ (aircraft-airspeed plane) 0.000001))))

(check-expect
 (andmap valid-motion?
         (list FULL HALF IDLE CLIMB DIVE
               RIGHT LEFT STALLED FALLING WRAP))
 #true)


; k. Plane types

(define PLANE-TYPES
  (list B2-SPIRIT BOEING-737 SPITFIRE CESSNA-172 QUICKSILVER-MX PIPER-CUB SR-71 X-2))

(: cruise-start (Airframe -> Aircraft))
;; Creates a level aircraft at 1000 m flying at the plane type's
;; cruise speed with half throttle.
(define (cruise-start plane-type)
  (make-aircraft (make-Position 0 0 0)
                 1000 (airframe-cruise-speed plane-type) 0
                 0 0 0 50))

(check-expect (aircraft-airspeed (cruise-start CESSNA-172))
              (airframe-cruise-speed CESSNA-172))

(: holds-level? (Airframe -> Boolean))
;; Checks that a plane type started at its cruise speed stays roughly
;; level (within 20 m and 2 m/s vertical speed) for 10 seconds.
(define (holds-level? plane-type)
  (local
    [(define after (simulate plane-type (cruise-start plane-type) 300 DT))]
    (and (< (abs (- (aircraft-altitude after) 1000)) 20)
         (< (abs (aircraft-vspeed after)) 2))))

;; Every plane type flies (does not fall) at its own cruise speed.
(check-expect (andmap holds-level? PLANE-TYPES) #true)

;; Every plane type keeps the physical invariants.
(check-expect
 (andmap valid-motion?
         (map (lambda (plane-type)
                (simulate plane-type (cruise-start plane-type) 30 DT))
              PLANE-TYPES))
 #true)

;; The Cessna at airliner speed (140 m/s) has far too much lift and climbs.
(check-expect
 (> (aircraft-vspeed (simulate CESSNA-172 START 30 DT)) 5)
 #true)

;; The SR-71 (most thrust for its weight) gains more speed than the
;; Boeing 737 at full throttle.
(check-expect
 (> (- (aircraft-airspeed (simulate SR-71 (test-plane 0 0 100) 30 DT))
       (aircraft-airspeed (test-plane 0 0 100)))
    (- (aircraft-airspeed FULL)
       (aircraft-airspeed START)))
 #true)


; 5. RESULTS

(list
 (list "Full throttle speed" (aircraft-airspeed FULL))
 (list "Idle speed" (aircraft-airspeed IDLE))
 (list "Climb altitude" (aircraft-altitude CLIMB))
 (list "Dive altitude" (aircraft-altitude DIVE))
 (list "Right heading" (aircraft-heading RIGHT))
 (list "Left heading" (aircraft-heading LEFT))
 (list "Stalled vertical speed" (aircraft-vspeed STALLED)))
