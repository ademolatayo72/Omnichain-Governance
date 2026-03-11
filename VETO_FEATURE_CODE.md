# Veto Council Feature - Complete Code Reference

## Error Constants (Added)

```clarity
(define-constant err-not-vetoer (err u107))
(define-constant err-veto-window-closed (err u108))
(define-constant err-already-vetoed (err u109))
```

## Data Structures (Added)

```clarity
(define-data-var veto-window-blocks uint u100)
(define-data-var veto-threshold uint u3)

(define-map veto-council
  principal
  bool)

(define-map proposal-vetoes
  { proposal-id: uint, vetoer: principal }
  { timestamp: uint, reason: (string-utf8 256) })

(define-map veto-counts
  uint
  uint)
```

## Read-Only Functions (Added)

```clarity
(define-read-only (is-vetoer (user principal))
  (default-to false (map-get? veto-council user)))

(define-read-only (get-veto-count (proposal-id uint))
  (default-to u0 (map-get? veto-counts proposal-id)))

(define-read-only (get-proposal-veto (proposal-id uint) (vetoer principal))
  (map-get? proposal-vetoes { proposal-id: proposal-id, vetoer: vetoer }))

(define-read-only (is-veto-window-open (proposal-id uint))
  (match (get-proposal proposal-id)
    proposal
    (let ((veto-deadline (+ (get voting-start proposal) (var-get veto-window-blocks))))
      (< stacks-block-height veto-deadline))
    false))
```

## Public Functions (Added)

```clarity
(define-public (add-vetoer (vetoer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set veto-council vetoer true)
    (ok true)))

(define-public (remove-vetoer (vetoer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete veto-council vetoer)
    (ok true)))

(define-public (set-veto-window (blocks uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> blocks u0) err-invalid-amount)
    (var-set veto-window-blocks blocks)
    (ok true)))

(define-public (set-veto-threshold (threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> threshold u0) err-invalid-amount)
    (var-set veto-threshold threshold)
    (ok true)))

(define-public (veto-proposal (proposal-id uint) (reason (string-utf8 256)))
  (let ((proposal (unwrap! (get-proposal proposal-id) err-not-found))
        (existing-veto (get-proposal-veto proposal-id tx-sender)))
    (asserts! (is-vetoer tx-sender) err-not-vetoer)
    (asserts! (is-veto-window-open proposal-id) err-veto-window-closed)
    (asserts! (is-none existing-veto) err-already-vetoed)
    (asserts! (not (get executed proposal)) err-expired)

    (map-set proposal-vetoes
      { proposal-id: proposal-id, vetoer: tx-sender }
      { timestamp: stacks-block-height, reason: reason })

    (let ((current-veto-count (get-veto-count proposal-id))
          (new-veto-count (+ current-veto-count u1)))
      (map-set veto-counts proposal-id new-veto-count)

      (if (>= new-veto-count (var-get veto-threshold))
        (map-set proposals proposal-id (merge proposal { executed: true }))
        true))

    (ok true)))
```

## Variable Definitions

All variables are clearly defined before use:

- `proposal`: Retrieved from proposals map via unwrap!
- `existing-veto`: Retrieved from proposal-vetoes map
- `veto-deadline`: Calculated as voting-start + veto-window-blocks
- `current-veto-count`: Retrieved from veto-counts map with default u0
- `new-veto-count`: Calculated as current-veto-count + u1
- `stacks-block-height`: Built-in Clarity variable
- `tx-sender`: Built-in Clarity variable
- `contract-owner`: Defined as tx-sender at contract initialization

## Compilation Result

✅ **Status**: PASSED
- No type errors
- No undefined variables
- No compilation warnings
- All functions properly scoped

