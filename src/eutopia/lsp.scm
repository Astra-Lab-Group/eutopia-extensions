;;; eutopia-lsp — a language server, offered to the model as a tool.
;;;
;;; Written from docs/reference/lsp.md. A language server understands one language: what a
;;; symbol is, where it is used, what is wrong with it, what a rename would change. `lsp`
;;; runs one and offers what it knows to the model as tools.
;;;
;;; "The server is external. The harness runs it, talks to it in the protocol it speaks,
;;; and presents what it answers; it does not implement the language."
;;;
;;; "The server is a value in the composition": which server runs, for which language, and
;;; how to start it are values the composition carries.
;;;
;;; "It does not edit." Nothing here writes a file: `lsp_rename_preview` answers what a
;;; rename would change, and a model that wants the change made makes it with the tools
;;; that write files.

(define-module (eutopia lsp)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:export (component-provides component-version
            lsp-effect-body lsp-service
            ;; a server is a value in the composition
            lsp-server lsp-server? lsp-server-language lsp-server-command
            ;; the questions the model asks
            lsp-definition lsp-references lsp-hover lsp-diagnostics
            lsp-rename-preview
            ;; the keyword forms the contract is written in
            language command))

(define-syntax language (syntax-rules () ((_ value) (list 'language value))))
(define-syntax command (syntax-rules () ((_ value) (list 'command value))))

(define (field fields key)
  ;; A field is a (key value) two-element list, or a dotted pair; both read back the same.
  (let ((p (and (list? fields) (assq key fields))))
    (cond ((not p) #f)
          ((null? (cdr p)) #t)
          ((pair? (cdr p)) (if (null? (cddr p)) (cadr p) (cdr p)))
          (else (cdr p)))))

;; ---------------------------------------------------------------------------
;; A server is a value in the composition
;; ---------------------------------------------------------------------------
;;
;; Which server runs, for which language, and how to start it. CONNECT is a procedure of
;; (method . params) → the server's answer, supplied by whoever mounts the server; the
;; component never speaks the protocol itself.

(define (lsp-server . fields)
  "A language server: the language it understands, how it is started, and how it is asked."
  (list 'lsp-server
        (list 'language (or (field fields 'language) #f))
        (list 'command (or (field fields 'command) #f))
        (list 'connect (or (field fields 'connect) #f))))

(define (lsp-server? x) (and (pair? x) (eq? (car x) 'lsp-server)))
(define (lsp-server-language s) (field (cdr s) 'language))
(define (lsp-server-command s) (field (cdr s) 'command))
(define (lsp-server-connect s) (field (cdr s) 'connect))

(define (lsp-ask server method params)
  "Ask SERVER METHOD with PARAMS. \"A tool that the server cannot answer reports that.\""
  (let ((connect (lsp-server-connect server)))
    (if connect
        (connect (cons method params))
        (error "lsp: the server has no connection"))))

;; ---------------------------------------------------------------------------
;; The questions
;; ---------------------------------------------------------------------------
;;
;; Each is a question with an answer, and the answer is what the server said. A position
;; is a file, a line and a character. "A server that does not know the language in hand
;; says so; the harness does not present an answer it did not get as though it were one."

(define (lsp-position-question method)
  "A question at a position: file, line, character."
  (lambda (server file line character)
    (lsp-ask server method
             (list (cons 'file file) (cons 'line line) (cons 'character character)))))

(define (lsp-definition server file line character)
  "Where this symbol is defined."
  ((lsp-position-question 'textDocument/definition) server file line character))

(define (lsp-references server file line character)
  "Where this symbol is used."
  ((lsp-position-question 'textDocument/references) server file line character))

(define (lsp-hover server file line character)
  "What this symbol is: its definition and docstring."
  ((lsp-position-question 'textDocument/hover) server file line character))

(define (lsp-diagnostics server file)
  "What is wrong with this file."
  (lsp-ask server 'textDocument/diagnostics (list (cons 'file file))))

(define (lsp-rename-preview server file line character new-name)
  "What renaming this symbol would change — the positions it would touch.

   It answers, it does not write: the file is not changed."
  (lsp-ask server 'textDocument/renamePreview
           (list (cons 'file file) (cons 'line line) (cons 'character character)
                 (cons 'new-name new-name))))

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-lsp))
(define (component-version) "0.1.0")

(define (lsp-service ctx config)
  "What a consumer of this component may call."
  (list 'service
        (cons 'server lsp-server)
        (cons 'definition lsp-definition)
        (cons 'references lsp-references)
        (cons 'hover lsp-hover)
        (cons 'diagnostics lsp-diagnostics)
        (cons 'rename-preview lsp-rename-preview)))

(define (lsp-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-lsp (lsp-service ctx config)))
