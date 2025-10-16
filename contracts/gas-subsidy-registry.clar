;; ===========================================
;; GAS SUBSIDY REGISTRY SMART CONTRACT
;; ===========================================
;; This contract manages beneficiary registration, eligibility verification,
;; subsidy allocation, and balance tracking for the GasAid system.
;; Provides transparent and efficient distribution of gas subsidies.

;; Error codes for consistent error handling
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-NOT-ELIGIBLE (err u105))
(define-constant ERR-INVALID-INCOME (err u106))
(define-constant ERR-UNAUTHORIZED (err u107))
(define-constant ERR-INVALID-INPUT (err u108))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-MONTHLY-SUBSIDY u50000) ;; $500 in cents
(define-constant MIN-MONTHLY-SUBSIDY u1000)  ;; $10 in cents
(define-constant INCOME-THRESHOLD u300000)   ;; $3000 annual income threshold
(define-constant MAX-NAME-LENGTH u100)
(define-constant MAX-ID-LENGTH u50)

;; Data variables for system state
(define-data-var total-beneficiaries uint u0)
(define-data-var total-allocated-subsidies uint u0)
(define-data-var total-distributed-subsidies uint u0)
(define-data-var monthly-subsidy-rate uint u15000) ;; Default $150 per month
(define-data-var system-active bool true)
(define-data-var last-allocation-block uint u0)

;; Beneficiary data structure
(define-map beneficiaries
  { beneficiary-id: principal }
  {
    name: (string-ascii 100),
    annual-income: uint,
    government-id: (string-ascii 50),
    registration-block: uint,
    verification-status: bool,
    monthly-allocation: uint,
    current-balance: uint,
    total-received: uint,
    last-allocation-block: uint,
    active-status: bool
  }
)

;; Monthly allocation tracking
(define-map monthly-allocations
  { beneficiary: principal, month: uint, year: uint }
  {
    amount: uint,
    allocation-block: uint,
    status: (string-ascii 20)
  }
)

;; Transaction history for audit trail
(define-map transaction-history
  { transaction-id: uint }
  {
    beneficiary: principal,
    transaction-type: (string-ascii 30),
    amount: uint,
    block-height: uint,
    description: (string-ascii 100)
  }
)

;; System statistics tracking
(define-map system-stats
  { stat-key: (string-ascii 30) }
  { stat-value: uint }
)

;; Transaction counter for unique IDs
(define-data-var transaction-counter uint u0)

;; ===========================================
;; PUBLIC FUNCTIONS - BENEFICIARY MANAGEMENT
;; ===========================================

;; Register a new beneficiary in the system
(define-public (register-beneficiary (name (string-ascii 100)) (annual-income uint) (government-id (string-ascii 50)))
  (let (
    (beneficiary-principal tx-sender)
  )
    ;; Input validation
    (asserts! (>= (len name) u1) ERR-INVALID-INPUT)
    (asserts! (<= (len name) MAX-NAME-LENGTH) ERR-INVALID-INPUT)
    (asserts! (>= (len government-id) u1) ERR-INVALID-INPUT)
    (asserts! (<= (len government-id) MAX-ID-LENGTH) ERR-INVALID-INPUT)
    (asserts! (> annual-income u0) ERR-INVALID-INCOME)
    (asserts! (< annual-income u10000000) ERR-INVALID-INCOME) ;; Max $100k annual income
    
    ;; Check if beneficiary already exists
    (asserts! (is-none (map-get? beneficiaries { beneficiary-id: beneficiary-principal })) ERR-ALREADY-EXISTS)
    
    ;; Calculate monthly allocation based on income
    (let (
      (monthly-allocation (calculate-monthly-allocation annual-income))
    )
      ;; Create beneficiary record
      (map-set beneficiaries
        { beneficiary-id: beneficiary-principal }
        {
          name: name,
          annual-income: annual-income,
          government-id: government-id,
          registration-block: stacks-block-height,
          verification-status: false,
          monthly-allocation: monthly-allocation,
          current-balance: u0,
          total-received: u0,
          last-allocation-block: u0,
          active-status: true
        }
      )
      
      ;; Update system counters
      (var-set total-beneficiaries (+ (var-get total-beneficiaries) u1))
      
      ;; Record registration transaction
      (record-transaction 
        beneficiary-principal 
        "REGISTRATION" 
        u0 
        "New beneficiary registered")
      
      (ok beneficiary-principal)
    )
  )
)

;; Update beneficiary profile information
(define-public (update-profile (new-name (string-ascii 100)) (new-annual-income uint))
  (let (
    (beneficiary-principal tx-sender)
    (existing-beneficiary (unwrap! (map-get? beneficiaries { beneficiary-id: beneficiary-principal }) ERR-NOT-FOUND))
  )
    ;; Input validation
    (asserts! (>= (len new-name) u1) ERR-INVALID-INPUT)
    (asserts! (<= (len new-name) MAX-NAME-LENGTH) ERR-INVALID-INPUT)
    (asserts! (> new-annual-income u0) ERR-INVALID-INCOME)
    (asserts! (< new-annual-income u10000000) ERR-INVALID-INCOME)
    
    ;; Update beneficiary information
    (let (
      (new-monthly-allocation (calculate-monthly-allocation new-annual-income))
    )
      (map-set beneficiaries
        { beneficiary-id: beneficiary-principal }
        (merge existing-beneficiary {
          name: new-name,
          annual-income: new-annual-income,
          monthly-allocation: new-monthly-allocation
        })
      )
      
      ;; Record update transaction
      (record-transaction 
        beneficiary-principal 
        "PROFILE_UPDATE" 
        u0 
        "Profile information updated")
      
      (ok true)
    )
  )
)

;; ===========================================
;; ADMINISTRATIVE FUNCTIONS
;; ===========================================

;; Verify beneficiary eligibility (admin only)
(define-public (verify-eligibility (beneficiary principal) (approved bool))
  (begin
    ;; Only contract owner can verify eligibility
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    (let (
      (existing-beneficiary (unwrap! (map-get? beneficiaries { beneficiary-id: beneficiary }) ERR-NOT-FOUND))
    )
      ;; Update verification status
      (map-set beneficiaries
        { beneficiary-id: beneficiary }
        (merge existing-beneficiary { verification-status: approved })
      )
      
      ;; Record verification transaction
      (record-transaction 
        beneficiary 
        (if approved "VERIFICATION_APPROVED" "VERIFICATION_DENIED") 
        u0 
        "Eligibility verification completed")
      
      (ok approved)
    )
  )
)

;; Allocate monthly subsidy to verified beneficiaries
(define-public (allocate-monthly-subsidy (beneficiary principal))
  (begin
    ;; Only contract owner can allocate subsidies
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    (let (
      (beneficiary-data (unwrap! (map-get? beneficiaries { beneficiary-id: beneficiary }) ERR-NOT-FOUND))
      (current-month (/ stacks-block-height u144)) ;; Approximate monthly blocks
      (current-year (/ stacks-block-height u52560)) ;; Approximate yearly blocks
    )
      ;; Check eligibility and verification status
      (asserts! (get verification-status beneficiary-data) ERR-NOT-ELIGIBLE)
      (asserts! (get active-status beneficiary-data) ERR-NOT-ELIGIBLE)
      
      ;; Check if already allocated this month
      (asserts! (is-none (map-get? monthly-allocations 
        { beneficiary: beneficiary, month: current-month, year: current-year })) 
        ERR-ALREADY-EXISTS)
      
      (let (
        (allocation-amount (get monthly-allocation beneficiary-data))
        (new-balance (+ (get current-balance beneficiary-data) allocation-amount))
        (new-total (+ (get total-received beneficiary-data) allocation-amount))
      )
        ;; Update beneficiary balance
        (map-set beneficiaries
          { beneficiary-id: beneficiary }
          (merge beneficiary-data {
            current-balance: new-balance,
            total-received: new-total,
            last-allocation-block: stacks-block-height
          })
        )
        
        ;; Record monthly allocation
        (map-set monthly-allocations
          { beneficiary: beneficiary, month: current-month, year: current-year }
          {
            amount: allocation-amount,
            allocation-block: stacks-block-height,
            status: "ALLOCATED"
          }
        )
        
        ;; Update system totals
        (var-set total-allocated-subsidies (+ (var-get total-allocated-subsidies) allocation-amount))
        (var-set last-allocation-block stacks-block-height)
        
        ;; Record allocation transaction
        (record-transaction 
          beneficiary 
          "MONTHLY_ALLOCATION" 
          allocation-amount 
          "Monthly subsidy allocated")
        
        (ok allocation-amount)
      )
    )
  )
)

;; Deduct balance for gas purchases (called by payment processor)
(define-public (deduct-balance (beneficiary principal) (amount uint) (description (string-ascii 100)))
  (let (
    (beneficiary-data (unwrap! (map-get? beneficiaries { beneficiary-id: beneficiary }) ERR-NOT-FOUND))
    (current-balance (get current-balance beneficiary-data))
  )
    ;; Validate deduction amount
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= current-balance amount) ERR-INSUFFICIENT-BALANCE)
    
    ;; Check beneficiary status
    (asserts! (get verification-status beneficiary-data) ERR-NOT-ELIGIBLE)
    (asserts! (get active-status beneficiary-data) ERR-NOT-ELIGIBLE)
    
    (let (
      (new-balance (- current-balance amount))
    )
      ;; Update beneficiary balance
      (map-set beneficiaries
        { beneficiary-id: beneficiary }
        (merge beneficiary-data { current-balance: new-balance })
      )
      
      ;; Update distributed subsidies total
      (var-set total-distributed-subsidies (+ (var-get total-distributed-subsidies) amount))
      
      ;; Record deduction transaction
      (record-transaction 
        beneficiary 
        "BALANCE_DEDUCTION" 
        amount 
        description)
      
      (ok new-balance)
    )
  )
)

;; ===========================================
;; READ-ONLY FUNCTIONS
;; ===========================================

;; Get beneficiary information
(define-read-only (get-beneficiary-info (beneficiary principal))
  (map-get? beneficiaries { beneficiary-id: beneficiary })
)

;; Check if beneficiary is eligible
(define-read-only (is-eligible (beneficiary principal))
  (match (map-get? beneficiaries { beneficiary-id: beneficiary })
    beneficiary-data (and 
      (get verification-status beneficiary-data)
      (get active-status beneficiary-data)
    )
    false
  )
)

;; Get current balance for a beneficiary
(define-read-only (check-balance (beneficiary principal))
  (match (map-get? beneficiaries { beneficiary-id: beneficiary })
    beneficiary-data (ok (get current-balance beneficiary-data))
    ERR-NOT-FOUND
  )
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-beneficiaries: (var-get total-beneficiaries),
    total-allocated: (var-get total-allocated-subsidies),
    total-distributed: (var-get total-distributed-subsidies),
    monthly-rate: (var-get monthly-subsidy-rate),
    system-active: (var-get system-active),
    last-allocation: (var-get last-allocation-block)
  }
)

;; Get total allocated subsidies
(define-read-only (get-total-allocated)
  (var-get total-allocated-subsidies)
)

;; Get monthly allocation for a specific period
(define-read-only (get-monthly-allocation-info (beneficiary principal) (month uint) (year uint))
  (map-get? monthly-allocations { beneficiary: beneficiary, month: month, year: year })
)

;; ===========================================
;; PRIVATE HELPER FUNCTIONS
;; ===========================================

;; Calculate monthly allocation based on income
(define-private (calculate-monthly-allocation (annual-income uint))
  (if (<= annual-income INCOME-THRESHOLD)
    (var-get monthly-subsidy-rate)
    (let (
      (income-ratio (/ (* annual-income u100) INCOME-THRESHOLD))
      (reduction-factor (/ income-ratio u200)) ;; Gradual reduction
      (reduced-amount (- (var-get monthly-subsidy-rate) reduction-factor))
    )
      (if (>= reduced-amount MIN-MONTHLY-SUBSIDY)
        reduced-amount
        u0 ;; No subsidy if income too high
      )
    )
  )
)

;; Record transaction for audit trail
(define-private (record-transaction (beneficiary principal) (tx-type (string-ascii 30)) (amount uint) (description (string-ascii 100)))
  (let (
    (tx-id (+ (var-get transaction-counter) u1))
  )
    (var-set transaction-counter tx-id)
    (map-set transaction-history
      { transaction-id: tx-id }
      {
        beneficiary: beneficiary,
        transaction-type: tx-type,
        amount: amount,
        block-height: stacks-block-height,
        description: description
      }
    )
    tx-id
  )
)
