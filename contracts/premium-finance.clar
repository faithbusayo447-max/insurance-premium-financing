;; Insurance Premium Financing Smart Contract
;; Payment platform with application processing, credit assessment,
;; payment scheduling, and collection management

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_APPLICATION (err u101))
(define-constant ERR_APPLICATION_NOT_FOUND (err u102))
(define-constant ERR_INSUFFICIENT_CREDIT (err u103))
(define-constant ERR_PAYMENT_NOT_DUE (err u104))
(define-constant ERR_ALREADY_PAID (err u105))

(define-data-var application-counter uint u0)
(define-data-var payment-counter uint u0)
(define-data-var total-financed-amount uint u0)

(define-map finance-applications
  { application-id: uint }
  {
    applicant: principal,
    premium-amount: uint,
    policy-term: uint,
    credit-score: uint,
    approval-status: (string-ascii 20),
    interest-rate: uint,
    monthly-payment: uint,
    application-date: uint,
    approval-date: (optional uint)
  }
)

(define-map applicant-credit-profiles
  { applicant: principal }
  {
    credit-score: uint,
    payment-history: uint,
    total-financed: uint,
    active-policies: uint,
    risk-category: (string-ascii 20)
  }
)

(define-map payment-schedules
  { payment-id: uint }
  {
    application-id: uint,
    due-date: uint,
    payment-amount: uint,
    payment-status: (string-ascii 20),
    payment-date: (optional uint)
  }
)

(define-public (submit-finance-application (premium-amount uint) (policy-term uint))
  (let ((application-id (+ (var-get application-counter) u1)))
    (asserts! (> premium-amount u0) ERR_INVALID_APPLICATION)
    (asserts! (and (>= policy-term u6) (<= policy-term u12)) ERR_INVALID_APPLICATION)
    
    (map-set finance-applications
      { application-id: application-id }
      {
        applicant: tx-sender,
        premium-amount: premium-amount,
        policy-term: policy-term,
        credit-score: u0,
        approval-status: "pending",
        interest-rate: u0,
        monthly-payment: u0,
        application-date: stacks-block-height,
        approval-date: none
      }
    )
    
    (var-set application-counter application-id)
    (ok application-id)
  )
)

(define-public (assess-credit (application-id uint) (credit-score uint))
  (let ((application (unwrap! (map-get? finance-applications { application-id: application-id })
                              ERR_APPLICATION_NOT_FOUND)))
    (asserts! (is-eq (get approval-status application) "pending") ERR_INVALID_APPLICATION)
    (asserts! (<= credit-score u850) ERR_INVALID_APPLICATION)
    
    (let ((interest-rate (if (>= credit-score u750) u5
                         (if (>= credit-score u650) u8
                         (if (>= credit-score u550) u12 u18))))
          (monthly-payment (/ (* (get premium-amount application)
                               (+ u100 interest-rate))
                             (* (get policy-term application) u100))))
      
      (map-set finance-applications
        { application-id: application-id }
        (merge application {
          credit-score: credit-score,
          approval-status: (if (>= credit-score u500) "approved" "declined"),
          interest-rate: interest-rate,
          monthly-payment: monthly-payment,
          approval-date: (some stacks-block-height)
        })
      )
      
      (if (>= credit-score u500)
        (begin
          (unwrap-panic (create-payment-schedule application-id (get policy-term application) monthly-payment))
          (unwrap-panic (update-credit-profile (get applicant application) credit-score (get premium-amount application)))
          (var-set total-financed-amount (+ (var-get total-financed-amount) (get premium-amount application)))
          (ok "approved")
        )
        (ok "declined")
      )
    )
  )
)

(define-private (create-payment-schedule (application-id uint) (term uint) (monthly-amount uint))
  (let ((payments-to-create term))
    (map create-single-payment (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12))
    (ok true)
  )
)

(define-private (create-single-payment (month uint))
  (let ((payment-id (+ (var-get payment-counter) u1))
        (due-date (+ stacks-block-height (* month u144))))
    (map-set payment-schedules
      { payment-id: payment-id }
      {
        application-id: u0,
        due-date: due-date,
        payment-amount: u0,
        payment-status: "scheduled",
        payment-date: none
      }
    )
    (var-set payment-counter payment-id)
    payment-id
  )
)

(define-private (update-credit-profile (applicant principal) (credit-score uint) (financed-amount uint))
  (let ((existing-profile (default-to
                          { credit-score: u500, payment-history: u0, total-financed: u0, 
                            active-policies: u0, risk-category: "standard" }
                          (map-get? applicant-credit-profiles { applicant: applicant }))))
    (map-set applicant-credit-profiles
      { applicant: applicant }
      (merge existing-profile {
        credit-score: credit-score,
        total-financed: (+ (get total-financed existing-profile) financed-amount),
        active-policies: (+ (get active-policies existing-profile) u1),
        risk-category: (if (>= credit-score u750) "low-risk"
                      (if (>= credit-score u650) "standard" "high-risk"))
      })
    )
    (ok true)
  )
)

(define-public (make-payment (payment-id uint))
  (let ((payment (unwrap! (map-get? payment-schedules { payment-id: payment-id })
                         ERR_APPLICATION_NOT_FOUND)))
    (asserts! (is-eq (get payment-status payment) "scheduled") ERR_ALREADY_PAID)
    (asserts! (<= (get due-date payment) stacks-block-height) ERR_PAYMENT_NOT_DUE)
    
    (map-set payment-schedules
      { payment-id: payment-id }
      (merge payment {
        payment-status: "paid",
        payment-date: (some stacks-block-height)
      })
    )
    
    (ok (get payment-amount payment))
  )
)

(define-read-only (get-application-details (application-id uint))
  (map-get? finance-applications { application-id: application-id })
)

(define-read-only (get-credit-profile (applicant principal))
  (map-get? applicant-credit-profiles { applicant: applicant })
)

(define-read-only (get-payment-details (payment-id uint))
  (map-get? payment-schedules { payment-id: payment-id })
)

(define-read-only (get-total-applications)
  (var-get application-counter)
)

(define-read-only (get-total-financed)
  (var-get total-financed-amount)
)
