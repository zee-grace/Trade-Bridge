;; Trade Bridge - Automated Market Maker with Dynamic Fee Structure and Reputation System
;; Built for Stacks Blockchain in Clarity

;; Contract constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-slippage-exceeded (err u104))
(define-constant err-pool-not-found (err u105))
(define-constant err-invalid-fee (err u106))
(define-constant err-reputation-too-low (err u107))

;; Fee constants (basis points, 10000 = 100%)
(define-constant base-fee u30)     ;; 0.3% base fee
(define-constant max-fee u100)     ;; 1.0% maximum fee
(define-constant min-fee u10)      ;; 0.1% minimum fee

;; Reputation constants
(define-constant reputation-decay-rate u5)    ;; 0.05% per block
(define-constant max-reputation u1000)        ;; Maximum reputation score
(define-constant min-trade-reputation u50)    ;; Minimum reputation to trade

;; Helper functions - Must be defined before use

;; Min function
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)

;; Max function
(define-private (max (a uint) (b uint))
  (if (>= a b) a b)
)

;; Data structures

;; Liquidity pools
(define-map pools
  { token-a: principal, token-b: principal }
  {
    reserve-a: uint,
    reserve-b: uint,
    total-supply: uint,
    fee-rate: uint,
    last-update: uint
  }
)

;; Liquidity provider positions
(define-map lp-positions
  { pool-id: { token-a: principal, token-b: principal }, provider: principal }
  { shares: uint, last-reward-block: uint }
)

;; User reputation scores
(define-map user-reputation
  { user: principal }
  {
    score: uint,
    total-volume: uint,
    successful-trades: uint,
    failed-trades: uint,
    last-update-block: uint,
    joined-block: uint
  }
)

;; Trade history for reputation calculation
(define-map trade-history
  { user: principal, trade-id: uint }
  {
    pool-id: { token-a: principal, token-b: principal },
    amount-in: uint,
    amount-out: uint,
    fee-paid: uint,
    block-height: uint,
    success: bool
  }
)

;; Global state
(define-data-var trade-counter uint u0)
(define-data-var total-pools uint u0)
(define-data-var protocol-fee-rate uint u5) ;; 0.05% protocol fee

;; Read-only functions

;; Get pool information
(define-read-only (get-pool (token-a principal) (token-b principal))
  (map-get? pools { token-a: token-a, token-b: token-b })
)

;; Get user reputation
(define-read-only (get-reputation (user principal))
  (default-to
    { score: u100, total-volume: u0, successful-trades: u0, failed-trades: u0, last-update-block: u0, joined-block: u0 }
    (map-get? user-reputation { user: user })
  )
)

;; Calculate dynamic fee based on reputation
(define-read-only (calculate-dynamic-fee (user principal) (base-pool-fee uint))
  (let (
    (reputation (get score (get-reputation user)))
    (fee-discount (if (>= reputation u500)
                    (min u20 (/ (* (- reputation u500) u4) u100))  ;; Up to 20bp discount for high reputation
                    u0))
  )
    (max min-fee (- base-pool-fee fee-discount))
  )
)

;; Calculate output amount for swap with fees
(define-read-only (get-amount-out (amount-in uint) (reserve-in uint) (reserve-out uint) (fee-rate uint))
  (let (
    (amount-in-with-fee (- amount-in (/ (* amount-in fee-rate) u10000)))
    (numerator (* amount-in-with-fee reserve-out))
    (denominator (+ reserve-in amount-in-with-fee))
  )
    (if (> denominator u0)
      (ok (/ numerator denominator))
      (err err-invalid-amount)
    )
  )
)

;; Get LP position
(define-read-only (get-lp-position (token-a principal) (token-b principal) (provider principal))
  (map-get? lp-positions 
    { pool-id: { token-a: token-a, token-b: token-b }, provider: provider }
  )
)

;; Public functions

;; Initialize user reputation (called automatically on first interaction)
(define-private (init-reputation (user principal))
  (if (is-none (map-get? user-reputation { user: user }))
    (map-set user-reputation
      { user: user }
      {
        score: u100,
        total-volume: u0,
        successful-trades: u0,
        failed-trades: u0,
        last-update-block: stacks-block-height,
        joined-block: stacks-block-height
      }
    )
    true
  )
)

;; Update reputation after trade
(define-private (update-reputation (user principal) (volume uint) (success bool))
  (let (
    (current-rep (get-reputation user))
    (blocks-since-update (- stacks-block-height (get last-update-block current-rep)))
    (decay-amount (/ (* (get score current-rep) reputation-decay-rate blocks-since-update) u100000))
    (decayed-score (if (> (get score current-rep) decay-amount)
                     (- (get score current-rep) decay-amount)
                     u0))
    (volume-boost (min u10 (/ volume u100000))) ;; Up to 10 points per 100k volume
    (success-boost (if success u5 u0))
    (failure-penalty (if success u0 u10))
    (new-score (min max-reputation
                    (if (> (+ decayed-score volume-boost success-boost) failure-penalty)
                      (- (+ decayed-score volume-boost success-boost) failure-penalty)
                      u0)))
  )
    (map-set user-reputation
      { user: user }
      {
        score: new-score,
        total-volume: (+ (get total-volume current-rep) volume),
        successful-trades: (if success (+ (get successful-trades current-rep) u1) (get successful-trades current-rep)),
        failed-trades: (if success (get failed-trades current-rep) (+ (get failed-trades current-rep) u1)),
        last-update-block: stacks-block-height,
        joined-block: (get joined-block current-rep)
      }
    )
  )
)

;; Create a new liquidity pool
(define-public (create-pool (token-a principal) (token-b principal) (amount-a uint) (amount-b uint))
  (let (
    (pool-id { token-a: token-a, token-b: token-b })
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount-a u0) err-invalid-amount)
    (asserts! (> amount-b u0) err-invalid-amount)
    (asserts! (is-none (map-get? pools pool-id)) err-not-found)
    
    ;; Initialize the pool
    (map-set pools pool-id
      {
        reserve-a: amount-a,
        reserve-b: amount-b,
        total-supply: (* amount-a amount-b), ;; Simple geometric mean for initial supply
        fee-rate: base-fee,
        last-update: stacks-block-height
      }
    )
    
    ;; Initialize LP position for creator
    (map-set lp-positions
      { pool-id: pool-id, provider: tx-sender }
      { shares: (* amount-a amount-b), last-reward-block: stacks-block-height }
    )
    
    (var-set total-pools (+ (var-get total-pools) u1))
    (ok true)
  )
)

;; Add liquidity to existing pool
(define-public (add-liquidity (token-a principal) (token-b principal) (amount-a uint) (amount-b uint) (min-shares uint))
  (let (
    (pool-id { token-a: token-a, token-b: token-b })
    (pool-data (unwrap! (map-get? pools pool-id) err-pool-not-found))
    (reserve-a (get reserve-a pool-data))
    (reserve-b (get reserve-b pool-data))
    (total-supply (get total-supply pool-data))
    (shares-a (if (> reserve-a u0) (/ (* amount-a total-supply) reserve-a) u0))
    (shares-b (if (> reserve-b u0) (/ (* amount-b total-supply) reserve-b) u0))
    (shares-to-mint (min shares-a shares-b))
    (current-position (default-to { shares: u0, last-reward-block: u0 }
                                 (get-lp-position token-a token-b tx-sender)))
  )
    (asserts! (> amount-a u0) err-invalid-amount)
    (asserts! (> amount-b u0) err-invalid-amount)
    (asserts! (>= shares-to-mint min-shares) err-slippage-exceeded)
    
    ;; Initialize reputation if needed
    (init-reputation tx-sender)
    
    ;; Update pool reserves
    (map-set pools pool-id
      {
        reserve-a: (+ reserve-a amount-a),
        reserve-b: (+ reserve-b amount-b),
        total-supply: (+ total-supply shares-to-mint),
        fee-rate: (get fee-rate pool-data),
        last-update: stacks-block-height
      }
    )
    
    ;; Update LP position
    (map-set lp-positions
      { pool-id: pool-id, provider: tx-sender }
      {
        shares: (+ (get shares current-position) shares-to-mint),
        last-reward-block: stacks-block-height
      }
    )
    
    (ok shares-to-mint)
  )
)

;; Remove liquidity from pool
(define-public (remove-liquidity (token-a principal) (token-b principal) (shares uint) (min-amount-a uint) (min-amount-b uint))
  (let (
    (pool-id { token-a: token-a, token-b: token-b })
    (pool-data (unwrap! (map-get? pools pool-id) err-pool-not-found))
    (current-position (unwrap! (get-lp-position token-a token-b tx-sender) err-not-found))
    (reserve-a (get reserve-a pool-data))
    (reserve-b (get reserve-b pool-data))
    (total-supply (get total-supply pool-data))
    (amount-a (/ (* shares reserve-a) total-supply))
    (amount-b (/ (* shares reserve-b) total-supply))
  )
    (asserts! (> shares u0) err-invalid-amount)
    (asserts! (>= (get shares current-position) shares) err-insufficient-balance)
    (asserts! (>= amount-a min-amount-a) err-slippage-exceeded)
    (asserts! (>= amount-b min-amount-b) err-slippage-exceeded)
    
    ;; Update pool reserves
    (map-set pools pool-id
      {
        reserve-a: (- reserve-a amount-a),
        reserve-b: (- reserve-b amount-b),
        total-supply: (- total-supply shares),
        fee-rate: (get fee-rate pool-data),
        last-update: stacks-block-height
      }
    )
    
    ;; Update LP position
    (map-set lp-positions
      { pool-id: pool-id, provider: tx-sender }
      {
        shares: (- (get shares current-position) shares),
        last-reward-block: stacks-block-height
      }
    )
    
    (ok { amount-a: amount-a, amount-b: amount-b })
  )
)

;; Swap tokens with dynamic fees based on reputation
(define-public (swap-exact-tokens-for-tokens 
  (token-in principal) 
  (token-out principal) 
  (amount-in uint) 
  (min-amount-out uint))
  (let (
    (pool-id { token-a: token-in, token-b: token-out })
    (reverse-pool-id { token-a: token-out, token-b: token-in })
    (pool-data-forward (map-get? pools pool-id))
    (pool-data-reverse (map-get? pools reverse-pool-id))
    (pool-data (unwrap! (if (is-some pool-data-forward) pool-data-forward pool-data-reverse) err-pool-not-found))
    (is-reverse (is-none pool-data-forward))
    (reserve-in (if is-reverse (get reserve-b pool-data) (get reserve-a pool-data)))
    (reserve-out (if is-reverse (get reserve-a pool-data) (get reserve-b pool-data)))
    (user-rep-score (get score (get-reputation tx-sender)))
    (dynamic-fee (calculate-dynamic-fee tx-sender (get fee-rate pool-data)))
    (amount-out (unwrap! (get-amount-out amount-in reserve-in reserve-out dynamic-fee) err-invalid-amount))
    (trade-id (var-get trade-counter))
  )
    ;; Check minimum reputation requirement
    (asserts! (>= user-rep-score min-trade-reputation) err-reputation-too-low)
    (asserts! (> amount-in u0) err-invalid-amount)
    (asserts! (>= amount-out min-amount-out) err-slippage-exceeded)
    
    ;; Initialize reputation if needed
    (init-reputation tx-sender)
    
    ;; Update pool reserves
    (if is-reverse
      (map-set pools reverse-pool-id
        {
          reserve-a: (+ (get reserve-a pool-data) amount-out),
          reserve-b: (- (get reserve-b pool-data) amount-in),
          total-supply: (get total-supply pool-data),
          fee-rate: (get fee-rate pool-data),
          last-update: stacks-block-height
        }
      )
      (map-set pools pool-id
        {
          reserve-a: (- (get reserve-a pool-data) amount-out),
          reserve-b: (+ (get reserve-b pool-data) amount-in),
          total-supply: (get total-supply pool-data),
          fee-rate: (get fee-rate pool-data),
          last-update: stacks-block-height
        }
      )
    )
    
    ;; Record trade history
    (map-set trade-history
      { user: tx-sender, trade-id: trade-id }
      {
        pool-id: (if is-reverse reverse-pool-id pool-id),
        amount-in: amount-in,
        amount-out: amount-out,
        fee-paid: (/ (* amount-in dynamic-fee) u10000),
        block-height: stacks-block-height,
        success: true
      }
    )
    
    ;; Update reputation
    (update-reputation tx-sender amount-in true)
    
    ;; Increment trade counter
    (var-set trade-counter (+ trade-id u1))
    
    (ok amount-out)
  )
)

;; Admin functions

;; Update protocol fee (owner only)
(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u50) err-invalid-fee) ;; Max 0.5% protocol fee
    (var-set protocol-fee-rate new-fee)
    (ok true)
  )
)

;; Update pool fee rate (owner only)
(define-public (update-pool-fee (token-a principal) (token-b principal) (new-fee uint))
  (let (
    (pool-id { token-a: token-a, token-b: token-b })
    (pool-data (unwrap! (map-get? pools pool-id) err-pool-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-fee min-fee) (<= new-fee max-fee)) err-invalid-fee)
    
    (map-set pools pool-id
      {
        reserve-a: (get reserve-a pool-data),
        reserve-b: (get reserve-b pool-data),
        total-supply: (get total-supply pool-data),
        fee-rate: new-fee,
        last-update: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Emergency pause function (owner only)
(define-data-var contract-paused bool false)

(define-public (set-contract-pause (paused bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused paused)
    (ok true)
  )
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)