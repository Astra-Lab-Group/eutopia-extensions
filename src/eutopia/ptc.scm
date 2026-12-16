;;; eutopia-ptc — the harness calls its own tools from code.
;;;
;;; Written from docs/reference/ptc.md. A `ptc` provider hands the model a callable that
;;; takes the arguments, runs the tool, and returns its result — so a tool that is already
;;; part of the session is reachable from a step the loop runs rather than only from a turn
;;; the model writes.
;;;
;;; The provider is one of the sources a step is assembled from. It is not a second loop, and
;;; it does not decide what a step may contain: that is the composition, which names the
;;; tools and the providers together.
;;;
;;; `ptc` is a seam, and the code that runs is a runtime's. The component names no language:
;;; what executes a program is a runtime, and a runtime declares what it speaks. A runtime is
;;; registered, not a component — it joins the table the way a format joins eutopia-llm's and
;;; a backend joins eutopia-storage's. Several runtimes may be loaded at once; a step selects
;;; exactly one.
;;;
;;; The same registry the model's turns use. A tool is registered once per instance and the
;;; callable reaches it by name — there is no separate catalogue for code to call from, and
;;; so no place where a tool could be available to the model but not to the code, or the
;;; reverse. If a provider and the model disagree about a tool's name, the registry is the
;;; one that decides.

(define-module (eutopia ptc)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (ice-9 sandbox)
  #:export (component-provides component-version
            ptc-effect-body ptc-service
            ptc-provider
            ptc-callable ptc-call ptc-known-tool?
            ;; runtimes: a seam, and what a runtime declares
            ptc-register-runtime! ptc-runtime-named ptc-runtimes
            ptc-runtime-select! ptc-runtime-language ptc-runtime-program-format
            ;; the built-in runtime
            make-scheme-runtime
            ;; the keyword forms the contract is written in
            registry step))

(define-syntax registry
  (syntax-rules () ((_ value) (list 'registry value))))

(define-syntax step
  (syntax-rules () ((_ value) (list 'step value))))

(define (field fields key)
  (let ((p (assq key fields)))
    (and p (cadr p))))

;; ---------------------------------------------------------------------------
;; Runtimes
;; ---------------------------------------------------------------------------
;;
;; "A runtime is registered, not a component. It joins the table the way a format joins
;; eutopia-llm's and a backend joins eutopia-storage's; the built-in runtime arrives through
;; the same call as one a deployment writes."
;;
;; "Several runtimes may be loaded at once, and a step selects exactly one."

;; name -> runtime. A second registration of the same name replaces the first: registration
;; is by name, like every other registry here.
(define *runtimes* '())

(define (ptc-register-runtime! name runtime)
  "Register RUNTIME under NAME and return it."
  (set! *runtimes* (cons (cons name runtime) (remove (lambda (p) (eq? (car p) name)) *runtimes*)))
  runtime)

(define (ptc-runtime-named name)
  "The runtime registered under NAME, or #f."
  (let ((hit (assq name *runtimes*))) (and hit (cdr hit))))

(define (ptc-runtimes) (map car (reverse *runtimes*)))

(define (ptc-runtime-select! name)
  "Select the runtime a step will use. One runtime is in use at a time: this is the
   composition's value, not a per-call switch."
  (let ((r (ptc-runtime-named name)))
    (if r r (error "ptc: no runtime registered under" name))))

(define (ptc-runtime-language runtime) (field runtime 'language))
(define (ptc-runtime-program-format runtime) (field runtime 'program-format))

;; ---------------------------------------------------------------------------
;; The built-in runtime: Guile Scheme
;; ---------------------------------------------------------------------------
;;
;; "The component ships one runtime: Guile Scheme. It is the default a deployment gets
;; without naming anything."
;;
;; A program is a Scheme expression evaluated in a sandbox module built from the step's
;; tools: each tool the step carries is bound by name to a procedure of the arguments the
;; model chose. (ice-9 sandbox) gives eval-in-sandbox and a time limit; that is a soft
;; bound — the isolation a process boundary gives is eutopia-sandbox's, not this runtime's.

(define (ptc-sandbox-procedure provider name)
  "The procedure a program calls for tool NAME: it runs the tool and returns its result."
  (lambda args (provider name args #f)))

(define (make-scheme-runtime provider step)
  "The built-in runtime. PROVIDER runs a tool by name; STEP is the admitted step, whose
   tools are the ones a program can call."
  (list
   (cons 'language "scheme")
   (cons 'program-format 'script)
   (cons 'run
         (lambda (program)
           (let ((m (make-sandbox-module (list (list '(guile) 'apply 'map 'for-each)))))
             ;; Each tool the step carries is callable by its name; a tool it does not
             ;; carry is not bound, so the registry's answer stands.
             (for-each
              (lambda (name)
                (module-define! m name (ptc-sandbox-procedure provider name)))
              (ptc-step-tool-names step))
             (eval-in-sandbox program #:module m))))))

;; ---------------------------------------------------------------------------
;; The provider's callable
;; ---------------------------------------------------------------------------

(define (ptc-step-tool-names step)
  "The names of the tools STEP carries — the set the composition gave it."
  (let ((declared (let ((p (assq 'tools (cdr step)))) (and p (cdr p)))))
    (if (list? declared)
        (filter-map (lambda (spec)
                      (let ((q (assq 'name (cdr spec))))
                        (and q (cdr q))))
                    declared)
        '())))

(define (ptc-known-tool? step name)
  "Whether the step STEP carries a tool named NAME."
  (and (memq name (ptc-step-tool-names step)) #t))

;; "A provider is configuration, not a capability toggle. Which provider is in use is a value
;; in the composition. There is no flag that turns programmatic tool calling on."
(define (ptc-provider registry step)
  "The callable a step hands the model. REGISTRY is the instance's tool registry; STEP is
   the admitted step, whose tools are the ones this provider can reach.

   It is a procedure of (name args signal) → the tool's result; a name the step does not
   carry is an error, reported the way any other error in the session is reported."
  (lambda (name arguments signal)
    (cond
     ((not (ptc-known-tool? step name))
      ;; "Calling a tool the caller's step does not carry is an error, reported the way any
      ;; other error in the session is reported: it does not replace the result, and it does
      ;; not end the step."
      (error "ptc: the step does not carry a tool named " name))
     (else
      ;; The registry executes: validation, dispatch, and the result in the shape the
      ;; registry gives a call. The provider adds no policy of its own.
      ((service-ref registry 'execute!) name arguments signal)))))

(define (ptc-callable provider name . args)
  "One call: NAME with ARGS, through the PROVIDER.

   A convenience over the provider procedure: the caller gives the arguments the model
   chose and gets the tool's result, and nothing about how it was produced."
  (provider name args #f))

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-ptc))
(define (component-version) "0.1.0")

(define (ptc-service ctx config)
  "What a consumer of this component may call.

   The provider is built from the registry and the step it is given — `provider` is a
   procedure of (registry, step) → the callable. The runtimes are a table a deployment adds
   to; the built-in one is registered with the same call."
  (ptc-register-runtime! 'scheme (make-scheme-runtime ptc-provider #f))
  (list 'service
        (cons 'provider ptc-provider)
        (cons 'known-tool? ptc-known-tool?)
        (cons 'call ptc-callable)
        (cons 'register-runtime! ptc-register-runtime!)
        (cons 'runtimes ptc-runtimes)
        (cons 'select-runtime! ptc-runtime-select!)))

(define (ptc-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-ptc (ptc-service ctx config)))
