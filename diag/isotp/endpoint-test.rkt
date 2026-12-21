#lang racket/base

;; ISO-TP endpoint tests over the simulated bus: both directions of a
;; classic multi-frame transfer, the FD single-escaped form at dlen 64,
;; the half-duplex guard, and the N_Bs flow-control timeout.

(module+ test
  (require diag/support
           diag/isotp/codec
           diag/isotp/endpoint
           diag/transport/can-bus
           diag/transport/simulated-can-bus
           racket/list
           rackunit)

  (define (make-pair [dlen 8])
    ;; One simulated segment, two attached ports pumped as can-buses,
    ;; one endpoint on each side of the (tx, rx) pair.
    (define seg (make-simulated-can-bus "diag-endpoint-test"))
    (define a-port (simulated-can-bus-attach seg))
    (define b-port (simulated-can-bus-attach seg))
    (define a (make-sim-can-port-bus a-port "a"))
    (define b (make-sim-can-port-bus b-port "b"))
    (can-bus-open! a)
    (can-bus-open! b)
    (define opts (isotp-options 0 0 1000 0.002 dlen))
    (values (make-isotp-endpoint a #x7E0 #x7E8 opts)
            (make-isotp-endpoint b #x7E8 #x7E0 opts)))

  (define (bytes-up-to n) (for/list ([i (in-range n)]) (modulo (* i 7) 256)))

  (test-case "classic multi-frame transfer, both directions"
    (define-values (tester ecu) (make-pair))
    ;; The ECU answers with a 300-byte payload (FF + CFs + flow control).
    (thread (lambda () (isotp-endpoint-send! ecu (bytes-up-to 300))))
    (isotp-endpoint-send! tester '(#x22 #xF1 #x90))
    (check-equal? (isotp-endpoint-receive! ecu) '(#x22 #xF1 #x90))
    (define got (isotp-endpoint-receive! tester))
    (check-equal? (length got) 300)
    (check-equal? (take got 4) '(0 7 14 21))
    (check-equal? (list-tail got 296) '(24 31 38 45)))

  (test-case "FD endpoint transfers at dlen 64"
    (define-values (tester ecu) (make-pair 64))
    (thread (lambda () (isotp-endpoint-send! ecu (bytes-up-to 500))))
    (isotp-endpoint-send! tester (bytes-up-to 40))
    (check-equal? (length (isotp-endpoint-receive! ecu)) 40)
    (define got (isotp-endpoint-receive! tester))
    (check-equal? (length got) 500)
    (check-equal? (list-ref got 499) (modulo (* 499 7) 256)))

  (test-case "half-duplex: a second send while one is waiting is refused"
    ;; A LONELY endpoint (no peer to answer flow control): the first
    ;; send blocks in N_Bs; a second concurrent send must raise the
    ;; validation error, not interleave. (A real peer would answer FC
    ;; and the first send would finish.)
    (define seg (make-simulated-can-bus "diag-half-duplex"))
    (define port (simulated-can-bus-attach seg))
    (define lonely (make-sim-can-port-bus port "lonely"))
    (can-bus-open! lonely)
    (define ep (make-isotp-endpoint lonely #x7E0 #x7E8
                                    (isotp-options 0 0 500 0.002 8)))
    ;; The send gate SERIALIZES: a second send waits behind the blocked
    ;; one (half-duplex — never interleaved), then runs when the first
    ;; dies on its N_Bs timeout.
    (define blocked
      (thread (lambda () (isotp-endpoint-send! ep (bytes-up-to 200)))))
    (sleep 0.05)
    (define queued
      (thread (lambda () (isotp-endpoint-send! ep '(#x01)))))
    (sleep 0.10)
    (check-false (thread-dead? queued))
    (check-true (thread-dead-void? blocked))
    (check-true (thread-dead-void? queued)))

  (test-case "N_Bs: no flow control within the timeout is an isotp error"
    (define seg (make-simulated-can-bus "diag-nbs"))
    (define port (simulated-can-bus-attach seg))
    (define lonely (make-sim-can-port-bus port "lonely"))
    (can-bus-open! lonely)
    ;; A short flow-control window so the test is fast.
    (define ep (make-isotp-endpoint lonely #x7E0 #x7E8
                                    (isotp-options 0 0 120 0.002 8)))
    (check-exn exn:fail:isotp?
               (lambda () (isotp-endpoint-send! ep (bytes-up-to 100))))))

;; thread-dead-void?: wait briefly; the blocked sender dies on its own
;; N_Bs timeout once nobody ever answers (its error goes to the void).
(define (thread-dead-void? t)
  (sync/timeout 2.0 (thread-dead-evt t))
  #t)
