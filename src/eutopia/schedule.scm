;;; eutopia-schedule — work that starts at a time rather than on request.
;;;
;;; Written from docs/reference/schedule.md. A schedule says when work should start: at a
;;; time, after an interval, or when something else finishes. It does not decide what the
;;; work is — the work is whatever was named, and the schedule is only the reason it starts
;;; when it does.
;;;
;;; "A schedule is a value in the composition." There is no schedule file the harness reads
;;; and no schedule of its own.
;;;
;;; "The schedule does not wait." Who holds a clock and asks the question is not this
;;; component's business: a long-running thing — a backend, a daemon, a host — takes the
;;; answer and asks the instance to start that work.
;;;
;;; "A schedule does not know what it schedules." It knows when, not what: it knows the
;;; work by its name and does not inspect it.

(define-module (eutopia schedule)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:export (component-provides component-version component-config
            schedule-effect-body schedule-service
            ;; a schedule is a value
            schedule-at schedule-after schedule-when
            schedule? schedule-field schedule-names
            ;; the one question it answers
            schedule-due?
            ;; the keyword forms the contract is written in
            work))

(define-syntax work (syntax-rules () ((_ value) (list 'work value))))

(define (field fields key)
  ;; A field is a (key value) two-element list, or a dotted pair; both read back the same.
  (let ((p (and (list? fields) (assq key fields))))
    (cond ((not p) #f)
          ((null? (cdr p)) #t)
          ((pair? (cdr p)) (if (null? (cddr p)) (cadr p) (cdr p)))
          (else (cdr p)))))

;; ---------------------------------------------------------------------------
;; A schedule is a value
;; ---------------------------------------------------------------------------
;;
;; Three forms, each a value:
;;   (schedule-at time work...)        — the work starts at that time
;;   (schedule-after interval work...) — the work starts that long after it last did
;;   (schedule-when event work...)     — the work starts when that other thing is done
;;
;; WORK names are symbols: "it knows the workflow by the name it was given". A schedule
;; carries no procedure and inspects nothing.

(define (schedule-make kind when works)
  ;; Fields are dotted pairs here, so a value that is itself a list (the work names) reads
  ;; back as a list rather than being taken for a two-element field.
  (list 'schedule
        (cons 'kind kind)
        (cons 'when when)
        (cons 'work (map (lambda (w) (if (pair? w) (cadr w) w)) works))
        (cons 'last #f)))

(define (schedule-at t . works) (schedule-make 'at t works))
(define (schedule-after i . works) (schedule-make 'after i works))
(define (schedule-when event . works) (schedule-make 'when event works))

(define (schedule? x) (and (pair? x) (eq? (car x) 'schedule)))
(define (schedule-field s k)
  "KEY's value in schedule S. The fields are dotted pairs, so the cdr is the value."
  (let ((p (assq k (cdr s)))) (and p (cdr p))))
(define (schedule-names s) (schedule-field s 'work))

;; ---------------------------------------------------------------------------
;; The one question it answers
;; ---------------------------------------------------------------------------
;;
;; (schedule-due? schedule now) => the names whose time has come, or '().
;;
;; It is given NOW by whoever asks: "the schedule does not wait". A schedule that could not
;; start its work at the appointed time reports that — the names it answers with are the
;; answer, and what ran is the instance's.

(define (schedule-due? s now)
  "The names of WORKS whose time has come at NOW, or '().

   The schedule answers when; the caller supplies now and acts on the answer."
  (let ((kind (schedule-field s 'kind))
        (when (schedule-field s 'when))
        (names (schedule-names s)))
    (cond
     ((eq? kind 'at)
      ;; Due once the clock has reached the time it names.
      (if (>= now when) names '()))
     ((eq? kind 'after)
      ;; Due once the interval has passed since it last started.
      (let ((last (schedule-field s 'last)))
        (if (or (not last) (>= (- now last) when)) names '())))
     ((eq? kind 'when)
      ;; Due when that other thing is done; the caller says it is by passing its name.
      (if (equal? now when) names '()))
     (else '()))))

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-schedule))
(define (component-config)
  "What this component's configuration fields are (configuration.md §What a field accepts)."
  '((schedules ((type list)))))
(define (component-version) "0.2.0")

;; schedule.md §A schedule is a value in the composition: "A deployment that wants one names
;; it where it names its tools; the harness does not read a schedule file and does not keep
;; its own." So the schedules a deployment carries are declared in this component's config,
;; each as the schedule value it is — and the service answers that roster. A deployment that
;; names none declares none: an empty list, never an invented schedule.
(define (config-schedules config)
  "The schedule values CONFIG declares, in the order it declares them.

   A field's value may be the value itself or a list wrapping it — `(schedules (s))` written
   by hand, `(schedules s1 s2)` written flat, and `(schedules ((s1 s2)))` a builder produced
   are all the same declaration. So the whole tail is read, not its first element."
  (let ((p (and (list? config) (assq 'schedules config))))
    (define (collect v)
      (cond ((schedule? v) (list v))
            ((list? v) (append-map collect v))
            (else '())))
    (collect (and p (cdr p)))))

(define (schedule-name s)
  "What a schedule calls itself: the work names it starts. A schedule knows the work by the
   name it was given, and that is what a surface can show."
  (schedule-field s 'work))

(define (schedule-row s)
  "One schedule as a surface reads it: when, and what it starts.

   The work names are a vector so the wire writes one element as a one-element array: a
   single-element list reads back as that element alone, losing that it was a list."
  (list (cons 'kind (schedule-field s 'kind))
        (cons 'when (schedule-field s 'when))
        (cons 'work (let ((w (schedule-field s 'work)))
                      (if (list? w)
                          (list->vector
                           (map (lambda (x) (if (symbol? x) (symbol->string x) x)) w))
                          (vector))))))

(define (schedule-service ctx config)
  "What a consumer of this component may call.

   `schedules` answers the ones this deployment declared; `due?` is the one question the
   component asks of them, given the time."
  (list 'service
        (cons 'at schedule-at)
        (cons 'after schedule-after)
        (cons 'when schedule-when)
        (cons 'due? schedule-due?)
        ;; schedule.md §Composition: what the deployment declared, as a surface reads it —
        ;; when it is due and the work names it starts, not the record's own fields.
        (cons 'schedules (lambda () (map schedule-row (config-schedules config))))
        ;; what is due at NOW, by the work names it starts — the caller supplies the time
        (cons 'due-at
              (lambda (now)
                (append-map (lambda (s)
                              (let ((names (schedule-due? s now)))
                                (and (pair? names) (list (cons (schedule-row s) names)))))
                            (config-schedules config))))))

(define (schedule-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-schedule (schedule-service ctx config)))
