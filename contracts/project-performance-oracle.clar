;; Project Performance Oracle Contract
;; Manages freelance platform data and project milestone tracking for performance assessment
;; Provides comprehensive project registration, milestone tracking, and performance analytics

;; Define constants for contract functionality
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-PROJECT-NOT-FOUND (err u101))
(define-constant ERR-MILESTONE-NOT-FOUND (err u102))
(define-constant ERR-INVALID-PERFORMANCE-SCORE (err u103))
(define-constant ERR-PROJECT-ALREADY-EXISTS (err u104))
(define-constant ERR-MILESTONE-ALREADY-EXISTS (err u105))
(define-constant ERR-INVALID-TIMELINE (err u106))
(define-constant ERR-FEEDBACK-ALREADY-EXISTS (err u107))
(define-constant ERR-INVALID-FEEDBACK-SCORE (err u108))

;; Define data structures for project tracking
(define-map projects
  { project-id: uint }
  {
    freelancer: principal,
    client: principal,
    title: (string-ascii 64),
    description: (string-ascii 256),
    budget: uint,
    start-date: uint,
    expected-end-date: uint,
    actual-end-date: (optional uint),
    status: (string-ascii 20),
    completion-rate: uint,
    created-at: uint
  }
)

;; Project milestone tracking
(define-map project-milestones
  { project-id: uint, milestone-id: uint }
  {
    title: (string-ascii 64),
    description: (string-ascii 256),
    target-date: uint,
    completion-date: (optional uint),
    is-completed: bool,
    completion-proof: (optional (string-ascii 128)),
    created-at: uint
  }
)

;; Client feedback system
(define-map client-feedback
  { project-id: uint, feedback-id: uint }
  {
    client: principal,
    rating: uint, ;; 1-10 scale
    communication-score: uint, ;; 1-10 scale
    quality-score: uint, ;; 1-10 scale
    timeliness-score: uint, ;; 1-10 scale
    comments: (string-ascii 512),
    created-at: uint
  }
)

;; Freelancer performance history
(define-map freelancer-stats
  { freelancer: principal }
  {
    total-projects: uint,
    completed-projects: uint,
    average-rating: uint,
    total-earnings: uint,
    dispute-count: uint,
    success-rate: uint,
    last-updated: uint
  }
)

;; Platform-wide performance metrics
(define-map platform-metrics
  { metric-type: (string-ascii 32) }
  {
    value: uint,
    last-updated: uint
  }
)

;; Counter variables for unique IDs
(define-data-var next-project-id uint u1)
(define-data-var next-milestone-id uint u1)
(define-data-var next-feedback-id uint u1)

;; Project registration function
(define-public (register-project 
    (client principal)
    (title (string-ascii 64))
    (description (string-ascii 256))
    (budget uint)
    (start-date uint)
    (expected-end-date uint))
  (let
    (
      (project-id (var-get next-project-id))
      (current-time burn-block-height)
    )
    (asserts! (> expected-end-date start-date) ERR-INVALID-TIMELINE)
    (asserts! (> budget u0) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? projects {project-id: project-id})) ERR-PROJECT-ALREADY-EXISTS)
    
    ;; Create new project record
    (map-set projects
      {project-id: project-id}
      {
        freelancer: tx-sender,
        client: client,
        title: title,
        description: description,
        budget: budget,
        start-date: start-date,
        expected-end-date: expected-end-date,
        actual-end-date: none,
        status: "active",
        completion-rate: u0,
        created-at: current-time
      }
    )
    
    ;; Update project counter
    (var-set next-project-id (+ project-id u1))
    
    ;; Update freelancer statistics
    (unwrap-panic (update-freelancer-stats tx-sender u1 u0 u0))
    
    (ok project-id)
  )
)

;; Milestone creation function
(define-public (create-milestone
    (project-id uint)
    (title (string-ascii 64))
    (description (string-ascii 256))
    (target-date uint))
  (let
    (
      (milestone-id (var-get next-milestone-id))
      (project-data (unwrap! (map-get? projects {project-id: project-id}) ERR-PROJECT-NOT-FOUND))
    )
    ;; Verify project ownership or client authorization
    (asserts! (or (is-eq tx-sender (get freelancer project-data))
                  (is-eq tx-sender (get client project-data))) ERR-UNAUTHORIZED)
    
    ;; Create milestone record
    (map-set project-milestones
      {project-id: project-id, milestone-id: milestone-id}
      {
        title: title,
        description: description,
        target-date: target-date,
        completion-date: none,
        is-completed: false,
        completion-proof: none,
        created-at: burn-block-height
      }
    )
    
    ;; Update milestone counter
    (var-set next-milestone-id (+ milestone-id u1))
    
    (ok milestone-id)
  )
)

;; Milestone completion function
(define-public (complete-milestone
    (project-id uint)
    (milestone-id uint)
    (completion-proof (string-ascii 128)))
  (let
    (
      (project-data (unwrap! (map-get? projects {project-id: project-id}) ERR-PROJECT-NOT-FOUND))
      (milestone-data (unwrap! (map-get? project-milestones {project-id: project-id, milestone-id: milestone-id}) ERR-MILESTONE-NOT-FOUND))
    )
    ;; Verify freelancer authorization
    (asserts! (is-eq tx-sender (get freelancer project-data)) ERR-UNAUTHORIZED)
    (asserts! (not (get is-completed milestone-data)) ERR-MILESTONE-ALREADY-EXISTS)
    
    ;; Update milestone completion
    (map-set project-milestones
      {project-id: project-id, milestone-id: milestone-id}
      (merge milestone-data {
        completion-date: (some burn-block-height),
        is-completed: true,
        completion-proof: (some completion-proof)
      })
    )
    
    ;; Update project completion rate
    (unwrap-panic (update-project-completion-rate project-id))
    
    (ok true)
  )
)

;; Client feedback submission
(define-public (submit-client-feedback
    (project-id uint)
    (rating uint)
    (communication-score uint)
    (quality-score uint)
    (timeliness-score uint)
    (comments (string-ascii 512)))
  (let
    (
      (feedback-id (var-get next-feedback-id))
      (project-data (unwrap! (map-get? projects {project-id: project-id}) ERR-PROJECT-NOT-FOUND))
    )
    ;; Verify client authorization
    (asserts! (is-eq tx-sender (get client project-data)) ERR-UNAUTHORIZED)
    
    ;; Validate rating scores (1-10 scale)
    (asserts! (and (<= rating u10) (>= rating u1)) ERR-INVALID-FEEDBACK-SCORE)
    (asserts! (and (<= communication-score u10) (>= communication-score u1)) ERR-INVALID-FEEDBACK-SCORE)
    (asserts! (and (<= quality-score u10) (>= quality-score u1)) ERR-INVALID-FEEDBACK-SCORE)
    (asserts! (and (<= timeliness-score u10) (>= timeliness-score u1)) ERR-INVALID-FEEDBACK-SCORE)
    
    ;; Create feedback record
    (map-set client-feedback
      {project-id: project-id, feedback-id: feedback-id}
      {
        client: tx-sender,
        rating: rating,
        communication-score: communication-score,
        quality-score: quality-score,
        timeliness-score: timeliness-score,
        comments: comments,
        created-at: burn-block-height
      }
    )
    
    ;; Update feedback counter
    (var-set next-feedback-id (+ feedback-id u1))
    
    ;; Update freelancer performance metrics
    (unwrap-panic (update-freelancer-performance-metrics (get freelancer project-data) rating))
    
    (ok feedback-id)
  )
)

;; Project completion function
(define-public (complete-project (project-id uint))
  (let
    (
      (project-data (unwrap! (map-get? projects {project-id: project-id}) ERR-PROJECT-NOT-FOUND))
    )
    ;; Verify freelancer authorization
    (asserts! (is-eq tx-sender (get freelancer project-data)) ERR-UNAUTHORIZED)
    
    ;; Update project status and completion date
    (map-set projects
      {project-id: project-id}
      (merge project-data {
        status: "completed",
        actual-end-date: (some burn-block-height)
      })
    )
    
    ;; Update freelancer completed projects count
    (unwrap-panic (update-freelancer-stats (get freelancer project-data) u0 u1 (get budget project-data)))
    
    (ok true)
  )
)

;; Helper function to update project completion rate
(define-private (update-project-completion-rate (project-id uint))
  (let
    (
      (total-milestones (count-project-milestones project-id))
      (completed-milestones (count-completed-milestones project-id))
      (completion-rate (if (is-eq total-milestones u0) u0 (/ (* completed-milestones u100) total-milestones)))
      (project-data (unwrap! (map-get? projects {project-id: project-id}) ERR-PROJECT-NOT-FOUND))
    )
    (map-set projects
      {project-id: project-id}
      (merge project-data {completion-rate: completion-rate})
    )
    (ok completion-rate)
  )
)

;; Helper function to update freelancer statistics
(define-private (update-freelancer-stats (freelancer principal) (new-projects uint) (completed-projects uint) (earnings uint))
  (let
    (
      (current-stats (default-to 
        {total-projects: u0, completed-projects: u0, average-rating: u0, total-earnings: u0, dispute-count: u0, success-rate: u0, last-updated: u0}
        (map-get? freelancer-stats {freelancer: freelancer})
      ))
    )
    (map-set freelancer-stats
      {freelancer: freelancer}
      {
        total-projects: (+ (get total-projects current-stats) new-projects),
        completed-projects: (+ (get completed-projects current-stats) completed-projects),
        average-rating: (get average-rating current-stats),
        total-earnings: (+ (get total-earnings current-stats) earnings),
        dispute-count: (get dispute-count current-stats),
        success-rate: (calculate-success-rate 
          (+ (get completed-projects current-stats) completed-projects)
          (+ (get total-projects current-stats) new-projects)),
        last-updated: burn-block-height
      }
    )
    (ok true)
  )
)

;; Helper function to update freelancer performance metrics
(define-private (update-freelancer-performance-metrics (freelancer principal) (new-rating uint))
  (let
    (
      (current-stats (default-to 
        {total-projects: u0, completed-projects: u0, average-rating: u0, total-earnings: u0, dispute-count: u0, success-rate: u0, last-updated: u0}
        (map-get? freelancer-stats {freelancer: freelancer})
      ))
      (current-avg (get average-rating current-stats))
      (completed-count (get completed-projects current-stats))
      (new-avg (if (is-eq completed-count u0) 
        new-rating 
        (/ (+ (* current-avg completed-count) new-rating) (+ completed-count u1))))
    )
    (map-set freelancer-stats
      {freelancer: freelancer}
      (merge current-stats {average-rating: new-avg, last-updated: burn-block-height})
    )
    (ok new-avg)
  )
)

;; Helper function to calculate success rate
(define-private (calculate-success-rate (completed uint) (total uint))
  (if (is-eq total u0) u0 (/ (* completed u100) total))
)

;; Helper function to count total milestones for a project
(define-private (count-project-milestones (project-id uint))
  ;; Simplified implementation - in a real contract, this would iterate through milestones
  u1  ;; Placeholder return value
)

;; Helper function to count completed milestones for a project
(define-private (count-completed-milestones (project-id uint))
  ;; Simplified implementation - in a real contract, this would iterate through completed milestones
  u1  ;; Placeholder return value
)

;; Read-only functions for data retrieval

;; Get project information
(define-read-only (get-project (project-id uint))
  (map-get? projects {project-id: project-id})
)

;; Get milestone information
(define-read-only (get-milestone (project-id uint) (milestone-id uint))
  (map-get? project-milestones {project-id: project-id, milestone-id: milestone-id})
)

;; Get client feedback
(define-read-only (get-feedback (project-id uint) (feedback-id uint))
  (map-get? client-feedback {project-id: project-id, feedback-id: feedback-id})
)

;; Get freelancer statistics
(define-read-only (get-freelancer-stats (freelancer principal))
  (map-get? freelancer-stats {freelancer: freelancer})
)

;; Get platform metrics
(define-read-only (get-platform-metrics (metric-type (string-ascii 32)))
  (map-get? platform-metrics {metric-type: metric-type})
)

;; Get current project counter
(define-read-only (get-next-project-id)
  (var-get next-project-id)
)

;; Get current milestone counter
(define-read-only (get-next-milestone-id)
  (var-get next-milestone-id)
)

;; Get current feedback counter
(define-read-only (get-next-feedback-id)
  (var-get next-feedback-id)
)

