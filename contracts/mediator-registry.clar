
;; Mediatix Mediator Registry Contract
;; Manages mediator network, certifications, and performance tracking

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-INVALID-INPUT (err u400))
(define-constant ERR-ALREADY-EXISTS (err u409))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))
(define-constant ERR-NOT-CERTIFIED (err u410))
(define-constant ERR-INACTIVE-MEDIATOR (err u411))
(define-constant ERR-INVALID-RATING (err u412))

;; Certification levels
(define-constant CERT-BASIC u1)
(define-constant CERT-ADVANCED u2)
(define-constant CERT-EXPERT u3)
(define-constant CERT-MASTER u4)

;; Specialization categories
(define-constant SPEC-RESIDENTIAL u1)
(define-constant SPEC-BUSINESS u2)
(define-constant SPEC-COMMUNITY u3)
(define-constant SPEC-ONLINE u4)
(define-constant SPEC-FAMILY u5)
(define-constant SPEC-WORKPLACE u6)

;; Data variables
(define-data-var next-mediator-id uint u1)
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var registration-fee uint u500000) ;; 0.5 STX registration fee
(define-data-var certification-fee uint u2000000) ;; 2 STX certification fee
(define-data-var total-registered-mediators uint u0)
(define-data-var total-active-mediators uint u0)
(define-data-var total-registry-fees uint u0)

;; Mediator profiles
(define-map mediators
  { mediator: principal }
  {
    mediator-id: uint,
    name: (string-ascii 100),
    bio: (string-ascii 500),
    certification-level: uint,
    specializations: (list 6 uint),
    hourly-rate: uint,
    languages: (list 5 (string-ascii 20)),
    location: (string-ascii 100),
    availability: bool,
    is-active: bool,
    registered-at: uint,
    last-active: uint,
    total-cases: uint,
    successful-cases: uint,
    average-rating: uint,
    total-earnings: uint
  }
)

;; Certification records
(define-map certifications
  { mediator: principal, cert-type: uint }
  {
    issued-at: uint,
    expires-at: uint,
    issuer: principal,
    certificate-hash: (optional (buff 32)),
    is-valid: bool
  }
)

;; Training and education records
(define-map training-records
  { mediator: principal, training-id: uint }
  {
    training-name: (string-ascii 100),
    provider: (string-ascii 100),
    completion-date: uint,
    hours: uint,
    certificate-hash: (optional (buff 32)),
    verified: bool
  }
)

;; Training counter per mediator
(define-map mediator-training-count
  { mediator: principal }
  { count: uint }
)

;; Performance metrics
(define-map performance-metrics
  { mediator: principal }
  {
    response-time: uint,
    completion-rate: uint,
    client-satisfaction: uint,
    communication-score: uint,
    professionalism-score: uint,
    problem-solving-score: uint,
    last-updated: uint
  }
)

;; Case assignments and history
(define-map case-assignments
  { mediator: principal, case-id: uint }
  {
    assigned-at: uint,
    completed-at: (optional uint),
    outcome: (optional (string-ascii 50)),
    client-rating: (optional uint),
    client-feedback: (optional (string-ascii 200)),
    earnings: uint
  }
)

;; Availability calendar
(define-map availability-calendar
  { mediator: principal, date: uint }
  {
    available: bool,
    time-slots: (list 8 bool), ;; 8 time slots per day
    notes: (optional (string-ascii 100))
  }
)

;; Reviews and ratings
(define-map mediator-reviews
  { mediator: principal, review-id: uint }
  {
    reviewer: principal,
    case-id: uint,
    rating: uint,
    review-text: (string-ascii 300),
    review-date: uint,
    helpful-votes: uint,
    verified-client: bool
  }
)

;; Review counter per mediator
(define-map mediator-review-count
  { mediator: principal }
  { count: uint }
)

;; Earnings and withdrawal tracking
(define-map mediator-earnings
  { mediator: principal }
  {
    total-earned: uint,
    total-withdrawn: uint,
    pending-withdrawal: uint,
    last-withdrawal: uint
  }
)

;; Dispute history for mediators
(define-map mediator-disputes
  { mediator: principal, dispute-id: uint }
  {
    complainant: principal,
    complaint-type: (string-ascii 50),
    complaint-text: (string-ascii 400),
    filed-at: uint,
    resolved: bool,
    resolution: (optional (string-ascii 300))
  }
)

;; Public Functions

;; Register as a mediator
(define-public (register-mediator
  (name (string-ascii 100))
  (bio (string-ascii 500))
  (specializations (list 6 uint))
  (hourly-rate uint)
  (languages (list 5 (string-ascii 20)))
  (location (string-ascii 100))
)
  (let
    (
      (mediator-id (var-get next-mediator-id))
      (current-time stacks-block-height)
      (registration-fee-amount (var-get registration-fee))
    )
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len bio) u10) ERR-INVALID-INPUT)
    (asserts! (> hourly-rate u0) ERR-INVALID-INPUT)
    (asserts! (> (len location) u0) ERR-INVALID-INPUT)
    
    ;; Check if already registered
    (asserts! (is-none (map-get? mediators { mediator: tx-sender })) ERR-ALREADY-EXISTS)
    
    ;; Transfer registration fee
    (try! (stx-transfer? registration-fee-amount tx-sender (as-contract tx-sender)))
    
    ;; Create mediator profile
    (map-set mediators
      { mediator: tx-sender }
      {
        mediator-id: mediator-id,
        name: name,
        bio: bio,
        certification-level: CERT-BASIC,
        specializations: specializations,
        hourly-rate: hourly-rate,
        languages: languages,
        location: location,
        availability: true,
        is-active: true,
        registered-at: current-time,
        last-active: current-time,
        total-cases: u0,
        successful-cases: u0,
        average-rating: u0,
        total-earnings: u0
      }
    )
    
    ;; Initialize performance metrics
    (map-set performance-metrics
      { mediator: tx-sender }
      {
        response-time: u0,
        completion-rate: u0,
        client-satisfaction: u0,
        communication-score: u0,
        professionalism-score: u0,
        problem-solving-score: u0,
        last-updated: current-time
      }
    )
    
    ;; Initialize earnings tracking
    (map-set mediator-earnings
      { mediator: tx-sender }
      {
        total-earned: u0,
        total-withdrawn: u0,
        pending-withdrawal: u0,
        last-withdrawal: u0
      }
    )
    
    ;; Initialize counters
    (map-set mediator-training-count { mediator: tx-sender } { count: u0 })
    (map-set mediator-review-count { mediator: tx-sender } { count: u0 })
    
    ;; Update global counters
    (var-set next-mediator-id (+ mediator-id u1))
    (var-set total-registered-mediators (+ (var-get total-registered-mediators) u1))
    (var-set total-active-mediators (+ (var-get total-active-mediators) u1))
    (var-set total-registry-fees (+ (var-get total-registry-fees) registration-fee-amount))
    
    (ok mediator-id)
  )
)

;; Update mediator profile
(define-public (update-profile
  (bio (string-ascii 500))
  (hourly-rate uint)
  (languages (list 5 (string-ascii 20)))
  (location (string-ascii 100))
  (availability bool)
)
  (let
    (
      (mediator-data (unwrap! (map-get? mediators { mediator: tx-sender }) ERR-NOT-FOUND))
      (current-time stacks-block-height)
    )
    (asserts! (get is-active mediator-data) ERR-INACTIVE-MEDIATOR)
    
    (map-set mediators
      { mediator: tx-sender }
      (merge mediator-data {
        bio: bio,
        hourly-rate: hourly-rate,
        languages: languages,
        location: location,
        availability: availability,
        last-active: current-time
      })
    )
    
    (ok true)
  )
)

;; Add training record
(define-public (add-training
  (training-name (string-ascii 100))
  (provider (string-ascii 100))
  (completion-date uint)
  (hours uint)
  (certificate-hash (optional (buff 32)))
)
  (let
    (
      (mediator-data (unwrap! (map-get? mediators { mediator: tx-sender }) ERR-NOT-FOUND))
      (training-count (default-to { count: u0 } (map-get? mediator-training-count { mediator: tx-sender })))
      (training-id (+ (get count training-count) u1))
    )
    (asserts! (get is-active mediator-data) ERR-INACTIVE-MEDIATOR)
    (asserts! (> (len training-name) u0) ERR-INVALID-INPUT)
    (asserts! (> hours u0) ERR-INVALID-INPUT)
    
    ;; Record training
    (map-set training-records
      { mediator: tx-sender, training-id: training-id }
      {
        training-name: training-name,
        provider: provider,
        completion-date: completion-date,
        hours: hours,
        certificate-hash: certificate-hash,
        verified: false
      }
    )
    
    ;; Update training count
    (map-set mediator-training-count
      { mediator: tx-sender }
      { count: training-id }
    )
    
    (ok training-id)
  )
)

;; Apply for certification
(define-public (apply-certification (cert-type uint) (certificate-hash (optional (buff 32))))
  (let
    (
      (mediator-data (unwrap! (map-get? mediators { mediator: tx-sender }) ERR-NOT-FOUND))
      (current-time stacks-block-height)
      (cert-fee (var-get certification-fee))
      (expiry-time (+ current-time u525600)) ;; ~1 year
    )
    (asserts! (get is-active mediator-data) ERR-INACTIVE-MEDIATOR)
    (asserts! (and (>= cert-type u1) (<= cert-type u4)) ERR-INVALID-INPUT)
    
    ;; Check if already has this certification
    (asserts! (is-none (map-get? certifications { mediator: tx-sender, cert-type: cert-type })) ERR-ALREADY-EXISTS)
    
    ;; Transfer certification fee
    (try! (stx-transfer? cert-fee tx-sender (as-contract tx-sender)))
    
    ;; Create certification record (pending approval)
    (map-set certifications
      { mediator: tx-sender, cert-type: cert-type }
      {
        issued-at: current-time,
        expires-at: expiry-time,
        issuer: (var-get contract-admin),
        certificate-hash: certificate-hash,
        is-valid: false ;; Pending approval
      }
    )
    
    (ok true)
  )
)

;; Set availability for specific dates
(define-public (set-availability
  (date uint)
  (available bool)
  (time-slots (list 8 bool))
  (notes (optional (string-ascii 100)))
)
  (let
    (
      (mediator-data (unwrap! (map-get? mediators { mediator: tx-sender }) ERR-NOT-FOUND))
    )
    (asserts! (get is-active mediator-data) ERR-INACTIVE-MEDIATOR)
    
    (map-set availability-calendar
      { mediator: tx-sender, date: date }
      {
        available: available,
        time-slots: time-slots,
        notes: notes
      }
    )
    
    (ok true)
  )
)

;; Record case assignment
(define-public (record-case-assignment
  (case-id uint)
  (outcome (string-ascii 50))
  (client-rating uint)
  (client-feedback (optional (string-ascii 200)))
  (earnings uint)
)
  (let
    (
      (mediator-data (unwrap! (map-get? mediators { mediator: tx-sender }) ERR-NOT-FOUND))
      (earnings-data (unwrap! (map-get? mediator-earnings { mediator: tx-sender }) ERR-NOT-FOUND))
      (current-time stacks-block-height)
    )
    (asserts! (get is-active mediator-data) ERR-INACTIVE-MEDIATOR)
    (asserts! (and (>= client-rating u1) (<= client-rating u5)) ERR-INVALID-RATING)
    
    ;; Record assignment completion
    (map-set case-assignments
      { mediator: tx-sender, case-id: case-id }
      {
        assigned-at: (get last-active mediator-data),
        completed-at: (some current-time),
        outcome: (some outcome),
        client-rating: (some client-rating),
        client-feedback: client-feedback,
        earnings: earnings
      }
    )
    
    ;; Update mediator statistics
    (let
      (
        (new-total-cases (+ (get total-cases mediator-data) u1))
        (new-successful-cases (if (or (is-eq outcome "agreement") (is-eq outcome "partial"))
                                 (+ (get successful-cases mediator-data) u1)
                                 (get successful-cases mediator-data)))
        (current-total-rating (* (get average-rating mediator-data) (get total-cases mediator-data)))
        (new-average-rating (if (> new-total-cases u0)
                              (/ (+ current-total-rating client-rating) new-total-cases)
                              u0))
      )
      (map-set mediators
        { mediator: tx-sender }
        (merge mediator-data {
          total-cases: new-total-cases,
          successful-cases: new-successful-cases,
          average-rating: new-average-rating,
          total-earnings: (+ (get total-earnings mediator-data) earnings),
          last-active: current-time
        })
      )
    )
    
    ;; Update earnings
    (map-set mediator-earnings
      { mediator: tx-sender }
      (merge earnings-data {
        total-earned: (+ (get total-earned earnings-data) earnings),
        pending-withdrawal: (+ (get pending-withdrawal earnings-data) earnings)
      })
    )
    
    (ok true)
  )
)

;; Withdraw earned fees
(define-public (withdraw-earnings (amount uint))
  (let
    (
      (mediator-data (unwrap! (map-get? mediators { mediator: tx-sender }) ERR-NOT-FOUND))
      (earnings-data (unwrap! (map-get? mediator-earnings { mediator: tx-sender }) ERR-NOT-FOUND))
      (current-time stacks-block-height)
    )
    (asserts! (get is-active mediator-data) ERR-INACTIVE-MEDIATOR)
    (asserts! (<= amount (get pending-withdrawal earnings-data)) ERR-INSUFFICIENT-FUNDS)
    (asserts! (> amount u0) ERR-INVALID-INPUT)
    
    ;; Transfer earnings to mediator
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    ;; Update earnings record
    (map-set mediator-earnings
      { mediator: tx-sender }
      (merge earnings-data {
        total-withdrawn: (+ (get total-withdrawn earnings-data) amount),
        pending-withdrawal: (- (get pending-withdrawal earnings-data) amount),
        last-withdrawal: current-time
      })
    )
    
    (ok amount)
  )
)

;; Read-Only Functions

;; Get mediator profile
(define-read-only (get-mediator (mediator principal))
  (map-get? mediators { mediator: mediator })
)

;; Get certification
(define-read-only (get-certification (mediator principal) (cert-type uint))
  (map-get? certifications { mediator: mediator, cert-type: cert-type })
)

;; Get training record
(define-read-only (get-training (mediator principal) (training-id uint))
  (map-get? training-records { mediator: mediator, training-id: training-id })
)

;; Get performance metrics
(define-read-only (get-performance-metrics (mediator principal))
  (map-get? performance-metrics { mediator: mediator })
)

;; Get availability for date
(define-read-only (get-availability (mediator principal) (date uint))
  (map-get? availability-calendar { mediator: mediator, date: date })
)

;; Get case assignment
(define-read-only (get-case-assignment (mediator principal) (case-id uint))
  (map-get? case-assignments { mediator: mediator, case-id: case-id })
)

;; Get earnings info
(define-read-only (get-earnings (mediator principal))
  (map-get? mediator-earnings { mediator: mediator })
)

;; Get training count
(define-read-only (get-training-count (mediator principal))
  (default-to u0 (get count (map-get? mediator-training-count { mediator: mediator })))
)

;; Get review count
(define-read-only (get-review-count (mediator principal))
  (default-to u0 (get count (map-get? mediator-review-count { mediator: mediator })))
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-registered: (var-get total-registered-mediators),
    total-active: (var-get total-active-mediators),
    registry-fees-collected: (var-get total-registry-fees),
    next-mediator-id: (var-get next-mediator-id)
  }
)

;; Admin Functions

;; Approve certification (admin only)
(define-public (approve-certification (mediator principal) (cert-type uint))
  (let
    (
      (cert-data (unwrap! (map-get? certifications { mediator: mediator, cert-type: cert-type }) ERR-NOT-FOUND))
      (mediator-data (unwrap! (map-get? mediators { mediator: mediator }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
    
    ;; Mark certification as valid
    (map-set certifications
      { mediator: mediator, cert-type: cert-type }
      (merge cert-data { is-valid: true })
    )
    
    ;; Update mediator certification level
    (if (> cert-type (get certification-level mediator-data))
      (map-set mediators
        { mediator: mediator }
        (merge mediator-data { certification-level: cert-type })
      )
      true
    )
    
    (ok true)
  )
)

;; Verify training (admin only)
(define-public (verify-training (mediator principal) (training-id uint))
  (let
    (
      (training-data (unwrap! (map-get? training-records { mediator: mediator, training-id: training-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
    
    (map-set training-records
      { mediator: mediator, training-id: training-id }
      (merge training-data { verified: true })
    )
    
    (ok true)
  )
)

;; Suspend mediator (admin only)
(define-public (suspend-mediator (mediator principal) (reason (string-ascii 200)))
  (let
    (
      (mediator-data (unwrap! (map-get? mediators { mediator: mediator }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
    
    (map-set mediators
      { mediator: mediator }
      (merge mediator-data {
        is-active: false,
        availability: false
      })
    )
    
    ;; Update active mediators count
    (var-set total-active-mediators (- (var-get total-active-mediators) u1))
    
    (ok true)
  )
)

;; Update registration fee (admin only)
(define-public (update-registration-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
    (var-set registration-fee new-fee)
    (ok true)
  )
)

