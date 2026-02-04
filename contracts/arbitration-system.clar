;; Decentralized Freelance Job Arbitration System
;; A platform for managing freelance work with neutral staked arbitrators resolving disputes

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-JOB-NOT-FOUND (err u101))
(define-constant ERR-INVALID-STATUS (err u102))
(define-constant ERR-INSUFFICIENT-FUNDS (err u103))
(define-constant ERR-DEADLINE-PASSED (err u104))
(define-constant ERR-ALREADY-APPLIED (err u105))
(define-constant ERR-NOT-ASSIGNED (err u106))
(define-constant ERR-DISPUTE-NOT-FOUND (err u107))
(define-constant ERR-ALREADY-VOTED (err u108))
(define-constant ERR-INSUFFICIENT-STAKE (err u109))
(define-constant ERR-VOTING-CLOSED (err u110))
(define-constant ERR-NOT-ARBITRATOR (err u111))
(define-constant ERR-INSUFFICIENT-ARBITRATORS (err u112))
(define-constant ERR-DISPUTE-NOT-RESOLVED (err u113))
(define-constant ERR-ALREADY-RESOLVED (err u114))
(define-constant ERR-NO-DELIVERABLE (err u115))

(define-constant MIN-ARBITRATOR-STAKE u1000000000)
(define-constant ARBITRATION-FEE-PERCENT u5)
(define-constant MIN-ARBITRATORS-REQUIRED u3)
(define-constant VOTING-PERIOD u144)

;; Data Variables
(define-data-var job-nonce uint u0)
(define-data-var dispute-nonce uint u0)
(define-data-var application-nonce uint u0)

;; Job Status
(define-constant STATUS-OPEN u1)
(define-constant STATUS-ASSIGNED u2)
(define-constant STATUS-SUBMITTED u3)
(define-constant STATUS-COMPLETED u4)
(define-constant STATUS-DISPUTED u5)
(define-constant STATUS-CANCELLED u6)

;; Dispute Vote Options
(define-constant VOTE-FOR-FREELANCER u1)
(define-constant VOTE-FOR-CLIENT u2)

;; Data Maps
(define-map jobs
  { job-id: uint }
  {
    client: principal,
    freelancer: (optional principal),
    title: (string-ascii 100),
    description: (string-utf8 500),
    budget: uint,
    deadline: uint,
    status: uint,
    created-at: uint,
    deliverable-hash: (optional (string-ascii 64)),
    deliverable-submitted-at: (optional uint)
  }
)

(define-map applications
  { application-id: uint }
  {
    job-id: uint,
    freelancer: principal,
    proposal: (string-utf8 300),
    proposed-rate: uint,
    applied-at: uint
  }
)

(define-map job-applications
  { job-id: uint, freelancer: principal }
  { application-id: uint }
)

(define-map disputes
  { dispute-id: uint }
  {
    job-id: uint,
    raised-by: principal,
    client-evidence: (string-utf8 500),
    freelancer-evidence: (string-utf8 500),
    total-votes-for-freelancer: uint,
    total-votes-for-client: uint,
    arbitrator-count: uint,
    voting-deadline: uint,
    resolved: bool,
    winner: (optional principal),
    created-at: uint
  }
)

(define-map dispute-votes
  { dispute-id: uint, arbitrator: principal }
  { vote: uint, weight: uint }
)

(define-map arbitrators
  { arbitrator: principal }
  {
    stake: uint,
    reputation-score: uint,
    total-votes: uint,
    correct-votes: uint,
    registered-at: uint,
    active: bool
  }
)

(define-map user-reputation
  { user: principal }
  {
    total-jobs: uint,
    completed-jobs: uint,
    disputes-won: uint,
    disputes-lost: uint,
    rating: uint
  }
)

;; Private Functions
(define-private (calculate-arbitration-fee (amount uint))
  (/ (* amount ARBITRATION-FEE-PERCENT) u100)
)

(define-private (get-arbitrator-weight (arbitrator principal))
  (let (
    (arb-data (unwrap! (map-get? arbitrators { arbitrator: arbitrator }) u1))
  )
    (+ u1 (/ (get reputation-score arb-data) u100))
  )
)

(define-private (update-reputation (user principal) (won bool))
  (let (
    (current-rep (default-to 
      { total-jobs: u0, completed-jobs: u0, disputes-won: u0, disputes-lost: u0, rating: u100 }
      (map-get? user-reputation { user: user })
    ))
  )
    (map-set user-reputation
      { user: user }
      (merge current-rep {
        disputes-won: (if won (+ (get disputes-won current-rep) u1) (get disputes-won current-rep)),
        disputes-lost: (if won (get disputes-lost current-rep) (+ (get disputes-lost current-rep) u1))
      })
    )
  )
)

;; Read-Only Functions
(define-read-only (get-job (job-id uint))
  (map-get? jobs { job-id: job-id })
)

(define-read-only (get-application (application-id uint))
  (map-get? applications { application-id: application-id })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-arbitrator (arbitrator principal))
  (map-get? arbitrators { arbitrator: arbitrator })
)

(define-read-only (get-user-reputation (user principal))
  (default-to 
    { total-jobs: u0, completed-jobs: u0, disputes-won: u0, disputes-lost: u0, rating: u100 }
    (map-get? user-reputation { user: user })
  )
)

(define-read-only (has-applied (job-id uint) (freelancer principal))
  (is-some (map-get? job-applications { job-id: job-id, freelancer: freelancer }))
)

(define-read-only (get-dispute-vote (dispute-id uint) (arbitrator principal))
  (map-get? dispute-votes { dispute-id: dispute-id, arbitrator: arbitrator })
)

;; Public Functions

;; Job Management Functions
(define-public (create-job (title (string-ascii 100)) (description (string-utf8 500)) (budget uint) (deadline uint))
  (let (
    (job-id (+ (var-get job-nonce) u1))
  )
    (asserts! (> budget u0) ERR-INSUFFICIENT-FUNDS)
    (asserts! (> deadline stacks-block-height) ERR-DEADLINE-PASSED)
    (try! (stx-transfer? budget tx-sender (as-contract tx-sender)))
    (map-set jobs
      { job-id: job-id }
      {
        client: tx-sender,
        freelancer: none,
        title: title,
        description: description,
        budget: budget,
        deadline: deadline,
        status: STATUS-OPEN,
        created-at: stacks-block-height,
        deliverable-hash: none,
        deliverable-submitted-at: none
      }
    )
    (var-set job-nonce job-id)
    (ok job-id)
  )
)

(define-public (apply-for-job (job-id uint) (proposal (string-utf8 300)) (proposed-rate uint))
  (let (
    (job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND))
    (application-id (+ (var-get application-nonce) u1))
  )
    (asserts! (is-eq (get status job) STATUS-OPEN) ERR-INVALID-STATUS)
    (asserts! (not (has-applied job-id tx-sender)) ERR-ALREADY-APPLIED)
    (asserts! (<= proposed-rate (get budget job)) ERR-INSUFFICIENT-FUNDS)
    (map-set applications
      { application-id: application-id }
      {
        job-id: job-id,
        freelancer: tx-sender,
        proposal: proposal,
        proposed-rate: proposed-rate,
        applied-at: stacks-block-height
      }
    )
    (map-set job-applications
      { job-id: job-id, freelancer: tx-sender }
      { application-id: application-id }
    )
    (var-set application-nonce application-id)
    (ok application-id)
  )
)

(define-public (assign-job (job-id uint) (freelancer principal))
  (let (
    (job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get client job)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status job) STATUS-OPEN) ERR-INVALID-STATUS)
    (asserts! (has-applied job-id freelancer) ERR-NOT-FOUND)
    (map-set jobs
      { job-id: job-id }
      (merge job {
        freelancer: (some freelancer),
        status: STATUS-ASSIGNED
      })
    )
    (ok true)
  )
)

(define-public (submit-deliverable (job-id uint) (deliverable-hash (string-ascii 64)))
  (let (
    (job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND))
  )
    (asserts! (is-eq (some tx-sender) (get freelancer job)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status job) STATUS-ASSIGNED) ERR-INVALID-STATUS)
    (asserts! (<= stacks-block-height (get deadline job)) ERR-DEADLINE-PASSED)
    (map-set jobs
      { job-id: job-id }
      (merge job {
        status: STATUS-SUBMITTED,
        deliverable-hash: (some deliverable-hash),
        deliverable-submitted-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

(define-public (approve-work (job-id uint))
  (let (
    (job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND))
    (freelancer (unwrap! (get freelancer job) ERR-NOT-ASSIGNED))
  )
    (asserts! (is-eq tx-sender (get client job)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status job) STATUS-SUBMITTED) ERR-INVALID-STATUS)
    (try! (as-contract (stx-transfer? (get budget job) tx-sender freelancer)))
    (map-set jobs
      { job-id: job-id }
      (merge job { status: STATUS-COMPLETED })
    )
    (let (
      (freelancer-rep (get-user-reputation freelancer))
    )
      (map-set user-reputation
        { user: freelancer }
        (merge freelancer-rep {
          total-jobs: (+ (get total-jobs freelancer-rep) u1),
          completed-jobs: (+ (get completed-jobs freelancer-rep) u1)
        })
      )
    )
    (ok true)
  )
)

;; Dispute Management Functions
(define-public (raise-dispute (job-id uint) (evidence (string-utf8 500)))
  (let (
    (job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND))
    (dispute-id (+ (var-get dispute-nonce) u1))
    (is-client (is-eq tx-sender (get client job)))
    (is-freelancer (is-eq (some tx-sender) (get freelancer job)))
  )
    (asserts! (or is-client is-freelancer) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status job) STATUS-SUBMITTED) ERR-INVALID-STATUS)
    (asserts! (is-some (get deliverable-hash job)) ERR-NO-DELIVERABLE)
    (map-set disputes
      { dispute-id: dispute-id }
      {
        job-id: job-id,
        raised-by: tx-sender,
        client-evidence: (if is-client evidence u""),
        freelancer-evidence: (if is-freelancer evidence u""),
        total-votes-for-freelancer: u0,
        total-votes-for-client: u0,
        arbitrator-count: u0,
        voting-deadline: (+ stacks-block-height VOTING-PERIOD),
        resolved: false,
        winner: none,
        created-at: stacks-block-height
      }
    )
    (map-set jobs
      { job-id: job-id }
      (merge job { status: STATUS-DISPUTED })
    )
    (var-set dispute-nonce dispute-id)
    (ok dispute-id)
  )
)

(define-public (submit-counter-evidence (dispute-id uint) (evidence (string-utf8 500)))
  (let (
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
    (job (unwrap! (map-get? jobs { job-id: (get job-id dispute) }) ERR-JOB-NOT-FOUND))
    (is-client (is-eq tx-sender (get client job)))
    (is-freelancer (is-eq (some tx-sender) (get freelancer job)))
  )
    (asserts! (or is-client is-freelancer) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq tx-sender (get raised-by dispute))) ERR-NOT-AUTHORIZED)
    (asserts! (< stacks-block-height (get voting-deadline dispute)) ERR-VOTING-CLOSED)
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        client-evidence: (if is-client evidence (get client-evidence dispute)),
        freelancer-evidence: (if is-freelancer evidence (get freelancer-evidence dispute))
      })
    )
    (ok true)
  )
)

;; Arbitrator Functions
(define-public (register-arbitrator (stake-amount uint))
  (begin
    (asserts! (>= stake-amount MIN-ARBITRATOR-STAKE) ERR-INSUFFICIENT-STAKE)
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    (map-set arbitrators
      { arbitrator: tx-sender }
      {
        stake: stake-amount,
        reputation-score: u100,
        total-votes: u0,
        correct-votes: u0,
        registered-at: stacks-block-height,
        active: true
      }
    )
    (ok true)
  )
)

(define-public (vote-on-dispute (dispute-id uint) (vote-option uint))
  (let (
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
    (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR-NOT-ARBITRATOR))
    (vote-weight (get-arbitrator-weight tx-sender))
  )
    (asserts! (get active arbitrator-data) ERR-NOT-AUTHORIZED)
    (asserts! (< stacks-block-height (get voting-deadline dispute)) ERR-VOTING-CLOSED)
    (asserts! (is-none (map-get? dispute-votes { dispute-id: dispute-id, arbitrator: tx-sender })) ERR-ALREADY-VOTED)
    (asserts! (or (is-eq vote-option VOTE-FOR-FREELANCER) (is-eq vote-option VOTE-FOR-CLIENT)) ERR-INVALID-STATUS)
    (map-set dispute-votes
      { dispute-id: dispute-id, arbitrator: tx-sender }
      { vote: vote-option, weight: vote-weight }
    )
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        total-votes-for-freelancer: (if (is-eq vote-option VOTE-FOR-FREELANCER) 
          (+ (get total-votes-for-freelancer dispute) vote-weight)
          (get total-votes-for-freelancer dispute)
        ),
        total-votes-for-client: (if (is-eq vote-option VOTE-FOR-CLIENT)
          (+ (get total-votes-for-client dispute) vote-weight)
          (get total-votes-for-client dispute)
        ),
        arbitrator-count: (+ (get arbitrator-count dispute) u1)
      })
    )
    (map-set arbitrators
      { arbitrator: tx-sender }
      (merge arbitrator-data {
        total-votes: (+ (get total-votes arbitrator-data) u1)
      })
    )
    (ok true)
  )
)

(define-public (finalize-dispute (dispute-id uint))
  (let (
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
    (job (unwrap! (map-get? jobs { job-id: (get job-id dispute) }) ERR-JOB-NOT-FOUND))
    (freelancer (unwrap! (get freelancer job) ERR-NOT-ASSIGNED))
  )
    (asserts! (not (get resolved dispute)) ERR-ALREADY-RESOLVED)
    (asserts! (>= stacks-block-height (get voting-deadline dispute)) ERR-VOTING-CLOSED)
    (asserts! (>= (get arbitrator-count dispute) MIN-ARBITRATORS-REQUIRED) ERR-INSUFFICIENT-ARBITRATORS)
    (let (
      (freelancer-wins (> (get total-votes-for-freelancer dispute) (get total-votes-for-client dispute)))
      (winner (if freelancer-wins freelancer (get client job)))
      (arbitration-fee (calculate-arbitration-fee (get budget job)))
      (payout (- (get budget job) arbitration-fee))
    )
      (try! (as-contract (stx-transfer? payout tx-sender winner)))
      (map-set disputes
        { dispute-id: dispute-id }
        (merge dispute {
          resolved: true,
          winner: (some winner)
        })
      )
      (map-set jobs
        { job-id: (get job-id dispute) }
        (merge job { status: STATUS-COMPLETED })
      )
      (update-reputation freelancer freelancer-wins)
      (update-reputation (get client job) (not freelancer-wins))
      (ok winner)
    )
  )
)

(define-public (withdraw-arbitrator-stake)
  (let (
    (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR-NOT-ARBITRATOR))
  )
    (asserts! (get active arbitrator-data) ERR-NOT-AUTHORIZED)
    (try! (as-contract (stx-transfer? (get stake arbitrator-data) tx-sender tx-sender)))
    (map-set arbitrators
      { arbitrator: tx-sender }
      (merge arbitrator-data { active: false })
    )
    (ok (get stake arbitrator-data))
  )
)

(define-public (cancel-job (job-id uint))
  (let (
    (job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get client job)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status job) STATUS-OPEN) ERR-INVALID-STATUS)
    (try! (as-contract (stx-transfer? (get budget job) tx-sender (get client job))))
    (map-set jobs
      { job-id: job-id }
      (merge job { status: STATUS-CANCELLED })
    )
    (ok true)
  )
)

(define-constant ERR-NOT-FOUND (err u116))

;; title: arbitration-system
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

