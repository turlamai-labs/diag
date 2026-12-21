#lang racket/base

;; One CAN frame as the ISO-TP layer needs it, and the bus contract every
;; transport satisfies (in-process simulated here; product transports like
;; SocketCAN or vendor USB adapters implement this generic in THEIR tree —
;; the diagnostic layer never talks to OS or vendor SDKs directly).
;; Extracted from FlashPilot's proven abstraction (2026-12-21).

(require racket/contract
         racket/generic)

(require diag/isotp/codec)

(provide gen:can-bus
         can-bus?
         can-bus-name
         can-bus-open!
         can-bus-send!
         can-bus-on-frame!
         can-bus-dispose!)

;; Frames on the bus are the codec's (can-frame id extended? data) records;
;; data is a list of at most 8 bytes for classic CAN.
(define-generics can-bus
  (can-bus-name can-bus)
  (can-bus-open! can-bus)
  (can-bus-send! can-bus frame)
  (can-bus-on-frame! can-bus listener)
  (can-bus-dispose! can-bus))
