;; ===========================================
;; GAS PAYMENT PROCESSOR SMART CONTRACT
;; ===========================================
;; This contract handles voucher generation, payment processing,
;; merchant management, and transaction validation for the GasAid system.
;; Provides secure and efficient gas purchase processing.

;; Error codes for consistent error handling
(define-constant ERR-OWNER-ONLY (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-INVALID-AMOUNT (err u203))
(define-constant ERR-INSUFFICIENT-BALANCE (err u204))
(define-constant ERR-INVALID-VOUCHER (err u205))
(define-constant ERR-VOUCHER-EXPIRED (err u206))
(define-constant ERR-VOUCHER-USED (err u207))
(define-constant ERR-UNAUTHORIZED-MERCHANT (err u208))
(define-constant ERR-INVALID-INPUT (err u209))
(define-constant ERR-MERCHANT-INACTIVE (err u210))
(define-constant ERR-TRANSACTION-LIMIT (err u211))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-VOUCHER-AMOUNT u20000)    ;; $200 max per voucher
(define-constant MIN-VOUCHER-AMOUNT u500)      ;; $5 minimum per voucher
(define-constant VOUCHER-EXPIRY-BLOCKS u1008)  ;; ~1 week expiry
(define-constant MAX-DAILY-TRANSACTIONS u5)    ;; Max transactions per day per beneficiary
(define-constant MAX-MERCHANT-NAME u100)
(define-constant MAX-LOCATION-LENGTH u200)

;; Data variables for system state
(define-data-var total-merchants uint u0)
(define-data-var total-vouchers-generated uint u0)
(define-data-var total-vouchers-redeemed uint u0)
(define-data-var total-transactions-processed uint u0)
(define-data-var total-gas-subsidies-used uint u0)
(define-data-var system-processing-fee uint u50) ;; $0.50 processing fee

;; Voucher data structure
(define-map vouchers
  { voucher-id: uint }
  {
    beneficiary: principal,
    merchant: principal,
    amount: uint,
    subsidy-amount: uint,
    cash-amount: uint,
    generation-block: uint,
    expiry-block: uint,
    status: (string-ascii 20),
    redemption-block: (optional uint),
    transaction-hash: (optional (buff 32))
  }
)

;; Merchant data structure
(define-map merchants
  { merchant-id: principal }
  {
    name: (string-ascii 100),
    location: (string-ascii 200),
    registration-block: uint,
    verification-status: bool,
    active-status: bool,
    total-transactions: uint,
    total-volume: uint,
    last-transaction-block: uint,
    merchant-type: (string-ascii 30)
  }
)

;; Transaction records for comprehensive tracking
(define-map transactions
  { transaction-id: uint }
  {
    voucher-id: uint,
    beneficiary: principal,
    merchant: principal,
    total-amount: uint,
    subsidy-used: uint,
    cash-paid: uint,
    processing-fee: uint,
    transaction-block: uint,
    gas-price-per-liter: uint,
    liters-purchased: uint,
    status: (string-ascii 20)
  }
)

;; Daily transaction limits tracking
(define-map daily-transaction-counts
  { beneficiary: principal, day: uint }
  { count: uint, total-amount: uint }
)

;; Counter variables for unique IDs
(define-data-var voucher-counter uint u0)
(define-data-var transaction-counter uint u0)

;; ===========================================
;; PUBLIC FUNCTIONS - MERCHANT MANAGEMENT
;; ===========================================

;; Register a new gas station merchant
(define-public (register-merchant (name (string-ascii 100)) (location (string-ascii 200)) (merchant-type (string-ascii 30)))
  (let (
    (merchant-principal tx-sender)
  )
    ;; Input validation
    (asserts! (>= (len name) u1) ERR-INVALID-INPUT)
    (asserts! (<= (len name) MAX-MERCHANT-NAME) ERR-INVALID-INPUT)
    (asserts! (>= (len location) u1) ERR-INVALID-INPUT)
    (asserts! (<= (len location) MAX-LOCATION-LENGTH) ERR-INVALID-INPUT)
    
    ;; Check if merchant already exists
    (asserts! (is-none (map-get? merchants { merchant-id: merchant-principal })) ERR-ALREADY-EXISTS)
    
    ;; Create merchant record
    (map-set merchants
      { merchant-id: merchant-principal }
      {
        name: name,
        location: location,
        registration-block: stacks-block-height,
        verification-status: false,
        active-status: true,
        total-transactions: u0,
        total-volume: u0,
        last-transaction-block: u0,
        merchant-type: merchant-type
      }
    )
    
    ;; Update system counters
    (var-set total-merchants (+ (var-get total-merchants) u1))
    
    (ok merchant-principal)
  )
)

;; Verify merchant status (admin only)
(define-public (verify-merchant (merchant principal) (approved bool))
  (begin
    ;; Only contract owner can verify merchants
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    (let (
      (existing-merchant (unwrap! (map-get? merchants { merchant-id: merchant }) ERR-NOT-FOUND))
    )
      ;; Update verification status
      (map-set merchants
        { merchant-id: merchant }
        (merge existing-merchant { verification-status: approved })
      )
      
      (ok approved)
    )
  )
)

;; ===========================================
;; VOUCHER MANAGEMENT FUNCTIONS
;; ===========================================

;; Generate a gas purchase voucher
(define-public (generate-voucher (merchant principal) (requested-amount uint) (gas-price-per-liter uint))
  (let (
    (beneficiary-principal tx-sender)
    (voucher-id (+ (var-get voucher-counter) u1))
    (current-day (/ stacks-block-height u144)) ;; Approximate daily blocks
  )
    ;; Input validation
    (asserts! (>= requested-amount MIN-VOUCHER-AMOUNT) ERR-INVALID-AMOUNT)
    (asserts! (<= requested-amount MAX-VOUCHER-AMOUNT) ERR-INVALID-AMOUNT)
    (asserts! (> gas-price-per-liter u0) ERR-INVALID-INPUT)
    
    ;; Check merchant exists and is verified
    (let (
      (merchant-data (unwrap! (map-get? merchants { merchant-id: merchant }) ERR-NOT-FOUND))
    )
      (asserts! (get verification-status merchant-data) ERR-UNAUTHORIZED-MERCHANT)
      (asserts! (get active-status merchant-data) ERR-MERCHANT-INACTIVE)
      
      ;; Check daily transaction limits
      (let (
        (daily-data (default-to { count: u0, total-amount: u0 } 
          (map-get? daily-transaction-counts { beneficiary: beneficiary-principal, day: current-day })))
      )
        (asserts! (< (get count daily-data) MAX-DAILY-TRANSACTIONS) ERR-TRANSACTION-LIMIT)
        
        ;; Calculate subsidy and cash amounts
        (let (
          (subsidy-amount (calculate-subsidy-amount beneficiary-principal requested-amount))
          (cash-amount (- requested-amount subsidy-amount))
          (expiry-block (+ stacks-block-height VOUCHER-EXPIRY-BLOCKS))
        )
          ;; Create voucher record
          (map-set vouchers
            { voucher-id: voucher-id }
            {
              beneficiary: beneficiary-principal,
              merchant: merchant,
              amount: requested-amount,
              subsidy-amount: subsidy-amount,
              cash-amount: cash-amount,
              generation-block: stacks-block-height,
              expiry-block: expiry-block,
              status: "GENERATED",
              redemption-block: none,
              transaction-hash: none
            }
          )
          
          ;; Update counters
          (var-set voucher-counter voucher-id)
          (var-set total-vouchers-generated (+ (var-get total-vouchers-generated) u1))
          
          (ok voucher-id)
        )
      )
    )
  )
)

;; Validate voucher before processing payment
(define-public (validate-voucher (voucher-id uint))
  (let (
    (voucher-data (unwrap! (map-get? vouchers { voucher-id: voucher-id }) ERR-NOT-FOUND))
  )
    ;; Check voucher status
    (asserts! (is-eq (get status voucher-data) "GENERATED") ERR-VOUCHER-USED)
    
    ;; Check expiry
    (asserts! (< stacks-block-height (get expiry-block voucher-data)) ERR-VOUCHER-EXPIRED)
    
    ;; Only merchant or beneficiary can validate
    (asserts! (or 
      (is-eq tx-sender (get merchant voucher-data))
      (is-eq tx-sender (get beneficiary voucher-data))
    ) ERR-INVALID-VOUCHER)
    
    (ok voucher-data)
  )
)

;; ===========================================
;; PAYMENT PROCESSING FUNCTIONS
;; ===========================================

;; Process gas purchase payment
(define-public (process-payment (voucher-id uint) (actual-amount uint) (gas-price-per-liter uint))
  (let (
    (merchant-principal tx-sender)
    (voucher-data-result (validate-voucher voucher-id))
  )
    ;; First check if voucher validation succeeded
    (match voucher-data-result
      success-data 
      (let (
        (voucher-data success-data)
        (transaction-id (+ (var-get transaction-counter) u1))
        (current-day (/ stacks-block-height u144))
      )
        ;; Verify merchant is authorized for this voucher
        (asserts! (is-eq merchant-principal (get merchant voucher-data)) ERR-UNAUTHORIZED-MERCHANT)
        
        ;; Validate amount doesn't exceed voucher amount
        (asserts! (<= actual-amount (get amount voucher-data)) ERR-INVALID-AMOUNT)
        (asserts! (>= actual-amount MIN-VOUCHER-AMOUNT) ERR-INVALID-AMOUNT)
        
        (let (
          (beneficiary (get beneficiary voucher-data))
          (subsidy-to-use (min (get subsidy-amount voucher-data) actual-amount))
          (cash-required (- actual-amount subsidy-to-use))
          (processing-fee (var-get system-processing-fee))
          (liters-purchased (/ actual-amount gas-price-per-liter))
        )
          ;; Deduct subsidy from beneficiary balance via registry contract
          ;; Note: In a real implementation, this would be a cross-contract call
          ;; For this demo, we'll simulate the balance deduction
          
          ;; Update voucher status
          (map-set vouchers
            { voucher-id: voucher-id }
            (merge voucher-data {
              status: "REDEEMED",
              redemption-block: (some stacks-block-height)
            })
          )
          
          ;; Create transaction record
          (map-set transactions
            { transaction-id: transaction-id }
            {
              voucher-id: voucher-id,
              beneficiary: beneficiary,
              merchant: merchant-principal,
              total-amount: actual-amount,
              subsidy-used: subsidy-to-use,
              cash-paid: cash-required,
              processing-fee: processing-fee,
              transaction-block: stacks-block-height,
              gas-price-per-liter: gas-price-per-liter,
              liters-purchased: liters-purchased,
              status: "COMPLETED"
            }
          )
          
          ;; Update daily transaction counts
          (let (
            (daily-data (default-to { count: u0, total-amount: u0 } 
              (map-get? daily-transaction-counts { beneficiary: beneficiary, day: current-day })))
          )
            (map-set daily-transaction-counts
              { beneficiary: beneficiary, day: current-day }
              {
                count: (+ (get count daily-data) u1),
                total-amount: (+ (get total-amount daily-data) actual-amount)
              }
            )
          )
          
          ;; Update merchant statistics
          (let (
            (merchant-data (unwrap! (map-get? merchants { merchant-id: merchant-principal }) ERR-NOT-FOUND))
          )
            (map-set merchants
              { merchant-id: merchant-principal }
              (merge merchant-data {
                total-transactions: (+ (get total-transactions merchant-data) u1),
                total-volume: (+ (get total-volume merchant-data) actual-amount),
                last-transaction-block: stacks-block-height
              })
            )
          )
          
          ;; Update system counters
          (var-set transaction-counter transaction-id)
          (var-set total-vouchers-redeemed (+ (var-get total-vouchers-redeemed) u1))
          (var-set total-transactions-processed (+ (var-get total-transactions-processed) u1))
          (var-set total-gas-subsidies-used (+ (var-get total-gas-subsidies-used) subsidy-to-use))
          
          (ok {
            transaction-id: transaction-id,
            subsidy-used: subsidy-to-use,
            cash-required: cash-required,
            liters-purchased: liters-purchased
          })
        )
      )
      ;; Error case - validation failed
      error-code (err error-code)
    )
  )
)

;; Redeem voucher (alternative to process-payment for simpler workflows)
(define-public (redeem-voucher (voucher-id uint))
  (let (
    (voucher-data-result (validate-voucher voucher-id))
  )
    ;; Check if voucher validation succeeded
    (match voucher-data-result
      success-data
      (begin
        ;; Only beneficiary can redeem their own voucher
        (asserts! (is-eq tx-sender (get beneficiary success-data)) ERR-INVALID-VOUCHER)
        
        ;; Mark voucher as redeemed
        (map-set vouchers
          { voucher-id: voucher-id }
          (merge success-data {
            status: "REDEEMED",
            redemption-block: (some stacks-block-height)
          })
        )
        
        (var-set total-vouchers-redeemed (+ (var-get total-vouchers-redeemed) u1))
        
        (ok true)
      )
      ;; Error case - validation failed
      error-code (err error-code)
    )
  )
)

;; ===========================================
;; READ-ONLY FUNCTIONS
;; ===========================================

;; Get voucher details
(define-read-only (get-voucher-details (voucher-id uint))
  (map-get? vouchers { voucher-id: voucher-id })
)

;; Get merchant information
(define-read-only (get-merchant-info (merchant principal))
  (map-get? merchants { merchant-id: merchant })
)

;; Get transaction details
(define-read-only (get-transaction-details (transaction-id uint))
  (map-get? transactions { transaction-id: transaction-id })
)

;; Get transaction history for a beneficiary
(define-read-only (get-beneficiary-transactions (beneficiary principal))
  ;; Note: In a real implementation, this would iterate through transactions
  ;; For simplicity, returning total transactions count
  (var-get total-transactions-processed)
)

;; Calculate subsidy amount for a purchase
(define-read-only (calculate-subsidy-amount (beneficiary principal) (requested-amount uint))
  ;; Simplified calculation - in real implementation would check registry contract
  ;; Assuming 75% subsidy coverage up to available balance
  (let (
    (max-subsidy (/ (* requested-amount u75) u100)) ;; 75% coverage
    (processing-fee (var-get system-processing-fee))
  )
    (if (>= max-subsidy processing-fee)
      (- max-subsidy processing-fee)
      u0
    )
  )
)

;; Get system processing statistics
(define-read-only (get-processing-stats)
  {
    total-merchants: (var-get total-merchants),
    total-vouchers-generated: (var-get total-vouchers-generated),
    total-vouchers-redeemed: (var-get total-vouchers-redeemed),
    total-transactions: (var-get total-transactions-processed),
    total-subsidies-used: (var-get total-gas-subsidies-used),
    processing-fee: (var-get system-processing-fee)
  }
)

;; Get daily transaction count for beneficiary
(define-read-only (get-daily-transaction-count (beneficiary principal) (day uint))
  (default-to { count: u0, total-amount: u0 }
    (map-get? daily-transaction-counts { beneficiary: beneficiary, day: day })
  )
)

;; Check if merchant is verified and active
(define-read-only (is-merchant-active (merchant principal))
  (match (map-get? merchants { merchant-id: merchant })
    merchant-data (and 
      (get verification-status merchant-data)
      (get active-status merchant-data)
    )
    false
  )
)

;; ===========================================
;; PRIVATE HELPER FUNCTIONS
;; ===========================================

;; Calculate minimum value between two numbers
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)

;; Calculate maximum value between two numbers
(define-private (max (a uint) (b uint))
  (if (>= a b) a b)
)

;; Validate gas price reasonableness (anti-fraud measure)
(define-private (is-valid-gas-price (price-per-liter uint))
  (and 
    (>= price-per-liter u50)    ;; Minimum $0.50 per liter
    (<= price-per-liter u500)   ;; Maximum $5.00 per liter
  )
)
