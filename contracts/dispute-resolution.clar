
;; Mediatix Dispute Resolution Contract
;; Core mediation functionality for transparent community dispute resolution

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-INVALID-INPUT (err u400))
(define-constant ERR-ALREADY-EXISTS (err u409))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))
(define-constant ERR-CASE-NOT-OPEN (err u410))
(define-constant ERR-INVALID-STATUS (err u411))
(define-constant ERR-NOT-SELECTED (err u412))
(define-constant ERR-DEADLINE-PASSED (err u413))

;; Case status constants
(define-constant STATUS-OPEN u0)
(define-constant STATUS-BIDDING u1)
(define-constant STATUS-IN-PROGRESS u2)
(define-constant STATUS-RESOLVED u3)
(define-constant STATUS-ESCALATED u4)
(define-constant STATUS-CANCELLED u5)

;; Case categories
(define-constant CATEGORY-RESIDENTIAL u1)
(define-constant CATEGORY-BUSINESS u2)
(define-constant CATEGORY-COMMUNITY u3)
(define-constant CATEGORY-ONLINE u4)

;; Data variables
(define-data-var next-case-id uint u1)
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var platform-fee-percentage uint u3) ;; 3% platform fee
(define-data-var min-escrow-amount uint u1000000) ;; 1 STX minimum
(define-data-var case-timeout-period uint u144000) ;; ~100 days
(define-data-var total-cases-resolved uint u0)
(define-data-var total-platform-fees uint u0)

;; Case data structure
(define-map cases
  { case-id: uint }
  {
    complainant: principal,
    respondent: (optional principal),
    title: (string-ascii 100),
    description: (string-ascii 1000),
    category: uint,
    escrow-amount: uint,
    selected-mediator: (optional principal),
    status: uint,
    created-at: uint,
    deadline: uint,
    resolution-summary: (optional (string-ascii 500)),
    satisfaction-rating: (optional uint),
    evidence-hash: (optional (buff 32)),
    urgency-level: uint
  }
)

;; Mediator bids on cases
(define-map case-bids
  { case-id: uint, mediator: principal }
  {
    bid-amount: uint,
    proposed-timeline: uint,
    approach-description: (string-ascii 300),
    submitted-at: uint,
    is-selected: bool
  }
)

;; Case participants (complainant and respondent)
(define-map case-participants
  { case-id: uint, participant: principal }
  {
    role: (string-ascii 20), ;; "complainant" or "respondent"
    agreement-status: bool,
    satisfaction-score: (optional uint),
    feedback: (optional (string-ascii 200))
  }
)

;; Mediation session records
(define-map mediation-sessions
  { case-id: uint, session-id: uint }
  {
    mediator: principal,
    start-time: uint,
    duration: uint,
    session-notes: (string-ascii 500),
    outcome: (optional (string-ascii 200)),
    next-steps: (optional (string-ascii 200))
  }
)

;; Session counter per case
(define-map case-session-count
  { case-id: uint }
  { count: uint }
)

;; Payment escrow tracking
(define-map case-escrow
  { case-id: uint }
  {
    total-amount: uint,
    mediator-fee: uint,
    platform-fee: uint,
    remaining-amount: uint,
    released: bool
  }
)

;; Resolution outcomes
(define-map case-resolutions
  { case-id: uint }
  {
    resolution-type: (string-ascii 30), ;; "agreement", "partial", "no-agreement"
    terms: (optional (string-ascii 800)),
    enforceability: bool,
    follow-up-required: bool,
    completed-at: uint
  }
)

;; Evidence and document storage
(define-map case-evidence
  { case-id: uint, evidence-id: uint }
  {
    submitter: principal,
    evidence-type: (string-ascii 50),
    content-hash: (buff 32),
    description: (string-ascii 200),
    timestamp: uint,
    verified: bool
  }
)

;; Evidence counter per case
(define-map case-evidence-count
  { case-id: uint }
  { count: uint }
)

;; Public Functions

;; Submit a new dispute case
(define-public (create-case
  (title (string-ascii 100))
  (description (string-ascii 1000))
  (category uint)
  (escrow-amount uint)
  (respondent (optional principal))
  (urgency-level uint)
  (evidence-hash (optional (buff 32)))
)
  (let
    (
      (case-id (var-get next-case-id))
      (current-time stacks-block-height)
      (deadline (+ current-time (var-get case-timeout-period)))
    )
    ;; Validate inputs
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u10) ERR-INVALID-INPUT)
    (asserts! (and (>= category u1) (<= category u4)) ERR-INVALID-INPUT)
    (asserts! (>= escrow-amount (var-get min-escrow-amount)) ERR-INSUFFICIENT-FUNDS)
    (asserts! (and (>= urgency-level u1) (<= urgency-level u5)) ERR-INVALID-INPUT)
    
    ;; Transfer escrow to contract
    (try! (stx-transfer? escrow-amount tx-sender (as-contract tx-sender)))
    
    ;; Create case record
    (map-set cases
      { case-id: case-id }
      {
        complainant: tx-sender,
        respondent: respondent,
        title: title,
        description: description,
        category: category,
        escrow-amount: escrow-amount,
        selected-mediator: none,
        status: STATUS-OPEN,
        created-at: current-time,
        deadline: deadline,
        resolution-summary: none,
        satisfaction-rating: none,
        evidence-hash: evidence-hash,
        urgency-level: urgency-level
      }
    )
    
    ;; Initialize escrow tracking
    (let
      (
        (platform-fee (/ (* escrow-amount (var-get platform-fee-percentage)) u100))
        (remaining-amount (- escrow-amount platform-fee))
      )
      (map-set case-escrow
        { case-id: case-id }
        {
          total-amount: escrow-amount,
          mediator-fee: u0,
          platform-fee: platform-fee,
          remaining-amount: remaining-amount,
          released: false
        }
      )
    )
    
    ;; Register complainant
    (map-set case-participants
      { case-id: case-id, participant: tx-sender }
      {
        role: "complainant",
        agreement-status: false,
        satisfaction-score: none,
        feedback: none
      }
    )
    
    ;; Register respondent if provided
    (if (is-some respondent)
      (map-set case-participants
        { case-id: case-id, participant: (unwrap-panic respondent) }
        {
          role: "respondent",
          agreement-status: false,
          satisfaction-score: none,
          feedback: none
        }
      )
      true
    )
    
    ;; Initialize counters
    (map-set case-session-count { case-id: case-id } { count: u0 })
    (map-set case-evidence-count { case-id: case-id } { count: u0 })
    
    ;; Increment case ID
    (var-set next-case-id (+ case-id u1))
    
    (ok case-id)
  )
)

;; Submit a bid for mediation services
(define-public (submit-bid
  (case-id uint)
  (bid-amount uint)
  (proposed-timeline uint)
  (approach-description (string-ascii 300))
)
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-NOT-FOUND))
      (current-time stacks-block-height)
    )
    ;; Validate case is open for bidding
    (asserts! (or (is-eq (get status case-data) STATUS-OPEN) (is-eq (get status case-data) STATUS-BIDDING)) ERR-CASE-NOT-OPEN)
    (asserts! (< current-time (get deadline case-data)) ERR-DEADLINE-PASSED)
    (asserts! (> bid-amount u0) ERR-INVALID-INPUT)
    (asserts! (> proposed-timeline u0) ERR-INVALID-INPUT)
    
    ;; Check if mediator already bid
    (asserts! (is-none (map-get? case-bids { case-id: case-id, mediator: tx-sender })) ERR-ALREADY-EXISTS)
    
    ;; Record bid
    (map-set case-bids
      { case-id: case-id, mediator: tx-sender }
      {
        bid-amount: bid-amount,
        proposed-timeline: proposed-timeline,
        approach-description: approach-description,
        submitted-at: current-time,
        is-selected: false
      }
    )
    
    ;; Update case status to bidding if still open
    (if (is-eq (get status case-data) STATUS-OPEN)
      (map-set cases
        { case-id: case-id }
        (merge case-data { status: STATUS-BIDDING })
      )
      true
    )
    
    (ok true)
  )
)

;; Select a mediator for the case
(define-public (select-mediator (case-id uint) (mediator principal))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-NOT-FOUND))
      (bid-data (unwrap! (map-get? case-bids { case-id: case-id, mediator: mediator }) ERR-NOT-FOUND))
      (escrow-data (unwrap! (map-get? case-escrow { case-id: case-id }) ERR-NOT-FOUND))
    )
    ;; Only complainant can select mediator
    (asserts! (is-eq tx-sender (get complainant case-data)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status case-data) STATUS-BIDDING) ERR-INVALID-STATUS)
    
    ;; Update case with selected mediator
    (map-set cases
      { case-id: case-id }
      (merge case-data {
        selected-mediator: (some mediator),
        status: STATUS-IN-PROGRESS
      })
    )
    
    ;; Mark bid as selected
    (map-set case-bids
      { case-id: case-id, mediator: mediator }
      (merge bid-data { is-selected: true })
    )
    
    ;; Update escrow with mediator fee
    (map-set case-escrow
      { case-id: case-id }
      (merge escrow-data { mediator-fee: (get bid-amount bid-data) })
    )
    
    (ok true)
  )
)

;; Record a mediation session
(define-public (record-session
  (case-id uint)
  (duration uint)
  (session-notes (string-ascii 500))
  (outcome (optional (string-ascii 200)))
  (next-steps (optional (string-ascii 200)))
)
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-NOT-FOUND))
      (session-count (default-to { count: u0 } (map-get? case-session-count { case-id: case-id })))
      (session-id (+ (get count session-count) u1))
      (current-time stacks-block-height)
    )
    ;; Only selected mediator can record sessions
    (asserts! (is-eq (some tx-sender) (get selected-mediator case-data)) ERR-NOT-SELECTED)
    (asserts! (is-eq (get status case-data) STATUS-IN-PROGRESS) ERR-INVALID-STATUS)
    
    ;; Record session
    (map-set mediation-sessions
      { case-id: case-id, session-id: session-id }
      {
        mediator: tx-sender,
        start-time: current-time,
        duration: duration,
        session-notes: session-notes,
        outcome: outcome,
        next-steps: next-steps
      }
    )
    
    ;; Update session count
    (map-set case-session-count
      { case-id: case-id }
      { count: session-id }
    )
    
    (ok session-id)
  )
)

;; Complete case resolution
(define-public (complete-resolution
  (case-id uint)
  (resolution-type (string-ascii 30))
  (terms (optional (string-ascii 800)))
  (enforceability bool)
  (summary (string-ascii 500))
)
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-NOT-FOUND))
      (escrow-data (unwrap! (map-get? case-escrow { case-id: case-id }) ERR-NOT-FOUND))
      (current-time stacks-block-height)
    )
    ;; Only selected mediator can complete resolution
    (asserts! (is-eq (some tx-sender) (get selected-mediator case-data)) ERR-NOT-SELECTED)
    (asserts! (is-eq (get status case-data) STATUS-IN-PROGRESS) ERR-INVALID-STATUS)
    
    ;; Update case status and summary
    (map-set cases
      { case-id: case-id }
      (merge case-data {
        status: STATUS-RESOLVED,
        resolution-summary: (some summary)
      })
    )
    
    ;; Record resolution details
    (map-set case-resolutions
      { case-id: case-id }
      {
        resolution-type: resolution-type,
        terms: terms,
        enforceability: enforceability,
        follow-up-required: false,
        completed-at: current-time
      }
    )
    
    ;; Release payments
    (try! (release-escrow case-id))
    
    ;; Update platform statistics
    (var-set total-cases-resolved (+ (var-get total-cases-resolved) u1))
    (var-set total-platform-fees (+ (var-get total-platform-fees) (get platform-fee escrow-data)))
    
    (ok true)
  )
)

;; Submit evidence for a case
(define-public (submit-evidence
  (case-id uint)
  (evidence-type (string-ascii 50))
  (content-hash (buff 32))
  (description (string-ascii 200))
)
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-NOT-FOUND))
      (evidence-count (default-to { count: u0 } (map-get? case-evidence-count { case-id: case-id })))
      (evidence-id (+ (get count evidence-count) u1))
      (current-time stacks-block-height)
    )
    ;; Only case participants can submit evidence
    (asserts! (or (is-eq tx-sender (get complainant case-data))
                  (is-some (get respondent case-data))
                  (is-eq (some tx-sender) (get selected-mediator case-data))) ERR-UNAUTHORIZED)
    
    ;; Record evidence
    (map-set case-evidence
      { case-id: case-id, evidence-id: evidence-id }
      {
        submitter: tx-sender,
        evidence-type: evidence-type,
        content-hash: content-hash,
        description: description,
        timestamp: current-time,
        verified: false
      }
    )
    
    ;; Update evidence count
    (map-set case-evidence-count
      { case-id: case-id }
      { count: evidence-id }
    )
    
    (ok evidence-id)
  )
)

;; Read-Only Functions

;; Get case information
(define-read-only (get-case (case-id uint))
  (map-get? cases { case-id: case-id })
)

;; Get case bid
(define-read-only (get-case-bid (case-id uint) (mediator principal))
  (map-get? case-bids { case-id: case-id, mediator: mediator })
)

;; Get mediation session
(define-read-only (get-session (case-id uint) (session-id uint))
  (map-get? mediation-sessions { case-id: case-id, session-id: session-id })
)

;; Get case resolution
(define-read-only (get-resolution (case-id uint))
  (map-get? case-resolutions { case-id: case-id })
)

;; Get evidence
(define-read-only (get-evidence (case-id uint) (evidence-id uint))
  (map-get? case-evidence { case-id: case-id, evidence-id: evidence-id })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-cases: (- (var-get next-case-id) u1),
    cases-resolved: (var-get total-cases-resolved),
    platform-fees-collected: (var-get total-platform-fees),
    success-rate: (if (> (- (var-get next-case-id) u1) u0)
                    (/ (* (var-get total-cases-resolved) u100) (- (var-get next-case-id) u1))
                    u0)
  }
)

;; Get case session count
(define-read-only (get-session-count (case-id uint))
  (default-to u0 (get count (map-get? case-session-count { case-id: case-id })))
)

;; Get case evidence count
(define-read-only (get-evidence-count (case-id uint))
  (default-to u0 (get count (map-get? case-evidence-count { case-id: case-id })))
)

;; Private Functions

;; Release escrow payments
(define-private (release-escrow (case-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? case-escrow { case-id: case-id }) ERR-NOT-FOUND))
      (case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-NOT-FOUND))
    )
    (asserts! (not (get released escrow-data)) ERR-ALREADY-EXISTS)
    
    ;; Pay mediator
    (if (> (get mediator-fee escrow-data) u0)
      (try! (as-contract (stx-transfer? (get mediator-fee escrow-data) tx-sender (unwrap-panic (get selected-mediator case-data)))))
      true
    )
    
    ;; Return remaining amount to complainant
    (let ((remaining (- (get remaining-amount escrow-data) (get mediator-fee escrow-data))))
      (if (> remaining u0)
        (try! (as-contract (stx-transfer? remaining tx-sender (get complainant case-data))))
        true
      )
    )
    
    ;; Mark as released
    (map-set case-escrow
      { case-id: case-id }
      (merge escrow-data { released: true })
    )
    
    (ok true)
  )
)

;; Admin Functions

;; Update platform fee (admin only)
(define-public (update-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
    (asserts! (<= new-fee-percentage u10) ERR-INVALID-INPUT) ;; Max 10%
    (var-set platform-fee-percentage new-fee-percentage)
    (ok true)
  )
)

;; Emergency case cancellation (admin only)
(define-public (cancel-case (case-id uint) (reason (string-ascii 200)))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) ERR-NOT-FOUND))
      (escrow-data (unwrap! (map-get? case-escrow { case-id: case-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
    (asserts! (not (get released escrow-data)) ERR-ALREADY-EXISTS)
    
    ;; Update case status
    (map-set cases
      { case-id: case-id }
      (merge case-data {
        status: STATUS-CANCELLED,
        resolution-summary: (some reason)
      })
    )
    
    ;; Refund escrow to complainant
    (try! (as-contract (stx-transfer? (get total-amount escrow-data) tx-sender (get complainant case-data))))
    
    ;; Mark escrow as released
    (map-set case-escrow
      { case-id: case-id }
      (merge escrow-data { released: true })
    )
    
    (ok true)
  )
)

