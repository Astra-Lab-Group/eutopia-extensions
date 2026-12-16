;;; eutopia-workflow — a sequence of steps a task runs.
;;;
;;; Written from docs/reference/workflow.md. A workflow is a name and an ordered list of
;;; steps; each step names what it needs and what it produces. The workflow does not
;;; interpret the steps: it runs them in the order they declare, hands each one what its
;;; declaration asks for, and records what each produced.
;;;
;;; A workflow is a value, not a file the harness reads.
;;;
;;; "The order of a workflow is what its declaration says. The harness does not infer it
;;; from what steps consume and produce" — so there is no ordering function here that reads
;;; the products; the list is walked in order.
;;;
;;; "A workflow whose step fails does not continue past it." There is no option to continue.
;;;
;;; "It is not a second loop. The steps it runs are the steps the composition defines." A
;;; workflow calls what it is given and knows nothing else; it grants a step nothing.

(define-module (eutopia workflow)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:export (component-provides component-version
            workflow-effect-body workflow-service
            ;; a step, and a workflow
            workflow-step workflow-step? workflow-step-field
            workflow-make workflow?
            workflow-name workflow-steps
            ;; building and running
            workflow-build workflow-unmet-needs
            workflow-run
            workflow-result? workflow-result-status
            workflow-result-products workflow-result-steps
            workflow-result-failure
            ;; the keyword forms the contract is written in
            name needs produces run steps))

(define-syntax name (syntax-rules () ((_ value) (list 'name value))))
(define-syntax needs (syntax-rules () ((_ value) (list 'needs value))))
(define-syntax produces (syntax-rules () ((_ value) (list 'produces value))))
(define-syntax run (syntax-rules () ((_ value) (list 'run value))))
(define-syntax steps (syntax-rules () ((_ value) (list 'steps value))))

(define (field fields key)
  "KEY's value in FIELDS — an alist of (key value) pairs."
  (let ((p (and (list? fields) (assq key fields))))
    (and p (cadr p))))

;; ---------------------------------------------------------------------------
;; A step is a value
;; ---------------------------------------------------------------------------
;;
;; "A step is a value: a name, the names it needs, the names it produces, and a procedure."
;; `needs` and `produces` are names, not types.

(define (workflow-step . fields)
  "A step: its name, the names it needs, the names it produces, and the procedure.

   `run` is handed a (name . value) table of exactly what `needs` names and answers with a
   table of what `produces` names."
  (let ((n (field fields 'name))
        (r (field fields 'run)))
    (when (not n) (error "workflow: a step needs a name"))
    (when (not (procedure? r)) (error "workflow: a step needs a run procedure"))
    (list 'workflow-step
          (list 'name n)
          (list 'needs (or (field fields 'needs) '()))
          (list 'produces (or (field fields 'produces) '()))
          (list 'run r))))

(define (workflow-step? x) (and (pair? x) (eq? (car x) 'workflow-step)))

(define (workflow-step-field step key)
  "A field of STEP: name, needs, produces or run."
  (field (cdr step) key))

;; ---------------------------------------------------------------------------
;; A workflow
;; ---------------------------------------------------------------------------

(define (workflow-make . fields)
  "A workflow: a name and an ordered list of steps. The list is the order."
  (list 'workflow
        (list 'name (or (field fields 'name) "workflow"))
        (list 'steps (or (field fields 'steps) '()))))

(define (workflow? x) (and (pair? x) (eq? (car x) 'workflow)))
(define (workflow-name w) (field (cdr w) 'name))
(define (workflow-steps w) (field (cdr w) 'steps))

;; ---------------------------------------------------------------------------
;; Building: a need no earlier step produced
;; ---------------------------------------------------------------------------
;;
;; "a step that needs something no earlier step produced is a workflow that cannot run,
;; and that is reported when the workflow is built, not when it is half-run."
;;
;; The names available before a step are the initial products plus what earlier steps
;; produced. A name the step needs that is not among them is unmet, and the answer names it
;; together with the step that asked for it.

(define (names-produced step)
  (field (cdr step) 'produces))

(define (names-needed step)
  (field (cdr step) 'needs))

(define (workflow-unmet-needs workflow initial-products)
  "The names a workflow needs and no earlier step (nor the initial products) produced.

   Answers a list of (step-name . name) pairs; empty when the workflow can run."
  (let loop ((rest (workflow-steps workflow))
             (available (map car (or initial-products '())))
             (unmet '()))
    (cond
     ((null? rest) (reverse unmet))
     (else
      (let* ((step (car rest))
             (missing (filter (lambda (n) (not (memq n available)))
                              (names-needed step)))
             (more (map (lambda (n) (cons (field (cdr step) 'name) n)) missing)))
        (loop (cdr rest)
              (append available (names-produced step))
              (append more unmet)))))))

(define (workflow-build workflow initial-products)
  "Check every step's need, and answer the workflow when it can run.

   A need no earlier step produced is reported here, with the step that asked for it —
   not when the workflow is half-run."
  (let ((unmet (workflow-unmet-needs workflow initial-products)))
    (if (null? unmet)
        workflow
        (throw 'workflow-unmet-needs
               (format #f "workflow: ~a needs ~a, which no earlier step produced"
                       (caar unmet) (cdar unmet))))))

;; ---------------------------------------------------------------------------
;; Running
;; ---------------------------------------------------------------------------

(define (workflow-result . fields)
  ;; FIELDS is a keyword/value sequence: (status 'ok products table ...).
  (define (val key)
    (let loop ((rest fields))
      (cond ((null? rest) #f)
            ((eq? (car rest) key) (and (pair? (cdr rest)) (cadr rest)))
            (else (loop (cdr rest))))))
  (list 'workflow-result
        (list 'status (val 'status))
        (list 'products (val 'products))
        (list 'steps (val 'steps))
        (list 'failure (val 'failure))))

(define (workflow-result? x) (and (pair? x) (eq? (car x) 'workflow-result)))
(define (workflow-result-status r) (field (cdr r) 'status))
(define (workflow-result-products r) (field (cdr r) 'products))
(define (workflow-result-steps r) (field (cdr r) 'steps))
(define (workflow-result-failure r) (field (cdr r) 'failure))

(define (assoc-table table names)
  "The entries of TABLE named by NAMES — what a step is handed."
  (filter (lambda (p) (and (pair? p) (memq (car p) names))) table))

(define (workflow-run workflow initial-products)
  "Run WORKFLOW with INITIAL-PRODUCTS.

   Steps run in the order the declaration gives. A step is handed only the entries its
   `needs` names; what it answers joins the shared table. A step that raises (succeeds but
   reports `failed`) stops the run: what ran before it stands, and the failure carries the
   step's declaration."
  (let loop ((rest (workflow-steps workflow))
             (table (or initial-products '()))
             (done '()))
    (cond
     ((null? rest)
      (workflow-result 'status 'ok 'products table 'steps (reverse done) 'failure #f))
     (else
      (let* ((step (car rest))
             (res (catch #t
                    (lambda () (cons 'ok (apply (workflow-step-field step 'run)
                                                (list (assoc-table table (names-needed step))))))
                    (lambda (key . args) (cons 'failed (cons key args))))))
        (if (eq? (car res) 'ok)
            (let* ((out (cdr res))
                   (entries (if (list? out) (filter pair? out) '())))
              (loop (cdr rest)
                    (append table entries)
                    (cons (list (cons 'name (workflow-step-field step 'name))
                                (cons 'products entries))
                          done)))
            (workflow-result 'status 'failed 'products table
                             'steps (reverse done)
                             'failure (list (list 'step (workflow-step-field step 'name))
                                            (list 'declaration step)
                                            (list 'error (cdr res))))))))))

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-workflow))
(define (component-version) "0.1.0")

(define (workflow-service ctx config)
  "What a consumer of this component may call."
  (list 'service
        (cons 'make workflow-make)
        (cons 'step workflow-step)
        (cons 'build workflow-build)
        (cons 'unmet-needs workflow-unmet-needs)
        (cons 'run workflow-run)))

(define (workflow-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-workflow (workflow-service ctx config)))
