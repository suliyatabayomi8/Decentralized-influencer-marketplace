;; Campaign Performance Tracker Contract
;; Direct brand-influencer marketplace with KPI tracking and performance-based payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-payment (err u105))

;; Campaign status
(define-constant status-draft u1)
(define-constant status-active u2)
(define-constant status-in-progress u3)
(define-constant status-completed u4)
(define-constant status-cancelled u5)

;; Deliverable status
(define-constant deliverable-pending u1)
(define-constant deliverable-submitted u2)
(define-constant deliverable-approved u3)
(define-constant deliverable-rejected u4)

;; Data Variables
(define-data-var campaign-nonce uint u0)
(define-data-var agreement-nonce uint u0)
(define-data-var deliverable-nonce uint u0)
(define-data-var payment-nonce uint u0)

;; Influencer Profiles
(define-map influencers
  { influencer: principal }
  {
    name: (string-ascii 100),
    platform: (string-ascii 50),
    follower-count: uint,
    engagement-rate: uint,
    total-campaigns: uint,
    rating: uint,
    verified: bool
  }
)

;; Campaigns
(define-map campaigns
  { campaign-id: uint }
  {
    brand: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    budget: uint,
    target-reach: uint,
    target-engagement: uint,
    start-date: uint,
    end-date: uint,
    status: uint,
    created-at: uint
  }
)

;; Campaign Agreements
(define-map agreements
  { agreement-id: uint }
  {
    campaign-id: uint,
    influencer: principal,
    compensation: uint,
    deliverables-count: uint,
    kpi-reach: uint,
    kpi-engagement: uint,
    status: uint,
    signed-at: uint
  }
)

;; Deliverables
(define-map deliverables
  { deliverable-id: uint }
  {
    agreement-id: uint,
    campaign-id: uint,
    influencer: principal,
    content-type: (string-ascii 50),
    content-url: (string-ascii 200),
    actual-reach: uint,
    actual-engagement: uint,
    status: uint,
    submitted-at: uint,
    verified-at: (optional uint)
  }
)

;; KPI Tracking
(define-map campaign-kpis
  { campaign-id: uint }
  {
    total-reach: uint,
    total-engagement: uint,
    total-impressions: uint,
    conversion-rate: uint,
    updated-at: uint
  }
)

;; Payments
(define-map payments
  { payment-id: uint }
  {
    agreement-id: uint,
    influencer: principal,
    amount: uint,
    milestone: (string-ascii 100),
    paid: bool,
    paid-at: (optional uint)
  }
)

;; Payment Escrow
(define-map escrows
  { campaign-id: uint }
  {
    brand: principal,
    total-amount: uint,
    locked-amount: uint,
    released-amount: uint
  }
)

;; Read-only functions

(define-read-only (get-influencer (influencer principal))
  (map-get? influencers { influencer: influencer })
)

(define-read-only (get-campaign (campaign-id uint))
  (map-get? campaigns { campaign-id: campaign-id })
)

(define-read-only (get-agreement (agreement-id uint))
  (map-get? agreements { agreement-id: agreement-id })
)

(define-read-only (get-deliverable (deliverable-id uint))
  (map-get? deliverables { deliverable-id: deliverable-id })
)

(define-read-only (get-campaign-kpis (campaign-id uint))
  (map-get? campaign-kpis { campaign-id: campaign-id })
)

(define-read-only (get-payment (payment-id uint))
  (map-get? payments { payment-id: payment-id })
)

(define-read-only (get-escrow (campaign-id uint))
  (map-get? escrows { campaign-id: campaign-id })
)

;; Public functions

;; Register as influencer
(define-public (register-influencer
    (name (string-ascii 100))
    (platform (string-ascii 50))
    (follower-count uint)
    (engagement-rate uint)
  )
  (begin
    (asserts! (is-none (map-get? influencers { influencer: tx-sender })) err-invalid-input)
    (asserts! (> follower-count u0) err-invalid-input)
    
    (map-set influencers
      { influencer: tx-sender }
      {
        name: name,
        platform: platform,
        follower-count: follower-count,
        engagement-rate: engagement-rate,
        total-campaigns: u0,
        rating: u0,
        verified: false
      }
    )
    (ok true)
  )
)

;; Create campaign
(define-public (create-campaign
    (title (string-ascii 100))
    (description (string-ascii 500))
    (budget uint)
    (target-reach uint)
    (target-engagement uint)
    (start-date uint)
    (end-date uint)
  )
  (let
    (
      (new-campaign-id (+ (var-get campaign-nonce) u1))
    )
    (asserts! (> budget u0) err-invalid-input)
    (asserts! (> end-date start-date) err-invalid-input)
    
    (map-set campaigns
      { campaign-id: new-campaign-id }
      {
        brand: tx-sender,
        title: title,
        description: description,
        budget: budget,
        target-reach: target-reach,
        target-engagement: target-engagement,
        start-date: start-date,
        end-date: end-date,
        status: status-draft,
        created-at: block-height
      }
    )
    
    (var-set campaign-nonce new-campaign-id)
    (ok new-campaign-id)
  )
)

;; Create campaign escrow
(define-public (fund-campaign (campaign-id uint) (amount uint))
  (let
    (
      (campaign (unwrap! (map-get? campaigns { campaign-id: campaign-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get brand campaign)) err-unauthorized)
    (asserts! (> amount u0) err-invalid-input)
    
    (map-set escrows
      { campaign-id: campaign-id }
      {
        brand: tx-sender,
        total-amount: amount,
        locked-amount: u0,
        released-amount: u0
      }
    )
    
    ;; In production, transfer STX to contract
    (ok amount)
  )
)

;; Create agreement
(define-public (create-agreement
    (campaign-id uint)
    (influencer principal)
    (compensation uint)
    (deliverables-count uint)
    (kpi-reach uint)
    (kpi-engagement uint)
  )
  (let
    (
      (campaign (unwrap! (map-get? campaigns { campaign-id: campaign-id }) err-not-found))
      (influencer-profile (unwrap! (map-get? influencers { influencer: influencer }) err-not-found))
      (new-agreement-id (+ (var-get agreement-nonce) u1))
    )
    (asserts! (is-eq tx-sender (get brand campaign)) err-unauthorized)
    (asserts! (> compensation u0) err-invalid-input)
    (asserts! (> deliverables-count u0) err-invalid-input)
    
    (map-set agreements
      { agreement-id: new-agreement-id }
      {
        campaign-id: campaign-id,
        influencer: influencer,
        compensation: compensation,
        deliverables-count: deliverables-count,
        kpi-reach: kpi-reach,
        kpi-engagement: kpi-engagement,
        status: status-active,
        signed-at: block-height
      }
    )
    
    ;; Update campaign status
    (map-set campaigns
      { campaign-id: campaign-id }
      (merge campaign { status: status-active })
    )
    
    (var-set agreement-nonce new-agreement-id)
    (ok new-agreement-id)
  )
)

;; Submit deliverable
(define-public (submit-deliverable
    (agreement-id uint)
    (content-type (string-ascii 50))
    (content-url (string-ascii 200))
    (actual-reach uint)
    (actual-engagement uint)
  )
  (let
    (
      (agreement (unwrap! (map-get? agreements { agreement-id: agreement-id }) err-not-found))
      (new-deliverable-id (+ (var-get deliverable-nonce) u1))
    )
    (asserts! (is-eq tx-sender (get influencer agreement)) err-unauthorized)
    (asserts! (is-eq (get status agreement) status-active) err-invalid-status)
    
    (map-set deliverables
      { deliverable-id: new-deliverable-id }
      {
        agreement-id: agreement-id,
        campaign-id: (get campaign-id agreement),
        influencer: tx-sender,
        content-type: content-type,
        content-url: content-url,
        actual-reach: actual-reach,
        actual-engagement: actual-engagement,
        status: deliverable-submitted,
        submitted-at: block-height,
        verified-at: none
      }
    )
    
    (var-set deliverable-nonce new-deliverable-id)
    (ok new-deliverable-id)
  )
)

;; Verify deliverable
(define-public (verify-deliverable (deliverable-id uint) (approved bool))
  (let
    (
      (deliverable (unwrap! (map-get? deliverables { deliverable-id: deliverable-id }) err-not-found))
      (campaign (unwrap! (map-get? campaigns { campaign-id: (get campaign-id deliverable) }) err-not-found))
      (current-kpis (default-to
        { total-reach: u0, total-engagement: u0, total-impressions: u0, conversion-rate: u0, updated-at: u0 }
        (map-get? campaign-kpis { campaign-id: (get campaign-id deliverable) })))
    )
    (asserts! (is-eq tx-sender (get brand campaign)) err-unauthorized)
    (asserts! (is-eq (get status deliverable) deliverable-submitted) err-invalid-status)
    
    (map-set deliverables
      { deliverable-id: deliverable-id }
      (merge deliverable {
        status: (if approved deliverable-approved deliverable-rejected),
        verified-at: (some block-height)
      })
    )
    
    ;; Update KPIs if approved
    (if approved
      (map-set campaign-kpis
        { campaign-id: (get campaign-id deliverable) }
        {
          total-reach: (+ (get total-reach current-kpis) (get actual-reach deliverable)),
          total-engagement: (+ (get total-engagement current-kpis) (get actual-engagement deliverable)),
          total-impressions: (+ (get total-impressions current-kpis) u1),
          conversion-rate: (get conversion-rate current-kpis),
          updated-at: block-height
        }
      )
      true
    )
    
    (ok approved)
  )
)

;; Process payment
(define-public (process-payment
    (agreement-id uint)
    (amount uint)
    (milestone (string-ascii 100))
  )
  (let
    (
      (agreement (unwrap! (map-get? agreements { agreement-id: agreement-id }) err-not-found))
      (campaign (unwrap! (map-get? campaigns { campaign-id: (get campaign-id agreement) }) err-not-found))
      (escrow (unwrap! (map-get? escrows { campaign-id: (get campaign-id agreement) }) err-not-found))
      (new-payment-id (+ (var-get payment-nonce) u1))
    )
    (asserts! (is-eq tx-sender (get brand campaign)) err-unauthorized)
    (asserts! (<= amount (- (get total-amount escrow) (get released-amount escrow))) err-insufficient-payment)
    
    (map-set payments
      { payment-id: new-payment-id }
      {
        agreement-id: agreement-id,
        influencer: (get influencer agreement),
        amount: amount,
        milestone: milestone,
        paid: true,
        paid-at: (some block-height)
      }
    )
    
    ;; Update escrow
    (map-set escrows
      { campaign-id: (get campaign-id agreement) }
      (merge escrow {
        released-amount: (+ (get released-amount escrow) amount)
      })
    )
    
    (var-set payment-nonce new-payment-id)
    (ok new-payment-id)
  )
)

;; Complete campaign
(define-public (complete-campaign (campaign-id uint))
  (let
    (
      (campaign (unwrap! (map-get? campaigns { campaign-id: campaign-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get brand campaign)) err-unauthorized)
    (asserts! (is-eq (get status campaign) status-active) err-invalid-status)
    
    (map-set campaigns
      { campaign-id: campaign-id }
      (merge campaign { status: status-completed })
    )
    
    (ok true)
  )
)

;; Update influencer stats after campaign
(define-public (update-influencer-stats (influencer principal))
  (let
    (
      (profile (unwrap! (map-get? influencers { influencer: influencer }) err-not-found))
    )
    (map-set influencers
      { influencer: influencer }
      (merge profile {
        total-campaigns: (+ (get total-campaigns profile) u1)
      })
    )
    
    (ok true)
  )
)

;; Verify influencer (owner only)
(define-public (verify-influencer (influencer principal))
  (let
    (
      (profile (unwrap! (map-get? influencers { influencer: influencer }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set influencers
      { influencer: influencer }
      (merge profile { verified: true })
    )
    
    (ok true)
  )
)


;; title: campaign-performance-tracker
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

