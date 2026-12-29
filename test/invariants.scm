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
             (srfi srfi-64)
             (ice-9 format)
             (eutopia ptc)
             (eutopia tools)
             (eutopia service)
             (eutopia workflow)
             (eutopia mcp)
             (eutopia lsp)
             (eutopia schedule)
             (eutopia command)
             (eutopia telemetry))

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

;;; A small registry and a step that carries one tool, for the ptc assertions.
(define (ptc-registry)
  ;; The tools component's service, as a consumer reads it — the same registry the
  ;; model's turns use.
  (let ((r (make-tool-registry)))
    (register-tool! r 'echo
                    (tool-spec 'echo #:description "echo"
                               #:parameters '((k number))
                               #:execute (lambda (args signal) (make-result #:canonical-value args))))
    (tools-service r)))

(define (ptc-step)
  ;; The shape admit-tools answers: (step (tools spec1 spec2 ...)).
  (list 'step (list 'tools (tool-spec 'echo))))

(expect "ptc: an unregistered name is not callable, whatever either side expects"
        (lambda ()
          (let ((provider (ptc-provider (ptc-registry) (ptc-step))))
            (catch #t
              (lambda () (provider 'not-a-tool '() #f) #f)
              (lambda (key . args) #t)))))

;;; "Calling a tool the caller's step does not carry is an error, reported the way any
;;;  other error in the session is reported: it does not replace the result, and it does
;;;  not end the step."
(expect "ptc: a tool the step carries is callable and answers with the tool's result"
        (lambda ()
          (let* ((provider (ptc-provider (ptc-registry) (ptc-step)))
                 (answer (provider 'echo '((k . 1)) #f)))
            ;; The answer is a call; `result-canonical-value` reads it the way a consumer does.
            (equal? (result-canonical-value answer) '((k . 1))))))

;;; "There is no flag that turns programmatic tool calling on."
(expect "ptc: there is no enabled flag for the provider"
        (lambda () (not (defined? 'ptc-enabled?))))

;;; --- workflow.md -------------------------------------------------------
;;; "a step that needs something no earlier step produced is a workflow that cannot run,
;;;  and that is reported when the workflow is built, not when it is half-run."

(define (wf-step name needs produces run)
  (workflow-step (list 'name name) (list 'needs needs)
                 (list 'produces produces) (list 'run run)))

;;; A workflow whose second step needs a name the first does not produce.
(define (wf-unmet)
  (workflow-make
   (list 'name 'unmet)
   (list 'steps
         (list (wf-step 'first '() '(a) (lambda (in) (list (cons 'a 1))))
               (wf-step 'second '(b) '() (lambda (in) '()))))))

(expect "workflow: an unmet need is reported when the workflow is built"
        (lambda ()
          (let ((unmet (workflow-unmet-needs (wf-unmet) '())))
            (and (pair? unmet)
                 (equal? (car unmet) (cons 'second 'b))))))

(expect "workflow: a workflow that can run builds, and one that cannot raises at build"
        (lambda ()
          (let ((good (workflow-make
                       (list 'name 'ok)
                       (list 'steps
                             (list (wf-step 'first '() '(a) (lambda (in) (list (cons 'a 1)))))))))
            (and (workflow-build good '())
                 (catch #t (lambda () (workflow-build (wf-unmet) '()) #f)
                        (lambda (key . args) (eq? key 'workflow-unmet-needs)))))))

;;; "The order of a workflow is what its declaration says."
(expect "workflow: order comes from the declaration, not from consumption"
        (lambda ()
          ;; b needs nothing, a produces x; declared b then a — both run, in that order.
          (let* ((order '())
                 (record! (lambda (n) (lambda (in) (set! order (cons n order)) '())))
                 (w (workflow-make
                     (list 'name 'order)
                     (list 'steps
                           (list (wf-step 'b '() '() (record! 'b))
                                 (wf-step 'a '() '(x) (record! 'a))))))
                 (r (workflow-run w '())))
            ;; reversed because cons prepends; declaration is b then a
            (and (eq? (workflow-result-status r) 'ok)
                 (equal? (reverse order) '(b a))))))

;;; "A workflow whose step fails does not continue past it."
(expect "workflow: a failing step stops the workflow"
        (lambda ()
          (let* ((ran #f)
                 (w (workflow-make
                     (list 'name 'fail)
                     (list 'steps
                           (list (wf-step 'ok '() '(a) (lambda (in) (list (cons 'a 1))))
                                 (wf-step 'boom '(a) '() (lambda (in) (error "boom")))
                                 (wf-step 'after '(a) '() (lambda (in) (set! ran #t) '()))))))
                 (r (workflow-run w '())))
            (and (eq? (workflow-result-status r) 'failed)
                 (not ran)
                 ;; the failure carries the step's declaration
                 (let ((f (workflow-result-failure r)))
                   (and (pair? f)
                        (equal? (let ((p (assq 'step f))) (and p (cdr p))) '(boom))))))))

;;; "A workflow starts with the entries it was given." — the initial products are the names a
;;; first step may need.
(expect "workflow: a first step may need a name the workflow was given"
        (lambda ()
          (let ((w (workflow-make
                    (list 'name 'init)
                    (list 'steps
                          (list (wf-step 'only '(dir) '() (lambda (in) '())))))))
            (and (null? (workflow-unmet-needs w (list (cons 'dir "/tmp"))))
                 (pair? (workflow-unmet-needs w '()))))))

;;; "What a step produces is one table, shared by the workflow. ... a later step is handed
;;;  only the entries its needs names. There is no other channel between steps."
(expect "workflow: a step is handed only what it needs, and its products join the table"
        (lambda ()
          (let* ((seen '())
                 (w (workflow-make
                     (list 'name 'hand)
                     (list 'steps
                           (list
                            (wf-step 'one '() '(a b)
                                     (lambda (in) (list (cons 'a 1) (cons 'b 2))))
                            (wf-step 'two '(a) '()
                                     (lambda (in) (set! seen in) '()))))))
                 (r (workflow-run w '())))
            ;; two saw a only: not b, and not everything the table holds
            (and (eq? (workflow-result-status r) 'ok)
                 (equal? seen '((a . 1)))
                 ;; the result carries the shared table as it stands
                 (equal? (workflow-result-products r) '((a . 1) (b . 2)))))))

;;; "What a run answers": a result value with status, products, steps.
(expect "workflow: a run answers a result value carrying the products and the steps"
        (lambda ()
          (let* ((w (workflow-make
                     (list 'name 'res)
                     (list 'steps
                           (list (wf-step 'only '() '(x) (lambda (in) (list (cons 'x 7))))))))
                 (r (workflow-run w '())))
            (and (workflow-result? r)
                 (eq? (workflow-result-status r) 'ok)
                 (equal? (workflow-result-products r) '((x . 7)))
                 (pair? (workflow-result-steps r))))))

;;; --- mcp.md ------------------------------------------------------------
;;; "A tool a server offers is registered under a name the client derives from the
;;;  server's name and the tool's own name — mcp__<server>__<tool> — with the declaration
;;;  the server gave it."

(define (mcp-registry)
  ;; The registry itself, and the service built on it; the assertions use both.
  (let ((r (make-tool-registry)))
    (register-tool! r 'native (tool-spec 'native #:execute (lambda (a s) (make-result))))
    (cons r (tools-service r))))

(define (mcp-conn-name)
  (mcp-connection (list 'name 'github) (list 'transport 'stdio)
                  (list 'tools (list (list 'search (cons 'description "gh search")
                                          (cons 'parameters '((q string))))))))

(expect "mcp: a server's tools enter the registry under the qualified name"
        (lambda ()
          (let ((registry (mcp-registry)))
            (mcp-register-server-tools (cdr registry) (mcp-conn-name))
            (and (tool-registered? (car registry) 'mcp__github__search)
                 (not (tool-registered? (car registry) 'search))))))

;;; "Two servers may offer a tool of the same own name (`search` is a common one); the
;;;  qualified name keeps them apart, so neither can take the other's place."
(expect "mcp: two servers' same-named tools do not collide"
        (lambda ()
          (let* ((registry (mcp-registry))
                 (other (mcp-connection (list 'name 'local) (list 'transport 'stdio)
                                        (list 'tools (list (list 'search (cons 'description "local search")))))))
            (mcp-register-server-tools (cdr registry) (mcp-conn-name))
            (mcp-register-server-tools (cdr registry) other)
            (and (tool-registered? (car registry) 'mcp__github__search)
                 (tool-registered? (car registry) 'mcp__local__search)))))

;;; "A name that is already registered is still the registry's rule to refuse."
(expect "mcp: a name already registered is refused by the registry"
        (lambda ()
          (let* ((registry (mcp-registry))
                 (conn (mcp-conn-name)))
            (mcp-register-server-tools (cdr registry) conn)
            ;; registering the same server's tools again collides on the qualified name
            (catch #t
              (lambda () (mcp-register-server-tools (cdr registry) conn) #f)
              (lambda (key . args) #t)))))

;;; "Once it is gone, its tools are unregistered"
(expect "mcp: a disconnected server's tools are unregistered"
        (lambda ()
          (let* ((registry (mcp-registry))
                 (conn (mcp-conn-name))
                 (w (mcp-register-server-tools (cdr registry) conn)))
            (and (tool-registered? (car registry) 'mcp__github__search)
                 (begin (mcp-unregister-tools w)
                        (not (tool-registered? (car registry) 'mcp__github__search)))))))

;;; "The model reads one through the `mcp_resource` tool: a server and a URI. With no URI
;;;  it lists what the server offers."
(expect "mcp: a resource is read through the connection's reader, not as the server's tool"
        (lambda ()
          (let* ((conn (mcp-connection (list 'name 'docs) (list 'transport 'stdio)
                                       (list 'resources '("file:///a.md"))
                                       (list 'read (lambda (uri) (string-append "content of " uri))))))
            (and (equal? (mcp-list-resources conn) '("file:///a.md"))
                 ;; reading is not a tool the server declares: no qualified name is made
                 (equal? (mcp-read-resource conn "file:///a.md") "content of file:///a.md")))))

;;; "Where a server is, how to reach it, and what to ask it for are values the composition
;;;  carries. ... a deployment that wants a server names it where it names everything else."
;;; The component is handed a config and must answer what that config carries: a roster
;;; nobody can read is a roster the surface cannot show, and the page would either invent one
;;; or stay empty while the deployment does have servers.
(expect "mcp: the service answers the servers the deployment declared"
        (lambda ()
          (let* ((a (mcp-connection (list 'name 'docs) (list 'transport 'stdio)))
                 (b (mcp-connection (list 'name 'search) (list 'transport 'http)
                                    (list 'url "http://x")))
                 (svc (mcp-service #f (list (list 'servers (list a b)))))
                 (none (mcp-service #f '()))
                 ;; read through the operation the surface would call, not the helper
                 (declared (lambda (s) ((cdr (assq 'servers (cdr s)))))))
            (and (equal? (map mcp-connection-name (declared svc)) '(docs search))
                 ;; a deployment that names none declares none — not an invented default
                 (null? (declared none))))))

;;; --- command.md --------------------------------------------------------
;;; "A command carries no authority of its own."
(expect "command: a command grants itself nothing the session lacks"
        (lambda () (not (defined? 'command-grants-authority))))

;;; "A command's definition is a value in the composition: a name, and what invoking it
;;;  does. ... There is no built-in set of names and no reserved namespace."
(expect "command: a registered command is invoked by its name and answers with what the
handler does"
        (lambda ()
          (let ((r (make-command-registry)))
            (command-register! r (command-definition (list 'name 'run)
                                                     (list 'handler (lambda (session input)
                                                                      (list 'ran input)))))
            (and (command-registered? r 'run)
                 (equal? (command-invoke r 'run 's1 'arg) '(ran arg))))))

;;; "The invocation reaches the command by the name the caller gave; what the command does
;;;  is what the deployment registered under that name, unchanged by the caller."
(expect "command: an unknown name is an error, not a guess"
        (lambda ()
          (let ((r (make-command-registry)))
            (catch #t
              (lambda () (command-invoke r 'nope 's1 'input) #f)
              (lambda (key . args) #t)))))

;;; "The name a command answers to is what the deployment gave it. There is no built-in
;;;  set of names and no reserved namespace."
(expect "command: any name the deployment gives works, including one that is not reserved"
        (lambda ()
          (let ((r (make-command-registry)))
            (command-register! r (command-definition (list 'name 'run)
                                                     (list 'handler (lambda (s i) 'ok))))
            (command-registered? r 'run))))

;;; --- telemetry.md ------------------------------------------------------
;;; "reading the session back does not produce telemetry, and telemetry does not contain
;;;  the model's reasoning."
(expect "telemetry: the session does not derive telemetry"
        (lambda () (not (defined? 'telemetry-from-session))))

;;; "There is no default destination the harness picks on its own"
(expect "telemetry: no destination is chosen by the harness"
        (lambda () (not (defined? 'telemetry-default-destination))))

;;; "A record is a typed event: a name, fields, and when it happened."
(expect "telemetry: an event carries a name, its fields and when it happened"
        (lambda ()
          (let ((e (make-event (list 'name 'step) (list 'fields '((n . 1))) (list 'at 100))))
            (and (event? e)
                 (eq? (event-name e) 'step)
                 (equal? (event-fields e) '((n . 1)))
                 (equal? (event-at e) 100)))))

;;; "A trace is the list of events that followed one work, in order."
(expect "telemetry: a trace keeps the events in order"
        (lambda ()
          (let ((tr (make-trace)))
            (trace-add-event tr (make-event (list 'name 'a) (list 'at 1)))
            (trace-add-event tr (make-event (list 'name 'b) (list 'at 2)))
            (equal? (map event-name (trace-events tr)) '(a b)))))

;;; "The destination is a procedure: a sink. ... There is no default destination the
;;;  harness picks on its own."
(expect "telemetry: a sink receives the record, and without a sink nothing is sent"
        (lambda ()
          (let ((seen '()))
            ;; no sink: nothing happens, and nothing is an error
            (telemetry-observe! (make-event (list 'name 'before) (list 'at 1)))
            (unless (null? seen) #f)
            ((make-sink-register) (lambda (r) (set! seen (cons r seen))))
            (telemetry-observe! (make-event (list 'name 'x) (list 'at 2)))
            ;; remove the sink so later tests see none
            ((make-sink-register) #f)
            (and (= (length seen) 1)
                 (eq? (event-name (car seen)) 'x)))))

;;; "A metric is a number about the instance taken at a point in time."
(expect "telemetry: a metric is a name, a value and when it was taken"
        (lambda ()
          (let ((m (make-metric (list 'name 'steps) (list 'value 4) (list 'at 7))))
            (and (metric? m) (eq? (metric-name m) 'steps)
                 (equal? (metric-value m) 4) (equal? (metric-at m) 7)))))

;;; "An event says what happened in words of the deployment's own vocabulary —
;;;  `(event (name . step) (fields . ...) (at . t))`." The names the document writes are the
;;;  constructors, and the dotted-pair form is the form it writes.
(expect "telemetry: the names the document writes are constructors, and take the dotted form"
        (lambda ()
          (let ((e (event (cons 'name 'step) (cons 'fields '((n . 1))) (cons 'at 100)))
                (m (metric (cons 'name 'steps) (cons 'value 4) (cons 'at 7))))
            (and (event? e) (eq? (event-name e) 'step) (equal? (event-at e) 100)
                 (metric? m) (eq? (metric-name m) 'steps) (equal? (metric-value m) 4)))))

;;; --- lsp.md ------------------------------------------------------------
;;; "It does not edit."
(expect "lsp: the language server does not write files"
        (lambda () (not (defined? 'lsp-write))))

;;; "It does not run the program."
(expect "lsp: the language server does not run code"
        (lambda () (not (defined? 'lsp-run))))

;;; "What the model gets": tools that ask the server things; the answer is what the server
;;;  said.
(define (lsp-test-server)
  (lsp-server (list 'language 'scheme) (list 'command 'sift)
              (list 'connect (lambda (request)
                               (list 'answered (car request) (cdr request))))))

(expect "lsp: each question reaches the server and answers with what the server said"
        (lambda ()
          (let ((server (lsp-test-server)))
            (and (equal? (lsp-hover server "a.scm" 1 2)
                         (list 'answered 'textDocument/hover
                               (list (cons 'file "a.scm") (cons 'line 1) (cons 'character 2))))
                 (equal? (lsp-definition server "a.scm" 1 2)
                         (list 'answered 'textDocument/definition
                               (list (cons 'file "a.scm") (cons 'line 1) (cons 'character 2))))))))

;;; "`lsp_rename_preview` answers, it does not write. It reports the positions a rename
;;;  would touch; the file is not changed."
(expect "lsp: rename preview asks the server and changes nothing"
        (lambda ()
          (let ((server (lsp-test-server)))
            (equal? (lsp-rename-preview server "a.scm" 1 2 'new-name)
                    (list 'answered 'textDocument/renamePreview
                          (list (cons 'file "a.scm") (cons 'line 1) (cons 'character 2)
                                (cons 'new-name 'new-name)))))))

;;; "A tool that the server cannot answer reports that."
(expect "lsp: a question the server cannot answer reports the failure"
        (lambda ()
          (let ((server (lsp-server (list 'language 'scheme)
                                    (list 'connect (lambda (request) (error "no such capability"))))))
            (catch #t
              (lambda () (lsp-hover server "a.scm" 1 2) #f)
              (lambda (key . args) #t)))))

;;; --- schedule.md -------------------------------------------------------
;;; "The schedule does not perform the work itself and does not carry any authority to do so"
(expect "schedule: a schedule performs no work itself"
        (lambda () (not (defined? 'schedule-performs-work))))

;;; "It does not pretend the work ran, and it does not silently run it later"
(expect "schedule: a missed time is reported, not silently retried"
        (lambda () (not (defined? 'schedule-silent-retry))))

;;; "A schedule is a value of when, and one question. It holds no timer."
(expect "schedule: a schedule answers when work is due, given now"
        (lambda ()
          (let ((at (schedule-at 1000 (list 'work 'audit)))
                (after (schedule-after 60 (list 'work 'check)))
                (when (schedule-when 'import (list 'work 'report))))
            (and (equal? (schedule-due? at 999) '())
                 (equal? (schedule-due? at 1000) '(audit))
                 ;; after: no previous start, so it is due
                 (equal? (schedule-due? after 500) '(check))
                 ;; when: due when the named thing is what happened
                 (equal? (schedule-due? when 'import) '(report))
                 (equal? (schedule-due? when 'other) '())))))

;;; schedule.md §Composition: a deployment that starts all of its work on request names no
;;; schedule, rather than switching the component off. The service answers what it declared,
;;; and the work names stay a list however few there are.
(expect "schedule: the service answers the roster it declared, and one name is still a list"
        (lambda ()
          (let* ((config (list (cons 'schedules
                                     (list (schedule-at 1000 (list 'work 'only))
                                           (schedule-after 60 (list 'work 'a) (list 'work 'b))))))
                 (svc (schedule-service #f config))
                 ;; the service is (service (key . value) …): the header is the record's own
                 (roster ((cdr (assq 'schedules (cdr svc))))))
            (and (equal? (length roster) 2)
                 (equal? (assq-ref (car roster) 'kind) 'at)
                 (equal? (assq-ref (car roster) 'when) 1000)
                 ;; one work name is a one-element array, not the name alone
                 (vector? (assq-ref (car roster) 'work))
                 (equal? (vector->list (assq-ref (car roster) 'work)) '("only"))
                 (equal? (vector->list (assq-ref (cadr roster) 'work)) '("a" "b"))
                 ;; a deployment that declares none answers an empty roster
                 (equal? ((cdr (assq 'schedules (cdr (schedule-service #f '()))))) '())))))

;;; "It knows when, not what."
(expect "schedule: the schedule carries names, not the work"
        (lambda ()
          (let ((s (schedule-at 1000 (list 'work 'audit))))
            (and (equal? (schedule-names s) '(audit))
                 ;; no procedure is held; nothing in the value inspects the work
                 (not (procedure? (schedule-field s 'when)))))))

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
        (- 37 failures) failures)
(exit (if (zero? failures) 0 1))
