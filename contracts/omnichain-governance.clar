
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-amount (err u103))
(define-constant err-expired (err u104))
(define-constant err-already-voted (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-not-vetoer (err u107))
(define-constant err-veto-window-closed (err u108))
(define-constant err-already-vetoed (err u109))
(define-constant err-insufficient-stake (err u110))
(define-constant err-not-proposer (err u111))

(define-constant contract-owner tx-sender)
(define-data-var next-proposal-id uint u1)

(define-map balances 
  { chain: (string-ascii 20), user: principal } 
  { balance: uint, last-sync: uint })

(define-map proposals 
  uint 
  { 
    proposer: principal,
    title: (string-utf8 256),
    description: (string-utf8 1024),
    voting-start: uint,
    voting-end: uint,
    for-votes: uint,
    against-votes: uint,
    executed: bool
  })

(define-map votes 
  { proposal-id: uint, voter: principal } 
  { vote: bool, voting-power: uint })

;; NEW FEATURE: Delegation System
(define-map delegations
  { delegator: principal, chain: (string-ascii 20) }
  { delegate: principal, timestamp: uint, amount: uint })

(define-map delegate-totals
  { delegate: principal, chain: (string-ascii 20) }
  uint)

(define-map delegation-records
  { delegator: principal, delegate: principal, chain: (string-ascii 20) }
  { active: bool, start-time: uint, end-time: (optional uint), amount: uint })

(define-data-var veto-window-blocks uint u100)
(define-data-var veto-threshold uint u3)
(define-data-var quorum-min uint u100)
(define-data-var proposal-creation-fee uint u1000000)

(define-map veto-council
  principal
  bool)

(define-map proposal-vetoes
  { proposal-id: uint, vetoer: principal }
  { timestamp: uint, reason: (string-utf8 256) })

(define-map veto-counts
  uint
  uint)

(define-map staked-balances principal uint)

;; Read-only functions
(define-read-only (get-balance (chain (string-ascii 20)) (user principal))
  (map-get? balances { chain: chain, user: user }))

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id))

(define-read-only (can-edit-proposal (proposal-id uint) (editor principal))
  (match (get-proposal proposal-id)
    proposal
    (and (is-eq editor (get proposer proposal))
         (< stacks-block-height (get voting-start proposal))
         (not (get executed proposal)))
    false))

(define-read-only (get-user-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter }))

(define-read-only (get-staked-balance (user principal))
  (default-to u0 (map-get? staked-balances user)))

(define-read-only (get-user-chain-balance (chain (string-ascii 20)) (user principal))
  (if (is-eq chain "native-staked")
      (get-staked-balance user)
      (match (get-balance chain user)
        balance-data (get balance balance-data)
        u0)))

(define-read-only (get-total-power (user principal))
  (+ (get-user-chain-balance "stacks" user)
     (+ (get-user-chain-balance "ethereum" user)
        (+ (get-user-chain-balance "polygon" user)
           (+ (get-user-chain-balance "avalanche" user)
              (+ (get-user-chain-balance "arbitrum" user)
                 (get-user-chain-balance "native-staked" user)))))))

;; NEW FEATURE: Delegation read functions  
(define-read-only (get-delegation (delegator principal) (chain (string-ascii 20)))
  (map-get? delegations { delegator: delegator, chain: chain }))

(define-read-only (get-delegate-power (delegate principal) (chain (string-ascii 20)))
  (default-to u0 (map-get? delegate-totals { delegate: delegate, chain: chain })))

(define-read-only (get-delegated-power (delegate principal))
  (+ (get-delegate-power delegate "stacks")
     (+ (get-delegate-power delegate "ethereum")
        (+ (get-delegate-power delegate "polygon")
           (+ (get-delegate-power delegate "avalanche")
              (+ (get-delegate-power delegate "arbitrum")
                 (get-delegate-power delegate "native-staked")))))))

(define-read-only (get-combined-power (user principal))
  (+ (get-total-power user) (get-delegated-power user)))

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

;; Public functions
(define-public (sync-balance (chain (string-ascii 20)) (user principal) (balance uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> balance u0) err-invalid-amount)
    (map-set balances 
      { chain: chain, user: user }
      { balance: balance, last-sync: stacks-block-height })
    (ok true)))

(define-public (create-proposal (title (string-utf8 256)) (description (string-utf8 1024)) (voting-duration uint))
  (let ((proposal-id (var-get next-proposal-id))
        (voting-start (+ stacks-block-height u1))
        (voting-end (+ voting-start voting-duration)))
    (asserts! (>= (get-combined-power tx-sender) u1000) err-unauthorized)
    (try! (stx-transfer? (var-get proposal-creation-fee) tx-sender contract-owner))
    (map-set proposals proposal-id
      {
        proposer: tx-sender,
        title: title,
        description: description,
        voting-start: voting-start,
        voting-end: voting-end,
        for-votes: u0,
        against-votes: u0,
        executed: false
      })
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)))

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let ((proposal (unwrap! (get-proposal proposal-id) err-not-found))
        (voting-power (get-combined-power tx-sender)))
    (asserts! (>= stacks-block-height (get voting-start proposal)) err-expired)
    (asserts! (<= stacks-block-height (get voting-end proposal)) err-expired)
    (asserts! (> voting-power u0) err-unauthorized)
    (asserts! (is-none (get-user-vote proposal-id tx-sender)) err-already-voted)
    
    (map-set votes 
      { proposal-id: proposal-id, voter: tx-sender }
      { vote: vote-for, voting-power: voting-power })
    
    (if vote-for
      (map-set proposals proposal-id
        (merge proposal { for-votes: (+ (get for-votes proposal) voting-power) }))
      (map-set proposals proposal-id
        (merge proposal { against-votes: (+ (get against-votes proposal) voting-power) })))
    (ok true)))

(define-public (refresh-proposal-metadata (proposal-id uint) (title (string-utf8 256)) (description (string-utf8 1024)))
  (let ((proposal (unwrap! (get-proposal proposal-id) err-not-found)))
    (asserts! (is-eq tx-sender (get proposer proposal)) err-not-proposer)
    (asserts! (< stacks-block-height (get voting-start proposal)) err-expired)
    (asserts! (not (get executed proposal)) err-expired)
    (map-set proposals proposal-id (merge proposal { title: title, description: description }))
    (ok true)))

;; NEW FEATURE: Delegation Functions
(define-public (delegate-power (delegate principal) (chain (string-ascii 20)))
  (let ((user-balance (get-user-chain-balance chain tx-sender))
        (existing-delegation (get-delegation tx-sender chain)))
    (asserts! (> user-balance u0) err-invalid-amount)
    (asserts! (not (is-eq tx-sender delegate)) err-invalid-amount)
    
    (match existing-delegation
      old-delegation 
      (let ((old-delegate (get delegate old-delegation))
            (old-amount (get amount old-delegation)))
        (map-set delegate-totals 
          { delegate: old-delegate, chain: chain }
          (- (get-delegate-power old-delegate chain) old-amount))
        (map-set delegation-records
          { delegator: tx-sender, delegate: old-delegate, chain: chain }
          { active: false, start-time: (get timestamp old-delegation), end-time: (some stacks-block-height), amount: old-amount }))
      true)
    
    (map-set delegations 
      { delegator: tx-sender, chain: chain }
      { delegate: delegate, timestamp: stacks-block-height, amount: user-balance })
    
    (map-set delegate-totals 
      { delegate: delegate, chain: chain }
      (+ (get-delegate-power delegate chain) user-balance))
    
    (map-set delegation-records
      { delegator: tx-sender, delegate: delegate, chain: chain }
      { active: true, start-time: stacks-block-height, end-time: none, amount: user-balance })
    
    (ok true)))

(define-public (revoke-delegation (chain (string-ascii 20)))
  (let ((delegation (unwrap! (get-delegation tx-sender chain) err-not-found))
        (delegate-address (get delegate delegation))
        (delegated-amount (get amount delegation)))
    
    (map-delete delegations { delegator: tx-sender, chain: chain })
    
    (map-set delegate-totals 
      { delegate: delegate-address, chain: chain }
      (- (get-delegate-power delegate-address chain) delegated-amount))
    
    (map-set delegation-records
      { delegator: tx-sender, delegate: delegate-address, chain: chain }
      { active: false, start-time: (get timestamp delegation), end-time: (some stacks-block-height), amount: delegated-amount })
    
    (ok true)))

(define-public (bulk-delegate (delegate principal))
  (begin
    (try! (delegate-power delegate "stacks"))
    (try! (delegate-power delegate "ethereum"))
    (try! (delegate-power delegate "polygon"))
    (try! (delegate-power delegate "avalanche"))
    (try! (delegate-power delegate "arbitrum"))
    (ok true)))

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

(define-public (set-quorum (min uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> min u0) err-invalid-amount)
    (var-set quorum-min min)
    (ok true)))

(define-public (set-creation-fee (fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set proposal-creation-fee fee)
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

(define-public (execute-proposal (proposal-id uint))
  (let ((proposal (unwrap! (get-proposal proposal-id) err-not-found)))
    (asserts! (> stacks-block-height (get voting-end proposal)) err-expired)
    (asserts! (not (get executed proposal)) err-not-found)
    (asserts! (>= (+ (get for-votes proposal) (get against-votes proposal)) (var-get quorum-min)) err-unauthorized)
    (asserts! (> (get for-votes proposal) (get against-votes proposal)) err-unauthorized)
    (map-set proposals proposal-id (merge proposal { executed: true }))
    (ok true)))

(define-public (stake-tokens (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set staked-balances tx-sender 
      (+ (get-staked-balance tx-sender) amount))
    (ok true)))

(define-public (unstake-tokens (amount uint))
  (let ((current-stake (get-staked-balance tx-sender))
        (recipient tx-sender))
    (asserts! (>= current-stake amount) err-insufficient-stake)
    (asserts! (> amount u0) err-invalid-amount)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (map-set staked-balances tx-sender 
      (- current-stake amount))
    (ok true)))
