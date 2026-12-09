#lang htdp/asl

; Filename: completion-audio.rkt
; Date: 07.12.2026
; Author: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Starts asynchronous playback of the successful-landing music.

(require sludges)
(require racket/gui/base)
(require racket/runtime-path)

(define-runtime-path WIN-MUSIC "../resources/audio/win.mp3")

(: play-completion-sound (-> Boolean))
;; Starts the music and reports whether playback started.
;; Effect: starts external audio playback; no project state variable is changed.
(define (play-completion-sound)
  (play-sound WIN-MUSIC #true))

(provide play-completion-sound)
