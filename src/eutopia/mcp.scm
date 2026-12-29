;;; eutopia-mcp — how this harness reaches tools and resources that live somewhere else.
;;;
;;; Written from docs/reference/mcp.md. The client connects to a server, discovers what
;;; it offers, and presents what it offers as tools the model can call and resources it
;;; can read — through the same registry the model's other tools come from.
;;;
;;; The transport carries the MCP protocol; it does not decide what a server may offer. A
;;; server that offers a tool offers it; a client that connects to it makes that tool
;;; available by the name the server gave it.
;;;
;;; "A connection is a value in the composition." There is no configuration file the harness
;;; reads on startup and no directory it scans for servers.
;;;
;;; "A server's name is a namespace": a server's tool is registered as
;;; `mcp__<server>__<tool>`, so two servers offering the same own name do not collide.
;;;
;;; "Resources are read through one tool": `mcp_resource` — a server and a URI; with no URI
;;; it lists what the server offers.

(define-module (eutopia mcp)
  #:use-module (eutopia service)
  #:use-module (eutopia cordis)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:export (component-provides component-version component-config
            mcp-effect-body mcp-service
            ;; a connection is a value
            mcp-connection mcp-connection?
            mcp-connection-name mcp-connection-transport
            mcp-connection-url mcp-connection-tools
            mcp-connection-resources
            ;; names
            mcp-qualified-name mcp-qualified-name?
            ;; the client
            mcp-register-server-tools mcp-unregister-tools
            mcp-register-server
            mcp-disconnect
            ;; resources
            mcp-read-resource mcp-list-resources
            ;; the keyword forms the contract is written in
            name transport url tools resources))

(define-syntax name (syntax-rules () ((_ value) (list 'name value))))
(define-syntax transport (syntax-rules () ((_ value) (list 'transport value))))
(define-syntax url (syntax-rules () ((_ value) (list 'url value))))
(define-syntax tools (syntax-rules () ((_ value) (list 'tools value))))
(define-syntax resources (syntax-rules () ((_ value) (list 'resources value))))

(define (field fields key)
  "KEY's value in FIELDS. A field may be a two-element list or a dotted pair; both read
   back the same."
  (let ((p (and (list? fields) (assq key fields))))
    (cond ((not p) #f)
          ((null? (cdr p)) #t)
          ((pair? (cdr p)) (if (null? (cddr p)) (cadr p) (cdr p)))
          (else (cdr p)))))

;; ---------------------------------------------------------------------------
;; A connection is a value
;; ---------------------------------------------------------------------------
;;
;; "Where a server is, how to reach it, and what to ask it for are values the composition
;; carries." TOOLS and RESOURCES are what the server answered on discovery: each tool is
;; (name . declaration), each resource is (uri . description).

(define (mcp-connection . fields)
  "A connection to one server, as a value: its name, transport, url, and what it offers."
  (let ((n (field fields 'name)))
    (when (not n) (error "mcp: a connection needs a name"))
    (list 'mcp-connection
          (list 'name n)
          (list 'transport (or (field fields 'transport) 'stdio))
          (list 'url (field fields 'url))
          (list 'tools (or (field fields 'tools) '()))
          (list 'resources (or (field fields 'resources) '()))
          (list 'read (field fields 'read))
          (list 'list (field fields 'list)))))

(define (mcp-connection? x) (and (pair? x) (eq? (car x) 'mcp-connection)))
(define (mcp-connection-name c) (field (cdr c) 'name))
(define (mcp-connection-transport c) (field (cdr c) 'transport))
(define (mcp-connection-url c) (field (cdr c) 'url))
(define (mcp-connection-tools c) (field (cdr c) 'tools))
(define (mcp-connection-resources c) (field (cdr c) 'resources))

;; ---------------------------------------------------------------------------
;; A server's name is a namespace
;; ---------------------------------------------------------------------------

(define (mcp-qualified-name server tool)
  "The name a server's tool is registered under: mcp__<server>__<tool>."
  (string->symbol (format #f "mcp__~a__~a" server tool)))

(define (mcp-qualified-name? x)
  "Whether X is a name the MCP client derives for a server's tool."
  (and (symbol? x)
       (let ((s (symbol->string x)))
         (and (string-prefix? "mcp__" s)
              (let ((rest (substring s 5)))
                (and (string-index rest #\_) #t))))))

;; ---------------------------------------------------------------------------
;; A tool the server offers
;; ---------------------------------------------------------------------------
;;
;; "A tool a server offers is registered under the name the client derives from the
;; server's name and the tool's own name, with the declaration the server gave it."
;;
;; The declaration is the tool-spec the tools registry reads. The server's tool body is
;; supplied by whoever connected: `invoke` is a procedure of (own-name arguments) → result.

(define (tool-spec-of server tool)
  "The declaration to register TOOL (a (name . declaration) pair) under SERVER's namespace."
  (let ((own (car tool))
        (d (cdr tool)))
    (list 'tool-spec
          (list 'name (mcp-qualified-name server own))
          (list 'description (or (field d 'description) ""))
          (list 'parameters (or (field d 'parameters) '()))
          (list 'result 'any)
          (list 'execute (lambda (arguments signal)
                           (let ((invoke (field d 'invoke)))
                             (if invoke
                                 (invoke own arguments signal)
                                 (error "mcp: the server gave no body for " own))))))))

;; ---------------------------------------------------------------------------
;; Registering a server's tools
;; ---------------------------------------------------------------------------

(define (mcp-register-server-tools registry connection)
  "Register every tool CONNECTION offers in REGISTRY under its qualified name.

   Answers the list of withdrawal procedures, one per tool, in the order registered."
  (let ((server (mcp-connection-name connection)))
    (map (lambda (tool)
           ((service-ref registry 'add!)
            (mcp-qualified-name server (car tool))
            (tool-spec-of server tool)))
         (mcp-connection-tools connection))))

(define (mcp-unregister-tools withdrawals)
  "Withdraw every tool these withdrawal procedures registered.

   \"Once it is gone, its tools are unregistered\" — and unregistration is the registration's
   withdrawal, called."
  (for-each (lambda (w) (w)) withdrawals)
  #t)

(define *connections* '())

(define (mcp-register-server registry connection)
  "Register CONNECTION's tools in REGISTRY, and remember the operation that disconnects it.

   A second connection under the same server name replaces the first: the old one is
   disconnected first, so no two hold the same namespace."
  (let ((server (mcp-connection-name connection)))
    (when (assoc server *connections*)
      (mcp-disconnect registry server))
    (let ((withdrawals (mcp-register-server-tools registry connection)))
      (set! *connections* (cons (cons server (cons connection withdrawals)) *connections*))
      server)))

(define (mcp-disconnect registry server)
  "The server is gone: withdraw every tool it registered."
  (let ((hit (assoc server *connections*)))
    (if hit
        (begin
          (mcp-unregister-tools (cddr hit))
          (set! *connections* (remove (lambda (p) (eq? (car p) server)) *connections*))
          #t)
        #f)))

;; ---------------------------------------------------------------------------
;; Resources
;; ---------------------------------------------------------------------------
;;
;; "The model reads one through the `mcp_resource` tool: a server and a URI. With no URI
;; it lists what the server offers. A resource is not a tool of the server — it is not
;; registered under the server's namespace, and reading one is not a call to a tool the
;; server declares."
;;
;; Reading happens through the connection's `read` procedure (a procedure of uri → content)
;; or `list` (no arguments → uris).

(define (connection-read c) (field (cdr c) 'read))
(define (connection-list c) (field (cdr c) 'list))

(define (mcp-list-resources c)
  "What a server offers: its resource URIs."
  (or (mcp-connection-resources c) '()))

(define (mcp-read-resource c uri)
  "The content of URI from connection C."
  (let ((read (connection-read c)))
    (if read
        (read uri)
        (error "mcp: the connection has no reader for " uri))))

;; ---------------------------------------------------------------------------
;; The component
;; ---------------------------------------------------------------------------

(define (component-provides) '(eutopia-mcp))
(define (component-config)
  "What this component's configuration fields are (configuration.md §What a field accepts)."
  '((servers ((type list)))))
(define (component-version) "0.2.0")

;; mcp.md §Composition: "`mcp` is named in the composition alongside the tools it brings". A
;; deployment that names its servers declares them in this component's config, each as the
;; connection value it is; a deployment that names none declares none. Nothing here reads a
;; file or scans a directory — the config is where the composition says what it carries.
(define (config-connections config)
  "The connection values CONFIG declares, in the order it declares them.

   A document's config reaches this component as a list of fields, and a field's value may be
   the value itself or a list wrapping it — a `(servers (conn))` written by hand and a
   `(servers ((conn)))` a builder produced are the same declaration. Both read back the same
   here: collect the connection values wherever they sit in that value."
  (let ((p (and (list? config) (assq 'servers config))))
    (define (collect v)
      (cond ((mcp-connection? v) (list v))
            ((list? v) (append-map collect v))
            (else '())))
    (collect (and p (cadr p)))))

(define (mcp-service ctx config)
  "What a consumer of this component may call.

   `servers` answers what this deployment carries: the connections it declared, each with the
   name the tools are namespaced under and what the server offered. `connected` answers the
   ones actually registered against the registry right now — a declared server whose connect
   has not run is a server this deployment has not reached, which is a different fact from
   one it does not have."
  (list 'service
        (cons 'connect (lambda (registry connection)
                         (mcp-register-server registry connection)))
        (cons 'disconnect mcp-disconnect)
        (cons 'qualified-name mcp-qualified-name)
        (cons 'read-resource mcp-read-resource)
        (cons 'list-resources mcp-list-resources)
        ;; mcp.md §A connection is a value in the composition: what the deployment declared.
        (cons 'servers (lambda () (config-connections config)))
        ;; what is actually in the registry, by server name
        (cons 'connected (lambda () (map car *connections*)))))

(define (mcp-effect-body ctx config)
  "The component's effect body. The kernel calls it as `(body instance-ctx config)`."
  (ctx-provide ctx 'eutopia-mcp (mcp-service ctx config)))
