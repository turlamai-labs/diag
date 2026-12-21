#lang racket/base

;; UDS protocol tests: golden request bytes for every builder, the NRC
;; name table, the client state machine over fake transport pairs
;; (positive / negative / NRC 0x78 pending loops / P2* expiry / SID
;; mismatch), and the ReadDTCInformation response parser.

(module+ test
  (require diag/support
           diag/uds/protocol
           racket/list
           rackunit)

  ;; ---- builders: golden bytes ------------------------------------------------

  (test-case "session and tester-present builders"
    (check-equal? (uds-diagnostic-session uds-session-extended) '(#x10 #x03))
    (check-equal? (uds-diagnostic-session uds-session-programming) '(#x10 #x02))
    (check-equal? (uds-tester-present) '(#x3E #x00))
    (check-equal? (uds-tester-present #f) '(#x3E #x80)))

  (test-case "DID read/write and security access"
    (check-equal? (uds-read-did #xF190) '(#x22 #xF1 #x90))
    (check-equal? (uds-write-did #xF190 '(#xAB #xCD)) '(#x2E #xF1 #x90 #xAB #xCD))
    (check-equal? (uds-security-request-seed #x01) '(#x27 #x01))
    (check-equal? (uds-security-send-key #x02 '(#x11 #x22 #x33))
                  '(#x27 #x02 #x11 #x22 #x33)))

  (test-case "routine control and transfer builders"
    (check-equal? (uds-routine-control routine-start #xFF00 '())
                  '(#x31 #x01 #xFF #x00))
    (check-equal? (uds-transfer-data 3 '(#xDE #xAD)) '(#x36 #x03 #xDE #xAD))
    (check-equal? (uds-request-transfer-exit) '(#x37))
    (check-equal? (uds-ecu-reset) '(#x11 #x01)))

  (test-case "request download encodes address and length big-endian"
    ;; 32-bit address: compression byte 0, sizes byte #x44, then the
    ;; big-endian address and length words.
    (define req (uds-request-download #x08001234 #x001000))
    (check-equal? (take req 3) '(#x34 #x00 #x44))
    (check-equal? (list-ref req 3) #x08)
    (check-equal? (list-ref req 6) #x34)
    ;; the 32-bit length word (sizes nibble 4): 00 00 10 00
    (check-equal? (list-ref req 7) #x00)
    (check-equal? (list-ref req 8) #x00)
    (check-equal? (list-ref req 9) #x10)
    (check-equal? (list-ref req 10) #x00))

  (test-case "read/clear DTC builders"
    (check-equal? (uds-read-dtcs #xFF) '(#x19 #x02 #xFF))
    (check-equal? (uds-clear-dtcs #xFFFFFF) '(#x14 #xFF #xFF #xFF))
    (check-equal? (uds-clear-dtcs #x000123) '(#x14 #x00 #x01 #x23)))

  ;; ---- names ------------------------------------------------------------------

  (test-case "service and NRC names"
    (check-equal? (uds-service-name #x10) "DiagnosticSessionControl")
    (check-equal? (uds-service-name #x3E) "TesterPresent")
    (check-equal? (uds-service-name #x99) "0x99")
    (check-equal? (nrc-name #x78) "responsePending")
    (check-equal? (nrc-name #x33) "securityAccessDenied")
    (check-equal? (nrc-name #x55) "0x55"))

  ;; ---- client state machine over fake transports ------------------------------

  (define (fake-client responses)
    ;; receive hands out the canned responses in order, then repeats
    ;; the last one; the recorded requests come back out for assertion.
    (define sent '())
    (define queue responses)
    (cons (lambda (req cancel) (set! sent (cons req sent)) (void))
          (lambda (cancel poll) (void)
            (cond
              [(pair? queue)
               (define r (first queue))
               (set! queue (rest queue))
               r]
              [else '()]))))

  (test-case "positive response: SID|#x40 with payload"
    (define c (fake-client (list '(#x62 #xF1 #x5A #x33))))
    (define payload (uds-require-positive c (uds-read-did #xF190)))
    (check-equal? payload '(#xF1 #x5A #x33)))

  (test-case "negative response raises with the NRC attached"
    (define c (fake-client (list '(#x7F #x22 #x31))))
    (check-exn
     (lambda (e)
       (and (exn:fail:uds? e)
            (check-equal? (exn:fail:uds-nrc e) #x31)
            (regexp-match? "requestOutOfRange" (exn-message e))))
     (lambda () (uds-require-positive c (uds-read-did #xF190)))))

  (test-case "NRC 0x78 pending is waited through, then answered"
    (define c (fake-client (list '(#x7F #x22 #x78) '(#x7F #x22 #x78)
                                 '(#x62 #xF1 #x5A #x33))))
    (check-equal? (uds-require-positive c (uds-read-did #xF190))
                  '(#xF1 #x5A #x33)))

  (test-case "pending beyond P2* is a protocol error"
    ;; The peer answers 0x78 forever, slowly; a zero budget expires on
    ;; the first retry (deterministic: the receive sleeps 2 ms against
    ;; a 0 ms deadline).
    (define c (cons (lambda (req cancel) (void))
                    (lambda (cancel poll)
                      (sleep 0.002)
                      '(#x7F #x22 #x78))))
    (check-exn
     (lambda (e)
       (and (exn:fail:uds? e)
            (regexp-match? "P2" (exn-message e))))
     (lambda ()
       (uds-require-positive c (uds-read-did #xF190)
                             #:timing (uds-timing 0 0)))))

  (test-case "a response for another SID is refused"
    ;; #x50 would be the positive for DiagnosticSessionControl (#x10),
    ;; not ReadDataByIdentifier (#x22 -> #x62).
    (define c (fake-client (list '(#x50 #x03))))
    (check-exn exn:fail:uds?
               (lambda () (uds-send c (uds-read-did #xF190)))))

  (test-case "a too-short response is refused"
    ;; A bare positive SID alone is legal (ClearDTC answers exactly
    ;; that); a lone negative header is not a response at all.
    (define c (fake-client (list '(#x7F))))
    (check-exn exn:fail:uds?
               (lambda () (uds-send c (uds-diagnostic-session
                                       uds-session-extended)))))

  (test-case "a bare positive SID is a legal empty response"
    (define c (fake-client (list '(#x50))))
    (define r (uds-send c (uds-diagnostic-session uds-session-extended)))
    (check-true (uds-response-positive r))
    (check-equal? (uds-response-payload r) '()))

  (test-case "an empty request is an argument error"
    (check-exn exn:fail:contract?
               (lambda () (uds-send (fake-client '()) '()))))

  ;; ---- DTC response parser ------------------------------------------------------

  (test-case "ReadDTCInformation 0x19 0x02 response parses records"
    (define parsed (parse-dtc-response '(#x02 #x2F #x01 #x08 #x70 #x2F)))
    (check-equal? (hash-ref parsed 'availableMask) #x2F)
    (define dtcs (hash-ref parsed 'dtcs))
    (check-equal? (length dtcs) 1)
    (check-equal? (hash-ref (first dtcs) 'dtc) "0x010870")
    (check-equal? (hash-ref (first dtcs) 'status) "0x2f"))

  (test-case "multiple records and a truncated tail"
    (define parsed
      (parse-dtc-response '(#x02 #x2F
                            #x01 #x08 #x70 #x2F
                            #x02 #x00 #x10 #x24
                            #xAA #xBB)))
    (define dtcs (hash-ref parsed 'dtcs))
    (check-equal? (length dtcs) 2)
    (check-equal? (hash-ref (second dtcs) 'dtc) "0x020010")
    (check-equal? (hash-ref (second dtcs) 'status) "0x24"))

  (test-case "a payload that is not subfunction 0x02 is unsupported"
    (check-equal? (parse-dtc-response '(#x03 #x2F)) 'unsupported)))
