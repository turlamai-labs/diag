# diag — automotive diagnostics in pure Racket

**English** · [中文](README.zh-CN.md)

`diag` is the family diagnostics package: the automotive diagnostic
protocol layers shared by the family's ECU tools — the workbench and the
flasher — so both speak bytes the same way.

Currently shipped:

- **`diag/isotp`** — ISO 15765-2 (ISO-TP): the framing codec over classic
  8-byte CAN and CAN FD (single/first/consecutive/flow-control frames,
  the SF and FF escape forms, STmin encoding), and the network-layer
  **endpoint** over any `can-bus` — multi-frame transfers with flow
  control, block sizes and STmin pacing, N_Bs timeout, and a send gate
  that serializes diagnostic traffic (half-duplex, never interleaved).
- **`diag/transport`** — the bus abstraction (`gen:can-bus`) the
  diagnostic layer binds to, plus the in-process **simulated CAN
  segment** (every sent frame fans out to all ports, sender included —
  frame-accurate, so the protocol state machines run the real code path
  without hardware). Concrete OS/vendor transports (SocketCAN, PCAN)
  implement the generic in their own product trees.
- **`diag/uds`** — ISO 14229 (UDS): service and NRC name tables, request
  builders for every common service (sessions, security access, DID
  read/write, routine control, request-download/transfer-data/exit, ECU
  reset, DTC read/clear), the DTC record parser, and the client
  transaction state machine with P2/P2* timing and NRC 0x78
  (responsePending) handling.
- **`diag/support`** — the neutral support surface: exact-millisecond
  clock, hex serialization (0x prefix and interior separators accepted),
  cooperative cancellation tokens, and the `exn:diag` error hierarchy.

Everything is pure Racket: no FFI, no system dependency. The protocol
layers were extracted from FlashPilot's battle-tested implementation
(the C#-ported core that has run its simulated ECU and flash workflows
end to end); the codec is byte-identical to the original.

## Installation

```
raco pkg install https://github.com/turlamai-labs/diag.git
```

or from a checkout:

```
raco pkg install --link /path/to/diag
```

## Usage

```racket
(require diag)

;; One ISO-TP single frame on classic CAN (padded to 8 bytes)
(encode-single '(#x22 #xF1 #x90))
;; => '(#x03 #x22 #xF1 #x90 0 0 0 0)

;; A UDS request: ReadDataByIdentifier 0xF190
(uds-read-did #xF190)
;; => '(#x22 #xF1 #x90)

;; The client state machine over any transport pair of thunks
(define client (make-uds-client send-request receive-response))
(uds-require-positive client (uds-diagnostic-session uds-session-extended))
```

## Design notes

- **Byte fidelity over elegance.** The layers are ports of proven code;
  where the original had a quirk, the quirk rides along until a
  real-device test proves it wrong. A protocol library that "fixes"
  wire behavior without hardware evidence is a liability.
- **Neutral error surface.** The protocol layers raise `exn:diag` types.
  A product needing its own error contract catches these and re-raises
  at its boundary — never the other way around.
- **Lists, not byte strings.** The protocol layers exchange byte lists
  (small automotive PDUs; the heritage is a C# port and the whole
  family stack agrees on this shape).

## License

AGPL-3.0 (the extracted code is AGPL heritage).
