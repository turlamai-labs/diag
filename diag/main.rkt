#lang racket/base

;; Collection entry: the whole diagnostic surface in one require —
;; (require diag). Submodule paths (diag/isotp/codec, diag/uds/protocol,
;; diag/support) stay available for fine-grained use.

(require "support.rkt"
         "isotp/codec.rkt"
         "isotp/endpoint.rkt"
         "transport/can-bus.rkt"
         "transport/simulated-can-bus.rkt"
         "uds/protocol.rkt")

(provide (all-from-out "support.rkt")
         (all-from-out "isotp/codec.rkt")
         (all-from-out "isotp/endpoint.rkt")
         (all-from-out "transport/can-bus.rkt")
         (all-from-out "transport/simulated-can-bus.rkt")
         (all-from-out "uds/protocol.rkt"))
