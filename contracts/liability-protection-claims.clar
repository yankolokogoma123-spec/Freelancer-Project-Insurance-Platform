;; Liability Protection Claims Contract
;; Automated coverage for freelancers facing client disputes and project delivery issues
;; Provides comprehensive insurance policy management and automated claims processing

;; Define constants for contract functionality
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-POLICY-NOT-FOUND (err u201))
(define-constant ERR-CLAIM-NOT-FOUND (err u202))
(define-constant ERR-INSUFFICIENT-COVERAGE (err u203))
(define-constant ERR-POLICY-EXPIRED (err u204))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u205))
(define-constant ERR-INVALID-PREMIUM (err u206))
(define-constant ERR-INVALID-COVERAGE-AMOUNT (err u207))
(define-constant ERR-CLAIM-PERIOD-EXPIRED (err u208))
(define-constant ERR-INVALID-CLAIM-AMOUNT (err u209))
(define-constant ERR-POLICY-NOT-ACTIVE (err u210))

;; Policy status constants
(define-constant POLICY-ACTIVE "active")
(define-constant POLICY-EXPIRED "expired")
(define-constant POLICY-SUSPENDED "suspended")
(define-constant POLICY-CANCELLED "cancelled")

;; Claim status constants
(define-constant CLAIM-PENDING "pending")
(define-constant CLAIM-APPROVED "approved")
(define-constant CLAIM-DENIED "denied")
(define-constant CLAIM-PAID "paid")

;; Insurance policy data structure
(define-map insurance-policies
  { policy-id: uint }
  {
    freelancer: principal,
    policy-type: (string-ascii 32),
    coverage-amount: uint,
    premium-amount: uint,
    deductible: uint,
    start-date: uint,
    end-date: uint,
    status: (string-ascii 16),
    performance-score: uint,
    risk-rating: (string-ascii 16),
    created-at: uint,
    last-updated: uint
  }
)

;; Claims tracking system
(define-map insurance-claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    project-id: uint,
    claim-type: (string-ascii 32),
    claim-amount: uint,
    description: (string-ascii 512),
    evidence-hash: (optional (string-ascii 64)),
    status: (string-ascii 16),
    filed-date: uint,
    processed-date: (optional uint),
    payout-amount: uint,
    assessor-notes: (optional (string-ascii 256)),
    created-at: uint
  }
)

;; Premium payment history
(define-map premium-payments
  { policy-id: uint, payment-id: uint }
  {
    amount: uint,
    payment-date: uint,
    period-start: uint,
    period-end: uint,
    status: (string-ascii 16),
    late-fee: uint
  }
)

;; Dispute resolution records
(define-map dispute-resolutions
  { dispute-id: uint }
  {
    claim-id: uint,
    freelancer: principal,
    client: principal,
    dispute-type: (string-ascii 32),
    description: (string-ascii 512),
    resolution: (optional (string-ascii 512)),
    mediator: (optional principal),
    resolution-date: (optional uint),
    status: (string-ascii 16),
    created-at: uint
  }
)

;; Coverage rules and risk assessment
(define-map coverage-rules
  { rule-type: (string-ascii 32) }
  {
    max-coverage: uint,
    base-premium-rate: uint,
    risk-multiplier: uint,
    deductible-percentage: uint,
    coverage-period-days: uint
  }
)

;; Counter variables for unique IDs
(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var next-dispute-id uint u1)

;; Contract balance for payouts
(define-data-var insurance-pool uint u0)

;; Policy creation function
(define-public (create-insurance-policy
    (policy-type (string-ascii 32))
    (coverage-amount uint)
    (premium-amount uint)
    (deductible uint)
    (coverage-period-days uint)
    (performance-score uint))
  (let
    (
      (policy-id (var-get next-policy-id))
      (current-time burn-block-height)
      (end-date (+ current-time coverage-period-days))
      (risk-rating (calculate-risk-rating performance-score))
    )
    ;; Validate input parameters
    (asserts! (> coverage-amount u0) ERR-INVALID-COVERAGE-AMOUNT)
    (asserts! (> premium-amount u0) ERR-INVALID-PREMIUM)
    (asserts! (> coverage-period-days u0) ERR-UNAUTHORIZED)
    (asserts! (<= performance-score u100) ERR-UNAUTHORIZED)
    
    ;; Create new insurance policy
    (map-set insurance-policies
      {policy-id: policy-id}
      {
        freelancer: tx-sender,
        policy-type: policy-type,
        coverage-amount: coverage-amount,
        premium-amount: premium-amount,
        deductible: deductible,
        start-date: current-time,
        end-date: end-date,
        status: POLICY-ACTIVE,
        performance-score: performance-score,
        risk-rating: risk-rating,
        created-at: current-time,
        last-updated: current-time
      }
    )
    
    ;; Update policy counter
    (var-set next-policy-id (+ policy-id u1))
    
    ;; Add premium to insurance pool
    (var-set insurance-pool (+ (var-get insurance-pool) premium-amount))
    
    (ok policy-id)
  )
)

;; Claims filing function
(define-public (file-insurance-claim
    (policy-id uint)
    (project-id uint)
    (claim-type (string-ascii 32))
    (claim-amount uint)
    (description (string-ascii 512))
    (evidence-hash (optional (string-ascii 64))))
  (let
    (
      (claim-id (var-get next-claim-id))
      (policy-data (unwrap! (map-get? insurance-policies {policy-id: policy-id}) ERR-POLICY-NOT-FOUND))
      (current-time burn-block-height)
    )
    ;; Verify policy ownership and status
    (asserts! (is-eq tx-sender (get freelancer policy-data)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status policy-data) POLICY-ACTIVE) ERR-POLICY-NOT-ACTIVE)
    (asserts! (> (get end-date policy-data) current-time) ERR-POLICY-EXPIRED)
    
    ;; Validate claim amount against coverage
    (asserts! (<= claim-amount (get coverage-amount policy-data)) ERR-INSUFFICIENT-COVERAGE)
    (asserts! (> claim-amount u0) ERR-INVALID-CLAIM-AMOUNT)
    
    ;; Create new claim record
    (map-set insurance-claims
      {claim-id: claim-id}
      {
        policy-id: policy-id,
        claimant: tx-sender,
        project-id: project-id,
        claim-type: claim-type,
        claim-amount: claim-amount,
        description: description,
        evidence-hash: evidence-hash,
        status: CLAIM-PENDING,
        filed-date: current-time,
        processed-date: none,
        payout-amount: u0,
        assessor-notes: none,
        created-at: current-time
      }
    )
    
    ;; Update claim counter
    (var-set next-claim-id (+ claim-id u1))
    
    (ok claim-id)
  )
)

;; Claims processing function (admin only)
(define-public (process-claim
    (claim-id uint)
    (approved bool)
    (payout-amount uint)
    (assessor-notes (string-ascii 256)))
  (let
    (
      (claim-data (unwrap! (map-get? insurance-claims {claim-id: claim-id}) ERR-CLAIM-NOT-FOUND))
      (policy-data (unwrap! (map-get? insurance-policies {policy-id: (get policy-id claim-data)}) ERR-POLICY-NOT-FOUND))
      (current-time burn-block-height)
    )
    ;; Only contract owner can process claims
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status claim-data) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
    
    ;; Validate payout amount
    (if approved
      (begin
        (asserts! (<= payout-amount (get claim-amount claim-data)) ERR-INVALID-CLAIM-AMOUNT)
        (asserts! (>= payout-amount (get deductible policy-data)) ERR-INVALID-CLAIM-AMOUNT)
        (asserts! (<= payout-amount (var-get insurance-pool)) ERR-INSUFFICIENT-COVERAGE)
      )
      (asserts! (is-eq payout-amount u0) ERR-INVALID-CLAIM-AMOUNT)
    )
    
    ;; Update claim record
    (map-set insurance-claims
      {claim-id: claim-id}
      (merge claim-data {
        status: (if approved CLAIM-APPROVED CLAIM-DENIED),
        processed-date: (some current-time),
        payout-amount: payout-amount,
        assessor-notes: (some assessor-notes)
      })
    )
    
    ;; Process payout if approved
    (if approved
      (begin
        ;; Deduct from insurance pool
        (var-set insurance-pool (- (var-get insurance-pool) payout-amount))
        ;; In a real implementation, this would transfer funds to the claimant
        (ok true)
      )
      (ok true)
    )
  )
)

;; Premium payment function
(define-public (pay-premium
    (policy-id uint)
    (payment-amount uint)
    (period-start uint)
    (period-end uint))
  (let
    (
      (payment-id (var-get next-payment-id))
      (policy-data (unwrap! (map-get? insurance-policies {policy-id: policy-id}) ERR-POLICY-NOT-FOUND))
      (current-time burn-block-height)
    )
    ;; Verify policy ownership
    (asserts! (is-eq tx-sender (get freelancer policy-data)) ERR-UNAUTHORIZED)
    (asserts! (>= payment-amount (get premium-amount policy-data)) ERR-INVALID-PREMIUM)
    
    ;; Record premium payment
    (map-set premium-payments
      {policy-id: policy-id, payment-id: payment-id}
      {
        amount: payment-amount,
        payment-date: current-time,
        period-start: period-start,
        period-end: period-end,
        status: "paid",
        late-fee: u0
      }
    )
    
    ;; Update payment counter
    (var-set next-payment-id (+ payment-id u1))
    
    ;; Add to insurance pool
    (var-set insurance-pool (+ (var-get insurance-pool) payment-amount))
    
    (ok payment-id)
  )
)

;; Dispute initiation function
(define-public (initiate-dispute
    (claim-id uint)
    (client principal)
    (dispute-type (string-ascii 32))
    (description (string-ascii 512)))
  (let
    (
      (dispute-id (var-get next-dispute-id))
      (claim-data (unwrap! (map-get? insurance-claims {claim-id: claim-id}) ERR-CLAIM-NOT-FOUND))
      (current-time burn-block-height)
    )
    ;; Verify claim ownership
    (asserts! (is-eq tx-sender (get claimant claim-data)) ERR-UNAUTHORIZED)
    
    ;; Create dispute record
    (map-set dispute-resolutions
      {dispute-id: dispute-id}
      {
        claim-id: claim-id,
        freelancer: tx-sender,
        client: client,
        dispute-type: dispute-type,
        description: description,
        resolution: none,
        mediator: none,
        resolution-date: none,
        status: "open",
        created-at: current-time
      }
    )
    
    ;; Update dispute counter
    (var-set next-dispute-id (+ dispute-id u1))
    
    (ok dispute-id)
  )
)

;; Policy renewal function
(define-public (renew-policy
    (policy-id uint)
    (new-coverage-amount uint)
    (new-premium-amount uint)
    (extension-days uint))
  (let
    (
      (policy-data (unwrap! (map-get? insurance-policies {policy-id: policy-id}) ERR-POLICY-NOT-FOUND))
      (current-time burn-block-height)
      (new-end-date (+ (get end-date policy-data) extension-days))
    )
    ;; Verify policy ownership
    (asserts! (is-eq tx-sender (get freelancer policy-data)) ERR-UNAUTHORIZED)
    (asserts! (> new-coverage-amount u0) ERR-INVALID-COVERAGE-AMOUNT)
    (asserts! (> new-premium-amount u0) ERR-INVALID-PREMIUM)
    
    ;; Update policy with new terms
    (map-set insurance-policies
      {policy-id: policy-id}
      (merge policy-data {
        coverage-amount: new-coverage-amount,
        premium-amount: new-premium-amount,
        end-date: new-end-date,
        last-updated: current-time
      })
    )
    
    ;; Add renewal premium to pool
    (var-set insurance-pool (+ (var-get insurance-pool) new-premium-amount))
    
    (ok true)
  )
)

;; Helper function to calculate risk rating
(define-private (calculate-risk-rating (performance-score uint))
  (if (>= performance-score u90)
    "low"
    (if (>= performance-score u70)
      "medium"
      "high"
    )
  )
)

;; Helper function to validate claim eligibility
(define-private (validate-claim-eligibility (policy-id uint) (claim-amount uint))
  (let
    (
      (policy-data (map-get? insurance-policies {policy-id: policy-id}))
    )
    (match policy-data
      some-policy
        (and
          (is-eq (get status some-policy) POLICY-ACTIVE)
          (> (get end-date some-policy) burn-block-height)
          (<= claim-amount (get coverage-amount some-policy))
        )
      false
    )
  )
)

;; Helper function to calculate adjusted payout
(define-private (calculate-payout (claim-amount uint) (deductible uint))
  (if (> claim-amount deductible)
    (- claim-amount deductible)
    u0
  )
)

;; Read-only functions for data retrieval

;; Get policy information
(define-read-only (get-policy (policy-id uint))
  (map-get? insurance-policies {policy-id: policy-id})
)

;; Get claim information
(define-read-only (get-claim (claim-id uint))
  (map-get? insurance-claims {claim-id: claim-id})
)

;; Get payment information
(define-read-only (get-payment (policy-id uint) (payment-id uint))
  (map-get? premium-payments {policy-id: policy-id, payment-id: payment-id})
)

;; Get dispute information
(define-read-only (get-dispute (dispute-id uint))
  (map-get? dispute-resolutions {dispute-id: dispute-id})
)

;; Get coverage rules
(define-read-only (get-coverage-rules (rule-type (string-ascii 32)))
  (map-get? coverage-rules {rule-type: rule-type})
)

;; Get insurance pool balance
(define-read-only (get-insurance-pool-balance)
  (var-get insurance-pool)
)

;; Get policy status
(define-read-only (get-policy-status (policy-id uint))
  (let
    (
      (policy-data (map-get? insurance-policies {policy-id: policy-id}))
    )
    (match policy-data
      some-policy (some (get status some-policy))
      none
    )
  )
)

;; Get next IDs
(define-read-only (get-next-policy-id)
  (var-get next-policy-id)
)

(define-read-only (get-next-claim-id)
  (var-get next-claim-id)
)

(define-read-only (get-next-payment-id)
  (var-get next-payment-id)
)

(define-read-only (get-next-dispute-id)
  (var-get next-dispute-id)
)

