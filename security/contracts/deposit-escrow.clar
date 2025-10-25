;; Security Deposit Escrow Smart Contract
;; A robust escrow system for managing security deposits between landlords and tenants

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-state (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-amount (err u106))
(define-constant err-dispute-exists (err u107))
(define-constant err-invalid-release (err u108))

;; Escrow states
(define-constant state-active u1)
(define-constant state-completed u2)
(define-constant state-disputed u3)
(define-constant state-cancelled u4)

;; Data Variables
(define-data-var escrow-counter uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee

;; Data Maps
(define-map escrows
  uint
  {
    landlord: principal,
    tenant: principal,
    deposit-amount: uint,
    state: uint,
    created-at: uint,
    release-landlord: uint,
    release-tenant: uint,
    dispute-reason: (optional (string-utf8 256))
  }
)

(define-map user-escrows
  principal
  (list 100 uint)
)

(define-map escrow-balances
  uint
  uint
)

;; Read-only functions
(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows escrow-id)
)

(define-read-only (get-escrow-balance (escrow-id uint))
  (default-to u0 (map-get? escrow-balances escrow-id))
)

(define-read-only (get-user-escrows (user principal))
  (default-to (list) (map-get? user-escrows user))
)

(define-read-only (get-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-read-only (get-escrow-counter)
  (var-get escrow-counter)
)

(define-read-only (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

;; Private functions
(define-private (add-to-user-escrows (user principal) (escrow-id uint))
  (let
    (
      (current-escrows (default-to (list) (map-get? user-escrows user)))
    )
    (map-set user-escrows user (unwrap! (as-max-len? (append current-escrows escrow-id) u100) false))
  )
)

;; Public functions
(define-public (create-escrow (landlord principal) (tenant principal) (amount uint))
  (let
    (
      (escrow-id (+ (var-get escrow-counter) u1))
      (current-height block-height)
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (is-eq landlord tenant)) err-unauthorized)
    (asserts! (is-none (map-get? escrows escrow-id)) err-already-exists)
    
    ;; Transfer deposit to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Create escrow record
    (map-set escrows escrow-id {
      landlord: landlord,
      tenant: tenant,
      deposit-amount: amount,
      state: state-active,
      created-at: current-height,
      release-landlord: u0,
      release-tenant: u0,
      dispute-reason: none
    })
    
    ;; Set escrow balance
    (map-set escrow-balances escrow-id amount)
    
    ;; Update counter and user escrows
    (var-set escrow-counter escrow-id)
    (add-to-user-escrows landlord escrow-id)
    (add-to-user-escrows tenant escrow-id)
    
    (ok escrow-id)
  )
)

(define-public (approve-release (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (is-landlord (is-eq tx-sender (get landlord escrow)))
      (is-tenant (is-eq tx-sender (get tenant escrow)))
    )
    (asserts! (or is-landlord is-tenant) err-unauthorized)
    (asserts! (is-eq (get state escrow) state-active) err-invalid-state)
    
    (if is-landlord
      (map-set escrows escrow-id (merge escrow { release-landlord: u1 }))
      (map-set escrows escrow-id (merge escrow { release-tenant: u1 }))
    )
    (ok true)
  )
)

(define-public (release-deposit (escrow-id uint) (landlord-share uint) (tenant-share uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (balance (get-escrow-balance escrow-id))
      (total-share (+ landlord-share tenant-share))
      (platform-fee (get-platform-fee balance))
      (distributable (- balance platform-fee))
    )
    (asserts! (is-eq (get state escrow) state-active) err-invalid-state)
    (asserts! (is-eq (get release-landlord escrow) u1) err-invalid-release)
    (asserts! (is-eq (get release-tenant escrow) u1) err-invalid-release)
    (asserts! (is-eq total-share u100) err-invalid-release)
    (asserts! (> balance u0) err-insufficient-funds)
    
    (let
      (
        (landlord-amount (/ (* distributable landlord-share) u100))
        (tenant-amount (/ (* distributable tenant-share) u100))
      )
      ;; Transfer funds
      (try! (as-contract (stx-transfer? landlord-amount tx-sender (get landlord escrow))))
      (try! (as-contract (stx-transfer? tenant-amount tx-sender (get tenant escrow))))
      (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
      
      ;; Update escrow state
      (map-set escrows escrow-id (merge escrow { state: state-completed }))
      (map-set escrow-balances escrow-id u0)
      
      (ok true)
    )
  )
)

(define-public (file-dispute (escrow-id uint) (reason (string-utf8 256)))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get landlord escrow)) 
                  (is-eq tx-sender (get tenant escrow))) err-unauthorized)
    (asserts! (is-eq (get state escrow) state-active) err-invalid-state)
    
    (map-set escrows escrow-id (merge escrow { 
      state: state-disputed,
      dispute-reason: (some reason)
    }))
    (ok true)
  )
)

(define-public (resolve-dispute (escrow-id uint) (landlord-share uint) (tenant-share uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (balance (get-escrow-balance escrow-id))
      (total-share (+ landlord-share tenant-share))
      (platform-fee (get-platform-fee balance))
      (distributable (- balance platform-fee))
    )
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-eq (get state escrow) state-disputed) err-invalid-state)
    (asserts! (is-eq total-share u100) err-invalid-release)
    (asserts! (> balance u0) err-insufficient-funds)
    
    (let
      (
        (landlord-amount (/ (* distributable landlord-share) u100))
        (tenant-amount (/ (* distributable tenant-share) u100))
      )
      ;; Transfer funds
      (try! (as-contract (stx-transfer? landlord-amount tx-sender (get landlord escrow))))
      (try! (as-contract (stx-transfer? tenant-amount tx-sender (get tenant escrow))))
      (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
      
      ;; Update escrow state
      (map-set escrows escrow-id (merge escrow { state: state-completed }))
      (map-set escrow-balances escrow-id u0)
      
      (ok true)
    )
  )
)

(define-public (cancel-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (balance (get-escrow-balance escrow-id))
    )
    (asserts! (or (is-eq tx-sender (get landlord escrow)) 
                  (is-eq tx-sender (get tenant escrow))) err-unauthorized)
    (asserts! (is-eq (get state escrow) state-active) err-invalid-state)
    (asserts! (is-eq (get release-landlord escrow) u1) err-invalid-state)
    (asserts! (is-eq (get release-tenant escrow) u1) err-invalid-state)
    
    ;; Refund to tenant
    (try! (as-contract (stx-transfer? balance tx-sender (get tenant escrow))))
    
    ;; Update state
    (map-set escrows escrow-id (merge escrow { state: state-cancelled }))
    (map-set escrow-balances escrow-id u0)
    
    (ok true)
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-amount) ;; Max 10%
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)