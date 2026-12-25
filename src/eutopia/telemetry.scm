;;; eutopia-telemetry — what a running instance did, in a form that can be read afterwards.
;;;
;;; Written from docs/reference/telemetry.md. A trace follows one work through the
;;; instance — the call it made, the tool it ran, the step it took — and a metric is a
;;; number about the instance taken at a point in time.
;;;
;;; "Telemetry observes. It does not decide, does not retry, and does not change what an
;;; instance does."
;;;
;;; "The record is separate from the session ... neither is derived from the other:
;;; reading the session back does not produce telemetry, and telemetry does not contain the
;;; model's reasoning."
;;;
;;; "A record is a typed event: a name, fields, and when it happened." An OpenTelemetry
;;; exporter is a sink, not this component: the destination is a procedure, and nothing
;;; here knows a destination exists.

(define-module (eutopia telemetry)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:export (component-provides component-version
            telemetry-effect-body telemetry-service
            ;; a record is a typed event
            make-event event? event-name event-fields event-at
            make-metric metric? metric-name metric-value metric-at
            ;; a metric, a trace, and a sink
            metric event metric-construct
            make-trace trace-add-event trace-events
            make-sink-register
            telemetry-observe!
            ;; the keyword forms the contract is written in
            name fields at value))

(define-syntax name (syntax-rules () ((_ value) (list 'name value))))
(define-syntax fields (syntax-rules () ((_ value) (list 'fields value))))
(define-syntax at (syntax-rules () ((_ value) (list 'at value))))
(define-syntax value (syntax-rules () ((_ value) (list 'value value))))

(define (field fields key)
  "KEY's value in FIELDS. Fields are (key value) two-element lists or dotted pairs; a value
   that is itself a list is kept whole (a two-element list whose car is a pair is a value,
   not a field)."
  (let ((p (and (list? fields) (assq key fields))))
    (cond ((not p) #f)
          ((null? (cdr p)) #t)
          ;; `(key . value)` — a dotted pair is not a proper list, and its cdr is the value.
          ;; Checked before cddr, which would fail on an improper list.
          ((not (list? (cdr p))) (cdr p))
          ;; `(key value)` — two elements, value is anything
          ((null? (cddr p)) (cadr p))
          (else (cdr p)))))

;; ---------------------------------------------------------------------------
;; A record is a typed event
;; ---------------------------------------------------------------------------
;;
;; "A record is a typed event: a name, fields, and when it happened." A metric is a number
;; about the instance taken at a point in time.

(define (make-event . args)
  "A typed event: its name, its fields, and when it happened."
  (let ((n (field args 'name))
        (f (field args 'fields))
        (t (field args 'at)))
    (when (not n) (error "telemetry: an event needs a name"))
    (list 'telemetry-event (list 'name n) (list 'fields f) (list 'at t))))

(define (event? x) (and (pair? x) (eq? (car x) 'telemetry-event)))
(define (event-name e) (field (cdr e) 'name))
(define (event-fields e) (field (cdr e) 'fields))
(define (event-at e) (field (cdr e) 'at))

(define (make-metric . args)
  "A metric: a name, a value, and when it was taken."
  (let ((n (field args 'name))
        (v (field args 'value))
        (t (field args 'at)))
    (when (not n) (error "telemetry: a metric needs a name"))
    (list 'telemetry-metric (list 'name n) (list 'value v) (list 'at t))))

(define (metric? x) (and (pair? x) (eq? (car x) 'telemetry-metric)))
(define (metric-name m) (field (cdr m) 'name))
(define (metric-value m) (field (cdr m) 'value))
(define (metric-at m) (field (cdr m) 'at))

;; The names `metric` and `event` answer the constructors, because a deployment writes
;; them that way (telemetry.md §What a record is: `(event (name . step) (at . t))`).
(define (metric . args) (apply make-metric args))
(define (event . args) (apply make-event args))
(define (metric-construct . args) (apply make-metric args))

;; ---------------------------------------------------------------------------
;; A trace is a list of events, in order
;; ---------------------------------------------------------------------------
;;
;; "A trace is the list of events that followed one work, in order."

(define (make-trace)
  "A trace: the events of one work, in the order they happened."
  (cons 'telemetry-trace '()))

(define (trace-events tr) (cdr tr))

(define (trace-add-event tr e)
  "Append E to TR. \"A trace follows one work through the instance.\""
  (set-cdr! tr (append (cdr tr) (list e)))
  tr)

;; ---------------------------------------------------------------------------
;; The destination is a sink
;; ---------------------------------------------------------------------------
;;
;; "The destination is a procedure: a sink. It is handed the events and does what the
;; deployment chose ... The sink is the whole of the destination; nothing else in this
;; component knows a destination exists."
;;
;; "There is no default destination the harness picks on its own."

(define *sinks* '())

(define (make-sink-register)
  "Return a procedure that registers a sink: a procedure of the records. #f removes it.

   A sink is the whole of the destination. The component holds no default."
  (lambda (sink)
    (if (not sink)
        (set! *sinks* '())
        (set! *sinks* (cons sink *sinks*)))
    sink))

(define (telemetry-observe! record)
  "Hand RECORD to every registered sink.

   \"Telemetry observes. It does not decide, does not retry\": a sink that fails does not
   change the record and does not change what the instance does."
  (for-each (lambda (sink) (sink record)) *sinks*)
  record)

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-telemetry))
(define (component-version) "0.1.0")

(define (telemetry-service ctx config)
  "What a consumer of this component may call."
  (list 'service
        (cons 'event make-event)
        (cons 'metric make-metric)
        (cons 'trace make-trace)
        (cons 'trace-add-event trace-add-event)
        (cons 'sink (make-sink-register))
        (cons 'observe! telemetry-observe!)))

(define (telemetry-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-telemetry (telemetry-service ctx config)))
