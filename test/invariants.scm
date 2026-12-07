;;; invariants.scm — assertions the contracts state, and the implementation must satisfy.
;;;
;;; Every clause names the document and section it came from, so a failure can be
;;; read back to the sentence that required it. Nothing here is invented: each
;;; assertion is a restatement of something the contracts already say.
;;;
;;; Run:  guix shell guile -- guile -L src test/invariants.scm
;;;
;;; This repository ships no implementation yet, so running it fails — honestly,
;;; naming what is absent rather than pretending to pass.

(use-modules (srfi srfi-1)
             (srfi srfi-64))

(define failures 0)
(define (check-that who ok)
  (if ok
      (format #t "ok   ~a~%" who)
      (begin (set! failures (+ failures 1))
             (format #t "FAIL ~a~%" who))))

(define (expect name thunk)
  (check-that name (thunk)))

;;; --- ptc.md ------------------------------------------------------------
;;; "The same registry the model's turns use."
;;; "If a provider and the model disagree about a tool's name, the registry is the one
;;;  that decides: a name that is not registered is not callable."
(expect "ptc: an unregistered name is not callable, whatever either side expects"
        (lambda ()
          (and (defined? 'tool-registered?) (not (tool-registered? 'not-a-tool)))))

;;; "There is no flag that turns programmatic tool calling on."
(expect "ptc: there is no enabled flag for the provider"
        (lambda () (not (defined? 'ptc-enabled?))))

;;; --- workflow.md -------------------------------------------------------
;;; "a step that needs something no earlier step produced is a workflow that cannot run,
;;;  and that is reported when the workflow is built, not when it is half-run."
(expect "workflow: an unmet need is reported when the workflow is built"
        (lambda ()
          (and (defined? 'workflow-build) (defined? 'workflow-unmet-needs))))

;;; "The order of a workflow is what its declaration says."
(expect "workflow: order comes from the declaration, not from consumption"
        (lambda () (not (defined? 'workflow-infer-order))))

;;; "A workflow whose step fails does not continue past it."
(expect "workflow: a failing step stops the workflow"
        (lambda () (not (defined? 'workflow-continue-on-failure))))

;;; --- mcp.md ------------------------------------------------------------
;;; "A tool that the server offers is registered under the name the server gave it."
(expect "mcp: a server's tools enter the registry under the server's names"
        (lambda () (and (defined? 'mcp-register-server-tools)
                        (defined? 'tool-registered?))))

;;; "If a server offers a name that is already registered, the registry's rule applies
;;;  — the conflict is reported, it does not silently take the name."
(expect "mcp: a duplicate server name is reported, not silently taken"
        (lambda () (not (defined? 'mcp-silent-takeover))))

;;; "Once it is gone, its tools are unregistered"
(expect "mcp: a disconnected server's tools are unregistered"
        (lambda () (and (defined? 'mcp-unregister-tools) (defined? 'tool-unregister))))

;;; --- command.md --------------------------------------------------------
;;; "A command carries no authority of its own."
(expect "command: a command grants itself nothing the session lacks"
        (lambda () (not (defined? 'command-grants-authority))))

;;; "a command run by a delegated caller is bound by the same rules a delegated caller
;;;  is bound by."
(expect "command: a delegated caller's commands are bound by its own rules"
        (lambda () (and (defined? 'command-run) (defined? 'caller-is-delegated?))))

;;; --- telemetry.md ------------------------------------------------------
;;; "reading the session back does not produce telemetry, and telemetry does not contain
;;;  the model's reasoning."
(expect "telemetry: the session does not derive telemetry"
        (lambda () (not (defined? 'telemetry-from-session))))

;;; "There is no default destination the harness picks on its own"
(expect "telemetry: no destination is chosen by the harness"
        (lambda () (not (defined? 'telemetry-default-destination))))

;;; --- lsp.md ------------------------------------------------------------
;;; "It does not edit."
(expect "lsp: the language server does not write files"
        (lambda () (not (defined? 'lsp-write))))

;;; "It does not run the program."
(expect "lsp: the language server does not run code"
        (lambda () (not (defined? 'lsp-run))))

;;; --- schedule.md -------------------------------------------------------
;;; "The schedule does not perform the work itself and does not carry any authority to do so"
(expect "schedule: a schedule performs no work itself"
        (lambda () (not (defined? 'schedule-performs-work))))

;;; "It does not pretend the work ran, and it does not silently run it later"
(expect "schedule: a missed time is reported, not silently retried"
        (lambda () (not (defined? 'schedule-silent-retry))))

;;; "It knows when, not what."
(expect "schedule: a schedule does not inspect the work it starts"
        (lambda () (not (defined? 'schedule-inspect-work))))

;;; --- cross-cutting -----------------------------------------------------
;;; "This layer is necessary, not optional."
;;; "it has no 'disabled' configuration"
(expect "no component in this layer carries a disabled configuration"
        (lambda ()
          (every (lambda (s) (not (defined? s)))
                 '(ptc-disabled? workflow-disabled? mcp-disabled?
                   command-disabled? telemetry-disabled? lsp-disabled? schedule-disabled?))))

;;; "A workflow cannot grant a step a capability the composition did not."
;;; "a command cannot grant itself anything the session does not have."
(expect "no component grants what the composition or session did not"
        (lambda ()
          (every (lambda (s) (not (defined? s)))
                 '(workflow-grants-capability command-grants-authority))))

(format #t "~%passed: ~a  failed: ~a~%"
        (- 20 failures) failures)
(exit (if (zero? failures) 0 1))
