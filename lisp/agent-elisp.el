;;; agent-elisp.el --- Source analysis for query-romacs  -*- lexical-binding: t; -*-

;; No evaluator, macro expansion, disk access or persistent index.  The tree
;; belongs to the caller and describes one revision of one Elisp buffer.
(require 'cl-lib)

(cl-defstruct (qr-el-node (:constructor qr-el--node (kind start end &optional name children)))
  kind start end name children role scope binding owner)

;; These are dynamically bound for one walk.  Names from source stay strings.
(defvar qr-el--notes nil)
(defvar qr-el--symbols nil)
(defvar qr-el--vars nil)
(defvar qr-el--functions nil)
(defvar qr-el--specials nil)
(defvar qr-el--owner nil)
(defvar qr-el--lexical nil)

(defun qr-el--note (pos reason &optional detail)
  (push (list pos reason detail) qr-el--notes))

;;; Syntax. Every node has a half-open character range. A prefix owns its operand.

(defun qr-el--space ()
  (skip-chars-forward " \n\t\r\f")
  (while (or (eq (char-after) ?\;)
             (and (= (point) 1) (looking-at-p "#!")))
    (forward-line 1)
    (skip-chars-forward " \n\t\r\f")))

(defun qr-el--atom (start)
  ;; Only enter the reader on an atom.  Exclude dispatch syntax except
  ;; numeric bases.  Named character escapes can load Unicode tables.
  (let ((c (char-after)))
    (cond
     ((and (eq c ?.) (or (not (char-after (1+ start)))
                         (memq (char-after (1+ start)) '(32 9 10 13 12 ?\; ?\) ?\]))))
      (forward-char)
      (qr-el--node 'dot start (point)))
     ((or (and (eq c ?#) (not (looking-at-p "#\\(?:[xXoObB]\\|[0-9]+[rR]\\)")))
          (looking-at-p "?\\\\N{"))
      (qr-el--note start 'unsupported-reader)
      (throw 'qr-el-stop 'unsupported-reader))
     (t
      (condition-case nil
          (let ((v (let ((obarray qr-el--symbols)
                         (read-circle nil)
                         (read-symbol-shorthands nil))
                     (read (current-buffer)))))
            (when (<= (point) start) (error "Reader did not advance"))
            (cond ((symbolp v) (qr-el--node 'symbol start (point) (symbol-name v)))
                  ((numberp v) (qr-el--node (if (eq c ??) 'character 'number) start (point)))
                  (t (qr-el--note start 'unsupported-atom)
                     (qr-el--node 'error start (point)))))
        (error
         (qr-el--note start 'invalid-atom)
         (goto-char (1+ start))
         (qr-el--node 'error start (point))))))))

(defun qr-el--sequence (start kind close depth)
  (let (children)
    (qr-el--space)
    (while (and (not (eobp)) (not (memq (char-after) '(?\) ?\]))))
      (push (qr-el--parse (1+ depth)) children)
      (qr-el--space))
    (let ((ok (eq (char-after) close)))
      (unless ok (qr-el--note start (if (eobp) 'unclosed 'mismatched) close))
      (unless (eobp) (forward-char))
      (qr-el--node (if ok kind 'incomplete) start (point) nil (nreverse children)))))

(defun qr-el--parse (depth)
  (when (> depth 96)
    (qr-el--note (point) 'depth-limit)
    (throw 'qr-el-stop 'depth-limit))
  (let ((start (point)) (c (char-after)))
    (cond
     ((memq c '(?\( ?\[))
      (forward-char)
      (if (= c ?\() (qr-el--sequence start 'list ?\) depth)
        (qr-el--sequence start 'vector ?\] depth)))
     ((memq c '(?\) ?\]))
      (forward-char)
      (qr-el--note start 'unexpected-close)
      (qr-el--node 'error start (point)))
     ((eq c ?\")
      (let ((end (ignore-errors (scan-sexps start 1))))
        (unless end (qr-el--note start 'unclosed-string))
        (goto-char (or end (point-max)))
        (qr-el--node (if end 'string 'error) start (point))))
     ((or (memq c '(39 96 44)) (and (eq c ?#) (eq (char-after (1+ start)) 39)))
      (let ((kind (cond ((= c 39) 'quote) ((= c 96) 'backquote)
                        ((= c ?#) 'function)
                        ((eq (char-after (1+ start)) ?@) 'splice)
                        (t 'unquote))))
        (forward-char (if (memq kind '(function splice)) 2 1))
        (qr-el--space)
        (if (or (eobp) (memq (char-after) '(?\) ?\])))
            (progn (qr-el--note start 'missing-operand kind)
                   (qr-el--node 'error start (point)))
          (let ((arg (qr-el--parse (1+ depth))))
            (qr-el--node kind start (point) nil (list arg))))))
     ((and (eq c ?#) (looking-at-p "#\\(?:s?(\\|\\[\\)"))
      (forward-char (if (eq (char-after (1+ start)) ?s) 3 2))
      (qr-el--sequence start 'literal (if (eq (char-before) ?\[) ?\] ?\)) depth))
     (t (qr-el--atom start)))))

;;; Semantics. Keep value and function namespaces separate. Binding edges
;;; point at source offsets, so closures and shadowing do not create cycles.

(defun qr-el--name (node)
  (and node (eq (qr-el-node-kind node) 'symbol) (qr-el-node-name node)))

(defun qr-el--kids (node)
  (and node (qr-el-node-children node)))

(defun qr-el--head (node)
  (and node (eq (qr-el-node-kind node) 'list) (qr-el--name (car (qr-el--kids node)))))

(defun qr-el--mark (n role &optional scope binding)
  (when n
    (setf (qr-el-node-role n) role
          (qr-el-node-owner n) qr-el--owner
          (qr-el-node-scope n) scope
          (qr-el-node-binding n) (and binding (qr-el-node-start binding)))))

(defun qr-el--data (n &optional role)
  (when n
    (qr-el--mark n (or role 'data))
    (dolist (x (qr-el--kids n)) (qr-el--data x role))))

(defun qr-el--uncertain (n reason)
  (when n
    (qr-el--note (qr-el-node-start n) reason (qr-el--head n))
    (qr-el--data n 'opaque)))

(defun qr-el--dynamic-p (name)
  (or (not qr-el--lexical) (assoc name qr-el--specials)
      (let ((s (intern-soft name))) (and s (special-variable-p s)))))

(defun qr-el--bind (n role &optional dynamic)
  (let ((name (qr-el--name n)))
    (if (not name) (qr-el--uncertain n 'unsupported-binding)
      (qr-el--mark n role (cond ((or dynamic (qr-el--dynamic-p name)) 'dynamic)
                                ((eq qr-el--lexical 'unknown) 'unknown)
                                (t 'lexical)) n)
      (push (cons name n) qr-el--vars))))

(defun qr-el--variable (n role)
  (let* ((name (qr-el--name n))
         (local (cdr (assoc name qr-el--vars)))
         (global (cdr (assoc name qr-el--specials))))
    (cond ((not name) (qr-el--uncertain n 'unknown-place))
          ((or (member name '("nil" "t")) (string-prefix-p ":" name))
           (qr-el--mark n 'constant))
          (local (qr-el--mark n role (qr-el-node-scope local) local))
          (t (qr-el--mark n role (cond ((qr-el--dynamic-p name) 'dynamic)
                                       ((eq qr-el--lexical 'unknown) 'unknown)
                                       (t 'free)) global)))))

(defun qr-el--function (n role)
  (let ((binding (cdr (assoc (qr-el--name n) qr-el--functions))))
    (qr-el--mark n role (if binding (qr-el-node-scope binding) 'external) binding)))

(defun qr-el--body (nodes)
  ;; A declaration without an initializer is scoped to the surrounding body.
  (let ((qr-el--specials qr-el--specials))
    (mapc #'qr-el--walk nodes)))

(defun qr-el--parameters (args)
  (when args
    (cond
     ((equal (qr-el--name args) "nil") (qr-el--mark args 'parameters))
     ((not (eq (qr-el-node-kind args) 'list)) (qr-el--uncertain args 'bad-parameters))
     (t
      (qr-el--mark args 'parameters)
      (let (optional)
        (dolist (x (qr-el--kids args))
          (cond
           ((and (qr-el--name x) (string-prefix-p "&" (qr-el--name x)))
            (setq optional (member (qr-el--name x) '("&optional" "&key" "&aux")))
            (qr-el--mark x 'marker))
           ((qr-el--name x) (qr-el--bind x 'parameter))
           ((and optional (qr-el--head x))
            (let ((parts (qr-el--kids x)))
              (qr-el--mark x 'parameter-spec)
              (qr-el--walk (cadr parts))
              (qr-el--bind (car parts) 'parameter)
              (when (nth 2 parts) (qr-el--bind (nth 2 parts) 'parameter))))
           (t (qr-el--uncertain x 'destructuring)))))))))

(defun qr-el--lambda (args body &optional owner)
  (let ((qr-el--vars qr-el--vars) (qr-el--owner (or owner qr-el--owner)))
    (qr-el--parameters args)
    (qr-el--body body)))

(defun qr-el--let (args op)
  (let ((qr-el--vars qr-el--vars)
        (bindings (qr-el--kids (car args))))
    (qr-el--mark (car args) 'bindings)
    (when (equal op "letrec")
      (dolist (b bindings) (qr-el--bind (or (car (qr-el--kids b)) b) 'binding)))
    (dolist (b bindings)
      (when (qr-el--kids b)
        (qr-el--mark b 'binding-spec)
        (qr-el--walk (cadr (qr-el--kids b))))
      (when (equal op "let*")
        (qr-el--bind (or (car (qr-el--kids b)) b) 'binding)))
    (when (member op '("let" "dlet"))
      (dolist (b bindings)
        (qr-el--bind (or (car (qr-el--kids b)) b) 'binding (equal op "dlet"))))
    (qr-el--body (cdr args))))

(defun qr-el--local-functions (args recursive)
  (let ((outer qr-el--functions) (qr-el--functions qr-el--functions)
        (defs (qr-el--kids (car args))))
    (qr-el--mark (car args) 'local-definitions)
    (dolist (d defs)
      (let ((name (car (qr-el--kids d))))
        (qr-el--mark d 'local-definition)
        (if (not (qr-el--name name)) (qr-el--uncertain d 'bad-function)
          (qr-el--mark name 'define-function 'local-function name)
          (push (cons (qr-el--name name) name) qr-el--functions))))
    (let ((qr-el--functions (if recursive qr-el--functions outer)))
      (dolist (d defs)
        (when (qr-el--head d)
          (let ((parts (qr-el--kids d)))
            (qr-el--lambda (cadr parts) (cddr parts) (qr-el--head d))))))
    (qr-el--body (cdr args))))

(defun qr-el--template (node level)
  (let ((kind (qr-el-node-kind node)))
    (qr-el--mark node 'template)
    (cond
     ((memq kind '(unquote splice))
      (if (= level 1) (qr-el--walk (car (qr-el--kids node)))
        (qr-el--template (car (qr-el--kids node)) (1- level))))
     (t (dolist (child (qr-el--kids node))
          (qr-el--template child (if (eq kind 'backquote) (1+ level) level)))))))

(defun qr-el--function-arg (n &optional call)
  (cond ((qr-el--name n) (qr-el--function n (if call 'indirect-call 'function-ref)))
        ((equal (qr-el--head n) "lambda") (qr-el--walk n))
        (t (qr-el--uncertain n 'indirect-function))))

(defconst qr-el--defuns '("defun" "defsubst" "cl-defun" "defmacro" "cl-defmacro" "ert-deftest"))
(defconst qr-el--defvars '("defvar" "defconst" "defcustom" "defvar-local"))
(defconst qr-el--body-macros
  '("when" "unless" "prog2" "ignore-errors" "with-current-buffer" "with-temp-buffer"
    "save-match-data" "save-window-excursion" "with-selected-window" "with-selected-frame"
    "with-eval-after-load" "atomic-change-group" "eval-when-compile" "eval-and-compile"
    "with-silent-modifications" "with-local-quit" "with-demoted-errors"))

(defun qr-el--operator (op)
  (let* ((binding (cdr (assoc op qr-el--functions)))
         (sym (intern-soft op))
         (fn (and sym (symbol-function sym))))
    (cond (binding (if (eq (qr-el-node-role binding) 'define-macro) 'macro 'call))
          ((or (eq (car-safe fn) 'macro)
               (and (autoloadp fn) (eq (nth 4 fn) 'macro))) 'macro)
          ((and sym (special-form-p sym)) 'special)
          (t 'call))))

(defun qr-el--place (place role)
  "Model ordinary generalized places without expanding a setter macro."
  (cond
   ((qr-el--name place) (qr-el--variable place role))
   ((member (qr-el--head place) '("car" "cdr" "caar" "cadr" "nth" "aref" "elt"
                                 "get" "gethash" "plist-get" "alist-get"))
    (qr-el--mark place 'place)
    (qr-el--mark (car (qr-el--kids place)) 'write-place)
    (mapc #'qr-el--walk (cdr (qr-el--kids place))))
   (t (qr-el--uncertain place 'generalized-place))))

(defun qr-el--assign (args op)
  (while args
    (let ((place (pop args)))
      (cond
       ((equal op "setf") (qr-el--place place 'write))
       ((not (qr-el--name place)) (qr-el--uncertain place 'invalid-assignment))
       ((equal op "setq-default") (qr-el--mark place 'write 'default))
       ((equal op "setq-local") (qr-el--mark place 'write 'buffer-local))
       (t (qr-el--variable place 'write)))
      (if args (qr-el--walk (pop args))
        (qr-el--note (qr-el-node-start place) 'missing-value)))))

(defun qr-el--loop (args)
  (let* ((spec (qr-el--kids (car args))) (qr-el--vars qr-el--vars))
    (qr-el--mark (car args) 'iteration)
    (qr-el--walk (cadr spec))
    (qr-el--bind (car spec) 'binding)
    (qr-el--walk (nth 2 spec))
    (qr-el--body (cdr args))))

(defun qr-el--handler (args)
  (qr-el--walk (cadr args))
  (let ((qr-el--vars qr-el--vars))
    (if (equal (qr-el--name (car args)) "nil") (qr-el--mark (car args) 'constant)
      (qr-el--bind (car args) 'binding))
    (dolist (clause (cddr args))
      (qr-el--mark clause 'handler)
      (qr-el--data (car (qr-el--kids clause)))
      (qr-el--body (cdr (qr-el--kids clause))))))

(defun qr-el--pattern (node &optional template)
  "Recognize pcase variables without evaluating predicates or pattern macros."
  (when node
    (let ((kind (qr-el-node-kind node)) (kids (qr-el--kids node)))
      (qr-el--mark node 'pattern)
      (cond
       ((and template (eq kind 'unquote)) (qr-el--pattern (car kids)))
       (template (dolist (x kids) (qr-el--pattern x t)))
       ((eq kind 'backquote) (qr-el--pattern (car kids) t))
       ((eq kind 'symbol)
        (unless (member (qr-el--name node) '("_" "nil" "t")) (qr-el--bind node 'binding)))
       ((eq kind 'quote) (qr-el--data node))
       ((equal (qr-el--head node) "guard")
        (qr-el--mark (car kids) 'pattern)
        (qr-el--walk (cadr kids)))
       ((or (equal (qr-el--head node) "and")
            (and (equal (qr-el--head node) "or")
                 (cl-every (lambda (x) (eq (qr-el-node-kind x) 'quote)) (cdr kids))))
        (qr-el--mark (car kids) 'pattern)
        (mapc #'qr-el--pattern (cdr kids)))
       ((eq kind 'list) (qr-el--uncertain node 'unknown-pattern))))))

(defun qr-el--pattern-let (args sequential)
  (let ((qr-el--vars qr-el--vars) (specs (qr-el--kids (car args))))
    (qr-el--mark (car args) 'bindings)
    (dolist (spec specs)
      (qr-el--mark spec 'binding-spec)
      (qr-el--walk (cadr (qr-el--kids spec)))
      (when sequential (qr-el--pattern (car (qr-el--kids spec)))))
    (unless sequential
      (dolist (spec specs) (qr-el--pattern (car (qr-el--kids spec)))))
    (qr-el--body (cdr args))))

(defun qr-el--conditional-let (args op)
  (let* ((qr-el--vars qr-el--vars) (specs (qr-el--kids (car args)))
         (single (and (member op '("when-let" "if-let")) (qr-el--name (car specs)))))
    (qr-el--mark (car args) 'bindings)
    (dolist (spec (if single (list (car args)) specs))
      (let ((parts (qr-el--kids spec)))
        (cond
         ((null parts) (qr-el--walk spec))
         (t (qr-el--mark spec 'binding-spec)
            (if (not (cdr parts)) (qr-el--walk (car parts))
              (qr-el--walk (cadr parts))
              (if (equal (qr-el--name (car parts)) "_") (qr-el--mark (car parts) 'ignored)
                (qr-el--bind (car parts) 'binding)))))))
    (qr-el--body (cdr args))))

(defun qr-el--invoke (args)
  (let* ((target (car args)) (form (qr-el--head target))
         (prefix (and target (qr-el-node-kind target))))
    (cond
     ((or (memq prefix '(function quote)) (member form '("function" "quote")))
      (qr-el--mark target 'designator)
      (when form (qr-el--mark (car (qr-el--kids target)) 'special))
      (let ((arg (nth (if form 1 0) (qr-el--kids target))))
        ;; A quoted symbol names the global function, even inside cl-labels.
        (let ((qr-el--functions
               (if (or (eq prefix 'quote) (equal form "quote"))
                   (cl-remove-if (lambda (x) (eq (qr-el-node-scope (cdr x)) 'local-function))
                                 qr-el--functions)
                 qr-el--functions)))
          (qr-el--function-arg arg t))))
     (t (qr-el--walk target)
        (when target (qr-el--note (qr-el-node-start target) 'dynamic-callee)))))
  (mapc #'qr-el--walk (cdr args)))

(defun qr-el--list (node)
  (let* ((items (qr-el--kids node)) (head (car items))
         (op (qr-el--name head)) (args (cdr items))
         (role (and op (qr-el--operator op))))
    (qr-el--mark node 'form)
    (when op (qr-el--function head role))
    (cond
     ((null items) (qr-el--mark node 'constant))
     ((not op)
      (if (equal (qr-el--head head) "lambda") (mapc #'qr-el--walk items)
        (qr-el--uncertain node 'computed-head)))
     ((eq (qr-el-node-scope head) 'local-function) (mapc #'qr-el--walk args))
     ((equal op "quote") (mapc #'qr-el--data args))
     ((equal op "function") (qr-el--function-arg (car args)))
     ((equal op "lambda") (qr-el--lambda (car args) (cdr args)))
     ((member op qr-el--defuns)
      (let ((name (car args)))
        (if (not (qr-el--name name)) (qr-el--uncertain node 'bad-definition)
          (qr-el--mark name (cond ((member op '("defmacro" "cl-defmacro")) 'define-macro)
                                  ((equal op "ert-deftest") 'define-test)
                                  (t 'define-function)) 'global name)
          (qr-el--lambda (cadr args) (cddr args) (qr-el--name name)))))
     ((member op qr-el--defvars)
      (let ((name (qr-el--name (car args))))
        (when name
          (qr-el--mark (car args) 'define-variable 'dynamic (car args))
          (push (cons name (car args)) qr-el--specials))
        (qr-el--walk (cadr args))
        (mapc #'qr-el--data (cddr args))))
     ((member op '("let" "let*" "letrec" "dlet")) (qr-el--let args op))
     ((member op '("when-let*" "if-let*" "and-let*" "when-let" "if-let"))
      (qr-el--conditional-let args op))
     ((member op '("pcase-let" "pcase-let*"))
      (qr-el--pattern-let args (equal op "pcase-let*")))
     ((member op '("pcase" "pcase-exhaustive"))
      (qr-el--walk (car args))
      (dolist (clause (cdr args))
        (let ((qr-el--vars qr-el--vars))
          (qr-el--mark clause 'clause)
          (qr-el--pattern (car (qr-el--kids clause)))
          (qr-el--body (cdr (qr-el--kids clause))))))
     ((member op '("cl-flet" "cl-labels")) (qr-el--local-functions args (equal op "cl-labels")))
     ((member op '("setq" "setq-default" "setq-local" "setf")) (qr-el--assign args op))
     ((member op '("push" "pop" "cl-incf" "cl-decf"))
      (let ((place (if (equal op "push") (cadr args) (car args))))
        (dolist (x args)
          (if (eq x place) (qr-el--place x 'read-write) (qr-el--walk x)))))
     ((member op '("dolist" "dotimes")) (qr-el--loop args))
     ((member op '("condition-case" "condition-case-unless-debug")) (qr-el--handler args))
     ((member op '("funcall" "apply")) (qr-el--invoke args))
     ((equal op "cond")
      (dolist (clause args)
        (qr-el--mark clause 'clause)
        (qr-el--body (qr-el--kids clause))))
     ((member op '("declare" "interactive-form")) (mapc #'qr-el--data args))
     ((and (eq role 'macro) (not (member op qr-el--body-macros)))
      (qr-el--note (qr-el-node-start node) 'macro-arguments op)
      (dolist (x args) (qr-el--data x 'opaque)))
     (t (qr-el--body args)))))

(defun qr-el--walk (n)
  (when n
    (let ((kind (qr-el-node-kind n)) (child (car (qr-el--kids n))))
      (cond
       ((eq kind 'symbol) (qr-el--variable n 'read))
       ((eq kind 'list) (qr-el--list n))
       ((eq kind 'quote) (qr-el--mark n 'quote) (qr-el--data child))
       ((eq kind 'function) (qr-el--mark n 'function) (qr-el--function-arg child))
       ((eq kind 'backquote) (qr-el--template child 1) (qr-el--mark n 'template))
       ((memq kind '(unquote splice dot)) (qr-el--uncertain n 'unexpected-reader-token))
       ((memq kind '(incomplete error)) (qr-el--data n 'incomplete))
       (t (qr-el--data n 'literal))))))

(defun qr-el--collect (nodes)
  ;; Look ahead for top-level functions, including calls to a later defun.
  (dolist (n nodes)
    (let ((op (qr-el--head n)) (id (cadr (qr-el--kids n))))
      (cond
       ((equal op "progn") (qr-el--collect (cdr (qr-el--kids n))))
       ((and (member op qr-el--defuns) (not (equal op "ert-deftest")) (qr-el--name id))
        (when (assoc (qr-el--name id) qr-el--functions)
          (qr-el--note (qr-el-node-start id) 'multiple-definitions (qr-el--name id)))
        (qr-el--mark id (if (member op '("defmacro" "cl-defmacro"))
                            'define-macro 'define-function) 'global id)
        (push (cons (qr-el--name id) id) qr-el--functions))))))

;;; Snapshot construction and query projections.

(defun fatfingererr/agent-ast (buffer)
  "Build an ephemeral semantic tree of the accessible Elisp BUFFER.
Use locally with qr-el-node accessors.  Send a focused agent-query to the
model.  Unsupported reader syntax stops at the last complete top-level form."
  (with-current-buffer buffer
    (save-excursion
      (save-match-data
        (save-restriction
          (unless (or (derived-mode-p 'emacs-lisp-mode 'lisp-interaction-mode)
                      (and (boundp 'emacs-lisp-mode-syntax-table)
                           (eq (syntax-table) emacs-lisp-mode-syntax-table)))
            (user-error "Expected Elisp mode or its syntax table"))
          (when (buffer-narrowed-p) (user-error "Narrowed buffer has unknown outer scope"))
          (when (> (buffer-size) 262144)
            (user-error "Over 262144 characters. Analyze complete forms in a temporary buffer"))
          (goto-char (point-min))
          (let* ((qr-el--symbols (obarray-make))
                 (qr-el--vars nil) (qr-el--functions nil) (qr-el--owner nil)
                 (qr-el--specials nil) (qr-el--notes nil)
                 (qr-el--lexical lexical-binding)
                 (parse-sexp-lookup-properties nil)
                 (tick (buffer-modified-tick))
                 roots stop)
            (setq stop
                  (catch 'qr-el-stop
                    (qr-el--space)
                    (while (not (eobp))
                      (push (qr-el--parse 0) roots)
                      (qr-el--space))
                    nil))
            (setq roots (nreverse roots))
            (qr-el--collect roots)
            (mapc #'qr-el--walk roots)
            (unless (= tick (buffer-modified-tick)) (user-error "Buffer changed during analysis"))
            (list :buffer (buffer-name) :tick tick :lexical qr-el--lexical
                  :range (list (point-min) (point-max)) :stopped stop
                  :diagnostics (nreverse qr-el--notes) :roots roots)))))))

(defun qr-el--at (nodes pos)
  (let ((n (cl-find-if (lambda (x) (and (<= (qr-el-node-start x) pos)
                                         (< pos (qr-el-node-end x)))) nodes)))
    (and n (or (qr-el--at (qr-el--kids n) pos) n))))

(defun qr-el--matches (n view target)
  (let ((role (qr-el-node-role n)) (name (qr-el--name n)))
    (pcase view
      ('tree t)
      ('at (and (<= (qr-el-node-start n) target) (< target (qr-el-node-end n))))
      ('definitions (and (memq role '(define-function define-variable define-macro define-test))
                         (or (null target) (equal target name))))
      ('bindings (and (memq role '(parameter binding)) (or (null target) (equal target name))))
      ('references
       (and (memq role '(read write read-write write-place function-ref indirect-call call special macro))
            (if (integerp target) (equal (qr-el-node-binding n) target)
              (equal name target))))
      ('writes (and (memq role '(write read-write write-place)) (or (null target) (equal name target))))
      ('calls (and (memq role '(call indirect-call macro special))
                   (or (null target) (equal target (qr-el-node-owner n)))))
      ('callers (and (memq role '(call indirect-call macro special)) (equal name target))))))

(defun qr-el--short (s)
  (if (and (stringp s) (> (length s) 96)) (concat (substring s 0 96) "...") s))

(defun qr-el--row (n parent)
  (list (qr-el-node-start n) (qr-el-node-end n) (qr-el-node-kind n)
        (qr-el--short (qr-el--name n)) (qr-el-node-role n) (qr-el-node-scope n)
        (qr-el-node-binding n) (qr-el--short (qr-el-node-owner n)) parent))

(defun qr-el--designator (n)
  "Recover a literal symbol from a quoted argument. Never print strings."
  (when n
    (let ((sym (cond ((memq (qr-el-node-kind n) '(quote function)) (car (qr-el--kids n)))
                     ((member (qr-el--head n) '("quote" "function")) (cadr (qr-el--kids n))))))
      (qr-el--short (qr-el--name sym)))))

(defun qr-el--link (n filter)
  "Project static feature, hook, advice and alias edges in executable forms."
  (let ((op (qr-el--head n)))
    (when (and op (eq (qr-el-node-role n) 'form)
               (or (null filter) (equal op filter))
               (member op '("require" "provide" "with-eval-after-load" "add-hook"
                            "remove-hook" "advice-add" "advice-remove" "defalias"
                            "defvaralias" "autoload" "keymap-set" "define-key")))
      (let* ((head (car (qr-el--kids n))) (args (cdr (qr-el--kids n)))
             (key (member op '("keymap-set" "define-key")))
             (subject (if key (qr-el--short (qr-el--name (car args)))
                        (qr-el--designator (car args))))
             (target (cond ((or key (equal op "advice-add")) (nth 2 args))
                           ((member op '("add-hook" "remove-hook" "advice-remove"
                                         "defalias" "defvaralias")) (cadr args)))))
        (unless (eq (qr-el-node-scope head) 'local-function)
          (list (qr-el-node-start n) (qr-el-node-end n) op subject
                (qr-el--designator target) (qr-el--short (qr-el-node-owner n))))))))

(defun fatfingererr/agent-select (ast view &optional target limit offset)
  "Select a bounded page from AST without reading the editor again.
VIEW is tree, at, definitions, bindings, references, writes, calls, callers,
links or diagnostics. TARGET is a name, an exact position for at or references,
or omitted for an unfiltered view. Calls filter on the enclosing definition.
The returned :next is an offset into the same result set."
  (unless (memq view '(tree at definitions bindings references writes calls callers links diagnostics))
    (user-error "Unknown Elisp query view"))
  (unless (pcase view
            ('at (integerp target))
            ('references (or (stringp target) (integerp target)))
            ('callers (stringp target))
            ((or 'tree 'diagnostics) (null target))
            (_ (or (null target) (stringp target))))
    (user-error "Invalid target for %s" view))
  (let* ((roots (plist-get ast :roots))
         (notes (plist-get ast :diagnostics))
         (skip (or offset 0)) (size (or limit 16))
         (count 0) rows)
    (unless (and (integerp skip) (>= skip 0) (integerp size) (<= 1 size 40))
      (user-error "Use a page size of 1 to 40 and a nonnegative offset"))
    (when (integerp target)
      (let ((range (plist-get ast :range)))
        (unless (and (<= (car range) target) (< target (cadr range)))
          (user-error "Expected a position inside the source range"))))
    (when (and (eq view 'references) (integerp target))
      (let ((n (qr-el--at roots target)))
        (setq target (and n (qr-el-node-binding n)))
        (unless target (user-error "No source binding at position. Query a name instead"))))
    (cl-labels
        ((emit (row)
           (when (and (>= count skip) (< count (+ skip size))) (push row rows))
           (setq count (1+ count)))
         (visit (n parent)
           (if (eq view 'links)
               (let ((link (qr-el--link n target))) (when link (emit link)))
             (when (qr-el--matches n view target) (emit (qr-el--row n parent))))
           (dolist (x (qr-el--kids n)) (visit x (qr-el-node-start n)))))
      (if (eq view 'diagnostics)
          (dolist (entry notes) (emit (mapcar #'qr-el--short entry)))
        (dolist (n roots) (visit n nil))))
    (list :buffer (plist-get ast :buffer) :tick (plist-get ast :tick)
          :lexical (plist-get ast :lexical) :stopped (plist-get ast :stopped)
          :diagnostics (length notes) :view view :total count
          :next (and (> count (+ skip size)) (+ skip size))
          :columns (pcase view
                     ('diagnostics '(start reason detail))
                     ('links '(start end operation subject target owner))
                     (_ '(start end kind name role scope binding owner parent)))
          :rows (nreverse rows))))

(defun fatfingererr/agent-query (buffer view &optional target limit offset expected-tick)
  "Analyze live Elisp BUFFER and select VIEW. See fatfingererr/agent-select.
For at, default TARGET to point or the previous character at buffer end.
Join eligible source symbols to the live
image. EXPECTED-TICK fences subsequent pages against concurrent edits."
  (with-current-buffer buffer
    (when (and expected-tick (/= expected-tick (buffer-modified-tick)))
      (user-error "Stale Elisp query. Recheck the buffer and start again"))
    (when (and (eq view 'at) (null target))
      (setq target (if (and (eobp) (not (bobp))) (1- (point)) (point))))
    (let* ((ast (fatfingererr/agent-ast (current-buffer)))
           (result (fatfingererr/agent-select ast view target limit offset))
           (n (and (eq view 'at) (qr-el--at (plist-get ast :roots) target))))
      (if (and (qr-el--name n)
               (not (memq (qr-el-node-role n) '(opaque literal data template incomplete)))
               (not (memq (qr-el-node-scope n) '(lexical unknown local-function)))
               (fboundp 'fatfingererr/agent-symbol))
          (append result (list :runtime (fatfingererr/agent-symbol (qr-el--name n))))
        result))))

(defun qr-el--file-lexical ()
  "Recognize the lexical-binding cookie without processing file variables."
  (goto-char (point-min))
  (when (looking-at-p "#!") (forward-line 1))
  (if (re-search-forward "-\\*-.*lexical-binding:[ \t]*\\(t\\|nil\\)\\_>.*-\\*-"
                         (line-end-position) t)
      (equal (match-string-no-properties 1) "t")
    'unknown))

(defun fatfingererr/agent-file-query (file view &optional target limit offset)
  "Query a local .el FILE. Prefer its visiting buffer, even if unsaved.
For an unvisited file, read a bounded snapshot without mode or local variable
initialization. Disk results have no live buffer tick. Use explicit positions."
  (save-match-data
    (let* ((path (expand-file-name file))
           (live (and (not (file-remote-p path)) (get-file-buffer path))))
      (unless (and (not (file-remote-p path)) (string-suffix-p ".el" path))
        (user-error "Expected a local .el file"))
      (if live
          (append (list :source 'buffer :file path :modified (buffer-modified-p live))
                  (fatfingererr/agent-query live view target limit offset))
        (unless (and (file-regular-p path) (<= (file-attribute-size (file-attributes path)) 262144))
          (user-error "Expected an existing regular file up to 262144 bytes"))
        (with-temp-buffer
          (let ((after-insert-file-functions nil) (format-alist nil))
            (insert-file-contents path nil 0 262145))
          (set-syntax-table emacs-lisp-mode-syntax-table)
          (setq-local lexical-binding (qr-el--file-lexical))
          (let ((ast (fatfingererr/agent-ast (current-buffer))))
            (setf (plist-get ast :buffer) nil (plist-get ast :tick) nil)
            (append (list :source 'disk :file path)
                    (fatfingererr/agent-select ast view target limit offset))))))))

(defun fatfingererr/agent-source-search (regexp scope &optional limit)
  "Return matching source lines for REGEXP in local SCOPE.
SCOPE is a local source file, a list of files, or an Elisp directory.
Explicit paths accept .el, .md, .rs, .py, .toml, .cpp, .hpp and CMakeLists.txt.
Directory searches
remain Elisp-only. Prefer visiting buffers, respecting
their accessible range. LIMIT defaults to 16 and is capped at 40.
Report :more when there are additional matches and :skipped for
disk files that are unreadable, nonregular or larger than 262144 bytes."
  (save-match-data
    (let* ((paths (mapcar #'expand-file-name (if (listp scope) scope (list scope))))
           (limit (max 1 (min 40 (or limit 16))))
           (count 0)
           rows skipped more)
      (when (or (null paths) (seq-some #'file-remote-p paths))
        (user-error "Expected local sources"))
      (when (and (stringp scope) (file-directory-p (car paths)))
        (setq paths (directory-files-recursively (car paths) "\\.el\\'")))
      (unless (seq-every-p
               (lambda (path)
                 (or (equal (file-name-nondirectory path) "CMakeLists.txt")
                     (member (file-name-extension path)
                             '("el" "md" "rs" "py" "toml" "cpp" "hpp"))))
               paths)
        (user-error "Expected supported source files or CMakeLists.txt"))
      (catch 'full
        (dolist (file (delete-dups paths))
          (let ((live (or (get-file-buffer file) (find-buffer-visiting file))))
            (with-temp-buffer
              (let ((source
                     (or live
                         (when (and (file-regular-p file)
                                    (file-readable-p file)
                                    (<= (file-attribute-size (file-attributes file)) 262144))
                           (let ((after-insert-file-functions nil) (format-alist nil))
                             (insert-file-contents file nil 0 262144))
                           (current-buffer)))))
                (if (null source)
                    (push file skipped)
                  (with-current-buffer source
                    (save-excursion
                      (let ((case-fold-search nil))
                        (goto-char (point-min))
                        (while (and (not (eobp))
                                    (re-search-forward regexp nil t))
                          (when (= count limit)
                            (setq more t)
                            (throw 'full nil))
                          (goto-char (match-beginning 0))
                          (push (list file (line-number-at-pos (point) t)
                                      (if live 'buffer 'disk)
                                      (buffer-substring-no-properties
                                       (line-beginning-position)
                                       (min (line-end-position)
                                            (+ (line-beginning-position) 240))))
                                rows)
                          (setq count (1+ count))
                          (forward-line 1))))))))))
        nil)
      (list :columns '(file line source text) :rows (nreverse rows)
            :more more :skipped (nreverse skipped)))))

;;; agent-elisp.el ends here
