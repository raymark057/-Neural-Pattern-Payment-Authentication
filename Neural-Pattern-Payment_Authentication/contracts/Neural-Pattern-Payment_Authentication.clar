;; Neural-Pattern Payment Authentication Contract
;; Implements biometric neural pattern authentication for secure payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-invalid-pattern (err u102))
(define-constant err-pattern-exists (err u103))
(define-constant err-pattern-not-found (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-payment-failed (err u106))
(define-constant err-invalid-amount (err u107))
(define-constant err-authentication-failed (err u108))

;; Data Variables
(define-data-var min-pattern-strength uint u75)
(define-data-var max-auth-attempts uint u3)
(define-data-var auth-timeout uint u300) ;; 5 minutes in seconds
(define-data-var global-counter uint u0) ;; Global counter for ordering events

;; Neural Pattern Structure
(define-map neural-patterns
  { user: principal }
  {
    pattern-hash: (buff 32),
    pattern-strength: uint,
    created-at: uint,
    last-verified: uint,
    verification-count: uint,
    is-active: bool
  }
)

;; Authentication Attempts Tracking
(define-map auth-attempts
  { user: principal }
  {
    attempts: uint,
    last-attempt: uint,
    locked-until: uint
  }
)

;; Payment Records
(define-map payment-records
  { payment-id: uint }
  {
    from: principal,
    to: principal,
    amount: uint,
    authenticated-at: uint,
    pattern-verified: bool,
    status: (string-ascii 20)
  }
)

;; User Balances
(define-map user-balances
  { user: principal }
  { balance: uint }
)

;; Payment ID Counter
(define-data-var next-payment-id uint u1)

;; Neural Pattern Registration
(define-public (register-neural-pattern (pattern-data (list 100 uint)) (pattern-metadata (string-ascii 50)))
  (let
    (
      (user tx-sender)
      (pattern-hash (sha256 (concat (unwrap-panic (to-consensus-buff? pattern-data)) 
                                   (unwrap-panic (to-consensus-buff? pattern-metadata)))))
      (pattern-strength (calculate-pattern-strength pattern-data))
      (current-counter (get-next-counter))
    )
    (asserts! (>= pattern-strength (var-get min-pattern-strength)) err-invalid-pattern)
    (asserts! (is-none (map-get? neural-patterns {user: user})) err-pattern-exists)
    
    (map-set neural-patterns
      {user: user}
      {
        pattern-hash: pattern-hash,
        pattern-strength: pattern-strength,
        created-at: current-counter,
        last-verified: current-counter,
        verification-count: u0,
        is-active: true
      }
    )
    
    ;; Initialize user balance
    (map-set user-balances {user: user} {balance: u0})
    
    (ok pattern-strength)
  )
)

;; Helper function to get next counter value
(define-private (get-next-counter)
  (let
    (
      (current (var-get global-counter))
    )
    (var-set global-counter (+ current u1))
    (+ current u1)
  )
)

;; Helper functions for min/max since they're not built-in
(define-private (min-uint (a uint) (b uint))
  (if (< a b) a b)
)

(define-private (max-uint (a uint) (b uint))
  (if (> a b) a b)
)

;; Pattern Strength Calculation (simplified neural network simulation)
(define-private (calculate-pattern-strength (pattern-data (list 100 uint)))
  (let
    (
      (sum (fold + pattern-data u0))
      (variance (calculate-variance pattern-data sum))
      (complexity (calculate-complexity pattern-data))
    )
    (min-uint u100 (+ (/ sum u10) (/ variance u5) complexity))
  )
)

;; Calculate variance for pattern analysis - FIXED VERSION
(define-private (calculate-variance (data (list 100 uint)) (sum uint))
  (let
    (
      (data-len (len data))
      (mean (if (> data-len u0) (/ sum data-len) u0))
    )
    (if (> data-len u0)
      (calculate-variance-helper data mean data-len)
      u0
    )
  )
)

;; Helper function to calculate variance
(define-private (calculate-variance-helper (data (list 100 uint)) (mean uint) (data-len uint))
  (let
    (
      (squared-sum (fold calculate-squared-diff data {sum: u0, mean: mean}))
    )
    (/ (get sum squared-sum) data-len)
  )
)

;; Helper to calculate squared differences
(define-private (calculate-squared-diff (value uint) (acc {sum: uint, mean: uint}))
  (let
    (
      (mean (get mean acc))
      (diff (if (> value mean) (- value mean) (- mean value)))
      (squared-diff (* diff diff))
    )
    {sum: (+ (get sum acc) squared-diff), mean: mean}
  )
)

;; Calculate pattern complexity
(define-private (calculate-complexity (data (list 100 uint)))
  (let
    (
      (unique-count (estimate-unique-count data))
      (sequence-changes (count-sequence-changes data))
    )
    (+ (/ (* unique-count u100) (len data)) (min-uint u50 sequence-changes))
  )
)

;; Simplified unique count estimation
(define-private (estimate-unique-count (data (list 100 uint)))
  (let
    (
      (data-len (len data))
      (sum (fold + data u0))
      (avg (if (> data-len u0) (/ sum data-len) u0))
    )
    ;; Simple heuristic: assume more variance means more unique values
    (min-uint data-len (max-uint u1 (/ avg u10)))
  )
)

;; Count sequence changes - SIMPLIFIED VERSION
(define-private (count-sequence-changes (data (list 100 uint)))
  (if (> (len data) u1)
    (get changes (fold count-consecutive-changes data {prev: none, changes: u0}))
    u0
  )
)

;; Helper for counting changes
(define-private (count-consecutive-changes (current uint) (acc {prev: (optional uint), changes: uint}))
  (match (get prev acc)
    prev-val (if (is-eq current prev-val)
               {prev: (some current), changes: (get changes acc)}
               {prev: (some current), changes: (+ (get changes acc) u1)})
    {prev: (some current), changes: (get changes acc)}
  )
)

;; Neural Pattern Authentication
(define-public (authenticate-pattern (pattern-data (list 100 uint)) (pattern-metadata (string-ascii 50)))
  (let
    (
      (user tx-sender)
      (pattern-hash (sha256 (concat (unwrap-panic (to-consensus-buff? pattern-data)) 
                                   (unwrap-panic (to-consensus-buff? pattern-metadata)))))
      (stored-pattern (unwrap! (map-get? neural-patterns {user: user}) err-pattern-not-found))
      (attempts-data (default-to {attempts: u0, last-attempt: u0, locked-until: u0} 
                                 (map-get? auth-attempts {user: user})))
      (current-counter (get-next-counter))
    )
    
    ;; Check if user is locked out (simplified check - if locked-until > 0, user is locked)
    (asserts! (is-eq (get locked-until attempts-data) u0) err-authentication-failed)
    
    ;; Check if pattern is active
    (asserts! (get is-active stored-pattern) err-pattern-not-found)
    
    ;; Verify pattern hash
    (if (is-eq pattern-hash (get pattern-hash stored-pattern))
      (begin
        ;; Successful authentication
        (map-set neural-patterns
          {user: user}
          (merge stored-pattern {
            last-verified: current-counter,
            verification-count: (+ (get verification-count stored-pattern) u1)
          })
        )
        
        ;; Reset failed attempts
        (map-delete auth-attempts {user: user})
        
        (ok true)
      )
      (begin
        ;; Failed authentication
        (let
          (
            (new-attempts (+ (get attempts attempts-data) u1))
            (locked-until (if (>= new-attempts (var-get max-auth-attempts))
                            (+ current-counter u1) ;; Lock by setting a future counter value
                            u0))
          )
          (map-set auth-attempts
            {user: user}
            {
              attempts: new-attempts,
              last-attempt: current-counter,
              locked-until: locked-until
            }
          )
          err-authentication-failed
        )
      )
    )
  )
)

;; Deposit funds
(define-public (deposit (amount uint))
  (let
    (
      (user tx-sender)
      (current-balance (default-to {balance: u0} (map-get? user-balances {user: user})))
    )
    (asserts! (> amount u0) err-invalid-amount)
    
    (map-set user-balances
      {user: user}
      {balance: (+ (get balance current-balance) amount)}
    )
    
    (ok (get balance (unwrap-panic (map-get? user-balances {user: user}))))
  )
)

;; Authenticated Payment
(define-public (make-authenticated-payment 
  (to principal) 
  (amount uint) 
  (pattern-data (list 100 uint)) 
  (pattern-metadata (string-ascii 50)))
  (let
    (
      (user tx-sender)
      (payment-id (var-get next-payment-id))
      (user-balance (unwrap! (map-get? user-balances {user: user}) err-insufficient-funds))
      (current-counter (get-next-counter))
    )
    
    ;; Validate payment amount
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount (get balance user-balance)) err-insufficient-funds)
    
    ;; Authenticate neural pattern
    (unwrap! (authenticate-pattern pattern-data pattern-metadata) err-authentication-failed)
    
    ;; Process payment
    (let
      (
        (to-balance (default-to {balance: u0} (map-get? user-balances {user: to})))
      )
      
      ;; Update balances
      (map-set user-balances
        {user: user}
        {balance: (- (get balance user-balance) amount)}
      )
      
      (map-set user-balances
        {user: to}
        {balance: (+ (get balance to-balance) amount)}
      )
      
      ;; Record payment
      (map-set payment-records
        {payment-id: payment-id}
        {
          from: user,
          to: to,
          amount: amount,
          authenticated-at: current-counter,
          pattern-verified: true,
          status: "completed"
        }
      )
      
      ;; Increment payment ID
      (var-set next-payment-id (+ payment-id u1))
      
      (ok payment-id)
    )
  )
)

;; Get user balance
(define-read-only (get-balance (user principal))
  (default-to u0 (get balance (map-get? user-balances {user: user})))
)

;; Get neural pattern info
(define-read-only (get-pattern-info (user principal))
  (map-get? neural-patterns {user: user})
)

;; Get payment record
(define-read-only (get-payment-record (payment-id uint))
  (map-get? payment-records {payment-id: payment-id})
)

;; Get authentication attempts
(define-read-only (get-auth-attempts (user principal))
  (map-get? auth-attempts {user: user})
)

;; Admin functions
(define-public (set-min-pattern-strength (new-strength uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-pattern-strength new-strength)
    (ok true)
  )
)

(define-public (set-max-auth-attempts (new-max uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set max-auth-attempts new-max)
    (ok true)
  )
)

(define-public (deactivate-pattern (user principal))
  (let
    (
      (pattern (unwrap! (map-get? neural-patterns {user: user}) err-pattern-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set neural-patterns
      {user: user}
      (merge pattern {is-active: false})
    )
    
    (ok true)
  )
)

;; Emergency functions
(define-public (emergency-unlock (user principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete auth-attempts {user: user})
    (ok true)
  )
)