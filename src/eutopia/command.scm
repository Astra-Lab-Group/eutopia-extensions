;;; eutopia-command — named shortcuts a person invokes in a session.
;;;
;;; Written from docs/reference/command.md. A command is a named shortcut a person invokes
;;; in a session: a name and what it does; invoking it does that, in the session, without
;;; the session's model being asked.
;;;
;;; "A command is not a prompt. The text it stands for is a deployment's value, registered
;;; where the other values are — not something the model writes at the moment of use."
;;;
;;; "There is no built-in set of names and no reserved namespace."
;;;
;;; "A command carries no authority of its own. What it may do is what the session may do
;;; ... a command cannot grant itself anything the session does not have."
;;;
;;; "The harness does not watch a directory for files to turn into commands."

(define-module (eutopia command)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:export (component-provides component-version
            command-effect-body command-service
            make-command-registry
            command-register! command-registered? command-named
            command-names command-invoke command-unregister!
            ;; a command is a name and what it does
            command-definition command-name command-handler
            ;; the keyword forms the contract is written in
            handler))

(define-syntax handler (syntax-rules () ((_ value) (list 'handler value))))

(define (field fields key)
  (let ((p (and (list? fields) (assq key fields))))
    (cond ((not p) #f)
          ((null? (cdr p)) #t)
          ((pair? (cdr p)) (if (null? (cddr p)) (cadr p) (cdr p)))
          (else (cdr p)))))

;; ---------------------------------------------------------------------------
;; A command is a name and what it does
;; ---------------------------------------------------------------------------
;;
;; "A command's definition is a value in the composition: a name, and what invoking it
;; does." The name is the deployment's. No built-in set, no reserved namespace.

(define (command-definition . fields)
  "A command definition: its name and its handler (a procedure of the invocation's input)."
  (let ((n (field fields 'name))
        (h (field fields 'handler)))
    (when (not n) (error "command: a command needs a name"))
    (when (not (procedure? h)) (error "command: a command needs a handler"))
    (list 'command-definition (cons 'name n) (cons 'handler h))))

(define (command-name c) (field (cdr c) 'name))
(define (command-handler c) (field (cdr c) 'handler))

;; ---------------------------------------------------------------------------
;; The registry
;; ---------------------------------------------------------------------------
;;
;; "The invocation reaches the command by the name the caller gave; what the command does
;; is what the deployment registered under that name, unchanged by the caller."

(define (make-command-registry)
  (let ((commands '()))
    (cons 'command-registry commands)))

(define (command-entries r) (cdr r))
(define (set-command-entries! r entries) (set-cdr! r entries))

(define (command-register! r definition)
  "Register DEFINITION in R and return the procedure that withdraws it.

   A second registration under the same name replaces the first: the composition decides
   what a name means."
  (let ((n (command-name definition)))
    (set-command-entries! r
                          (cons definition
                                (remove (lambda (c) (eq? (command-name c) n))
                                        (command-entries r))))
    (lambda ()
      (set-command-entries! r
                            (remove (lambda (c) (eq? (command-name c) n))
                                    (command-entries r)))
      #t)))

(define (command-registered? r name)
  (and (find (lambda (c) (eq? (command-name c) name)) (command-entries r)) #t))

(define (command-named r name)
  "The command registered under NAME, or #f."
  (find (lambda (c) (eq? (command-name c) name)) (command-entries r)))

(define (command-names r) (map command-name (command-entries r)))

(define (command-unregister! r name)
  "Withdraw the command named NAME. Answers whether there was one."
  (if (command-registered? r name)
      (begin (set-command-entries! r
                                   (remove (lambda (c) (eq? (command-name c) name))
                                           (command-entries r)))
             #t)
      #f))

;; ---------------------------------------------------------------------------
;; Invoking
;; ---------------------------------------------------------------------------
;;
;; "A command carries no authority of its own. What it may do is what the session may do."
;; Invoking is running the handler the deployment registered — with the session it was
;; invoked in; the component adds no privilege and removes none.

(define (command-invoke r name session input)
  "Invoke the command NAME in SESSION with INPUT. An unknown name is an error, not a guess."
  (let ((c (command-named r name)))
    (if c
        ((command-handler c) session input)
        (error "command: no command named " name))))

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-command))
(define (component-version) "0.1.0")

(define (command-service ctx config)
  "What a consumer of this component may call."
  (let ((r (make-command-registry)))
    (list 'service
          (cons 'register! (lambda (definition) (command-register! r definition)))
          (cons 'registered? (lambda (name) (command-registered? r name)))
          (cons 'named (lambda (name) (command-named r name)))
          (cons 'names (lambda () (command-names r)))
          (cons 'unregister! (lambda (name) (command-unregister! r name)))
          (cons 'invoke (lambda (name session input) (command-invoke r name session input))))))

(define (command-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-command (command-service ctx config)))
