;;; agent-context.el --- Small live queries for Romacs agents  -*- lexical-binding: t; -*-

;; The launch note is identical across projects.  No editor state goes into
;; the system prompt. Keep scratch bindings short and local. Resolve shared
;; names against their owner and version before reusing them.
(defun fatfingererr/agent-context-note (_directory)
  "Advertise the local skill to harnesses that have Romacs tools."
  (when (romacs-agent--local-sockets-p)
    (list :note
          (concat
           "For editor, code, config and data tasks where Romacs helps, "
           "use query-romacs. Read it once via romacs_eval with "
           "(fatfingererr/agent-skill). For GitHub queries and issue reply drafts, "
           "read (fatfingererr/agent-skill 'romacs-github). "
           "For Windows metrics, use (fatfingererr/system-metrics 'cpu) "
           "or (fatfingererr/system-metrics 'memory) through romacs_eval. "
           "For reusable rules and decisions, read (fatfingererr/agent-skill 'domain-logic) "
           "and check (fatfingererr/skill-index). For data-backed recommendations, "
           "scenario comparisons and audits, also read (fatfingererr/agent-skill 'logical-reasoning). "
           "Model the decision before analysis, run typed rules on actual inputs, "
           "record evidence and check the resulting goals before answering. "
           "Prefer focused read-only Elisp. Use short, clear locals in tight scopes. "
           "Check shared references against their owner and version. "
           "Use fatfingererr/agent-context for live buffers, "
           "fatfingererr/agent-symbol for runtime bindings and "
           "fatfingererr/agent-query or fatfingererr/agent-file-query "
           "for the Elisp AST, scopes, references and calls. "
           "For packages, use the skill's inspection examples before file searches "
           "or listings. Return compact Lisp values directly. "
           "Use directory-files and file-truename for paths. "
           "When reaching for rg, read (fatfingererr/agent-skill 'romacs-commands) "
           "and call fatfingererr/agent-rg through romacs_eval. "
           "Use scripts or temporary files only as needed. Respect permissions. "
           "For Git, read skills/romacs-git/SKILL.md in this configuration "
           "or invoke /romacs-git in Claude Code. Run Git directly through "
           "Romacs Elisp, without a shell."))))

(with-eval-after-load 'romacs-agent-core
  (add-hook 'romacs-agent-directory-functions #'fatfingererr/agent-context-note t))

(defun fatfingererr/agent-skill (&optional skill)
  "Return local SKILL text.  Default to query-romacs."
  (let* ((name (pcase skill
                 ((or 'nil 'query-romacs) "query-romacs")
                 ('manage-romacs-plan "manage-romacs-plan")
                 ('logical-reasoning "logical-reasoning")
                 ('domain-logic "domain-logic")
                 ('romacs-commands "romacs-commands")
                 ('romacs-github "romacs-github")
                 (_ (user-error "Unknown Romacs skill: %s" skill))))
         (file (expand-file-name (concat "skills/" name "/SKILL.md")
                                 fatfingererr/config-directory)))
    (if-let* ((buffer (get-file-buffer file)))
        (with-current-buffer buffer
          (buffer-substring-no-properties (point-min) (point-max)))
      (with-temp-buffer
        (insert-file-contents file)
        (buffer-substring-no-properties (point-min) (point-max))))))

(autoload 'fatfingererr/github-query
  (expand-file-name "lisp/agent-github.el" fatfingererr/config-directory))
(autoload 'fatfingererr/github-show
  (expand-file-name "lisp/agent-github.el" fatfingererr/config-directory) nil t)

(defun fatfingererr/agent-rg (directory pattern &optional paths globs limit)
  "Search disk under DIRECTORY for an rg regexp PATTERN.
A nil PATTERN lists files.  PATHS are search roots and GLOBS are rg
include or exclude patterns.  Return :status, :source, :lines and :more.
LIMIT bounds returned lines and defaults to 20.  Exit status 1 means
no matches.  Use agent-source-search to include unsaved Elisp changes."
  (let ((default-directory (file-name-as-directory (expand-file-name directory)))
        (program (or (executable-find "rg") (user-error "Cannot find rg on exec-path")))
        (limit (or limit 20))
        (coding-system-for-read 'utf-8))
    (unless (and (integerp limit) (> limit 0))
      (user-error "LIMIT must be a positive integer"))
    (with-temp-buffer
      (let* ((status (apply #'process-file program nil '(t t) nil
                            (append '("--no-config" "--color" "never")
                                    (if pattern
                                        (list "--no-heading" "--with-filename"
                                              "--line-number" "-e" pattern)
                                      '("--files"))
                                    (mapcan (lambda (glob) (list "-g" glob)) globs)
                                    (list "--") paths)))
             (lines (split-string (buffer-string) "\n" t)))
        (list :status status :source 'disk :lines (seq-take lines limit)
              :more (> (length lines) limit))))))

(defun fatfingererr/agent-git-worktree-check (directory &rest paths)
  "Return Git status and unstaged diff checks for DIRECTORY.
Optional PATHS limit both checks.  Each result has :status and :output.
The status check avoids optional index writes."
  (let ((default-directory (file-name-as-directory (expand-file-name directory)))
        (coding-system-for-read 'utf-8))
    (list
     :worktree
     (with-temp-buffer
       (let ((status (apply #'process-file "git" nil '(t t) nil
                            "--no-optional-locks" "status" "--short" "--" paths)))
         (list :status status :output (string-trim-right (buffer-string)))))
     :diff-check
     (with-temp-buffer
       (let ((status (apply #'process-file "git" nil '(t t) nil
                            "diff" "--check" "--" paths)))
         (list :status status :output (string-trim-right (buffer-string))))))))

(defun fatfingererr/agent-git-patch-check (directory patch)
  "Check whether unified diff PATCH applies to the index in DIRECTORY.
Return a plist with :status and :output.  The index is left untouched."
  (unless (string-prefix-p "diff --git " patch)
    (user-error "Expected a unified Git diff"))
  (let ((default-directory (file-name-as-directory (expand-file-name directory)))
        (coding-system-for-write 'utf-8-unix))
    (with-temp-buffer
      (insert patch)
      (unless (bolp)
        (insert "\n"))
      (let ((status (call-process-region (point-min) (point-max) "git"
                                         t '(t t) nil
                                         "apply" "--cached" "--check" "-")))
        (list :status status :output (string-trim (buffer-string)))))))

(defun fatfingererr/agent-wmi-query (class properties)
  "Read local Windows WMI CLASS and return rows as a list of alists.
PROPERTIES is a nonempty list of field names.  Query root/cimv2 via
Windows PowerShell and signal an error if the provider fails."
  (unless (eq system-type 'windows-nt)
    (user-error "This probe requires Windows"))
  (unless (and (consp properties)
               (seq-every-p
                (lambda (name)
                  (and (stringp name)
                       (string-match-p "\\`[A-Za-z_][A-Za-z_0-9]*\\'" name)))
                (cons class properties)))
    (user-error "Expected a WMI class and a nonempty list of field names"))
  (let ((powershell (executable-find "powershell.exe"))
        (default-directory temporary-file-directory))
    (unless powershell
      (user-error "Windows PowerShell is unavailable"))
    (with-temp-buffer
      (let* ((coding-system-for-read 'utf-8)
             (status
              (process-file
               powershell nil '(t t) nil "-NoProfile" "-NonInteractive" "-Command"
               (format (concat "[Console]::OutputEncoding = [Text.Encoding]::UTF8; "
                               "$ErrorActionPreference = 'Stop'; "
                               "$rows = @(Get-WmiObject -Class %s | Select-Object %s); "
                               "ConvertTo-Json -InputObject $rows -Compress")
                       class (mapconcat #'identity properties ",")))))
        (unless (eql status 0)
          (error "WMI query for %s failed (%s): %s" class status
                 (string-trim (buffer-string))))
        (goto-char (point-min))
        (json-parse-buffer :object-type 'alist :array-type 'list :null-object nil)))))

(defun fatfingererr/agent-windows-counter-count (metric)
  "Return the number of WMI rows available for CPU, MEMORY, or NETWORK METRIC."
  (let ((class (alist-get metric
                          '((cpu . "Win32_PerfRawData_Counters_ProcessorInformation")
                            (memory . "Win32_OperatingSystem")
                            (network . "Win32_PerfRawData_Tcpip_NetworkInterface")))))
    (unless class
      (user-error "Expected cpu, memory, or network"))
    (length (fatfingererr/agent-wmi-query class '("__CLASS")))))

(defun fatfingererr/agent-symbol (name)
  "Describe NAME in the current buffer without interning it or reading values.
Report direct function bindings only.  A primitive's declared effect says
nothing about argument evaluation, callbacks or the rest of a form."
  (let ((s (intern-soft name)))
    (when (or s (equal name "nil"))
      (let* ((fn (symbol-function s))
             (kind (cond ((null fn) nil)
                         ((symbolp fn) 'alias)
                         ((autoloadp fn) 'autoload)
                         ((eq (car-safe fn) 'macro) 'macro)
                         ((special-form-p s) 'special-form)
                         ((subrp fn) 'primitive)
                         (t 'function))))
        (append (list :symbol s :bound (boundp s) :local (local-variable-p s)
                      :function kind)
                (cond
                 ((eq kind 'alias) (list :target fn))
                 ((eq kind 'autoload) (list :library (nth 1 fn)))
                 ((and (subrp fn) (fboundp 'romacs--subr-effect))
                  (list :primitive-effect (romacs--subr-effect fn)))
                 ((memq kind '(function macro))
                  (list :origin (symbol-file s 'defun)))))))))

(defun fatfingererr/agent--token ()
  "Take a short symbol token at point without invoking the Lisp reader."
  (skip-chars-forward " \t\r\n")
  (let ((start (point)))
    (when (> (skip-syntax-forward "w_" (min (point-max) (+ start 65))) 0)
      (when (<= (- (point) start) 64)
        (buffer-substring-no-properties start (point))))))

(defun fatfingererr/agent--form (start)
  "Summarize the list at START.  Leave an unfinished end unknown."
  (goto-char (1+ start))
  (let ((head (and (eq (char-after start) ?\() (fatfingererr/agent--token))))
    (list head start (condition-case nil (scan-sexps start 1) (scan-error nil))
          (when (member head '("defun" "defmacro" "defsubst" "defvar" "defconst"
                               "defcustom" "cl-defun" "cl-defmacro" "ert-deftest"))
            (fatfingererr/agent--token)))))

(defun fatfingererr/agent--lisp-path (pos)
  "Describe the innermost eight enclosing forms at POS, outside in."
  (let* ((parse-sexp-ignore-comments t)
         (state (parse-partial-sexp (point-min) pos))
         (kind (cond ((nth 3 state) 'string) ((nth 4 state) 'comment) (t 'code)))
         (starts (nth 9 state)))
    (when (and (eq kind 'code) (not (nth 5 state))
               (memq (char-after pos) '(?\( ?\[)))
      (setq starts (append starts (list pos))))
    (list :in kind :depth (length starts)
          :forms (mapcar #'fatfingererr/agent--form (last starts 8)))))

(defun fatfingererr/agent--tree-path (parser pos)
  "Describe up to eight named nodes covering POS in an existing PARSER."
  (let ((node (treesit-node-descendant-for-range
               (treesit-parser-root-node parser) pos (min (1+ pos) (point-max)) t))
        path)
    (while (and node (< (length path) 8))
      (when (treesit-node-check node 'named)
        (push (list (treesit-node-type node) (treesit-node-start node)
                    (treesit-node-end node) (treesit-node-check node 'has-error))
              path))
      (setq node (treesit-node-parent node)))
    (list :language (treesit-parser-language parser) :nodes path)))

(defun fatfingererr/agent--syntax (pos)
  "Use the active syntax table or existing parsers at POS."
  (cond
   ((buffer-narrowed-p) 'narrowed)
   ((or (and (boundp 'emacs-lisp-mode-syntax-table)
             (eq (syntax-table) emacs-lisp-mode-syntax-table))
        (derived-mode-p 'lisp-data-mode 'emacs-lisp-mode 'lisp-mode
                        'scheme-mode 'clojure-mode))
    (fatfingererr/agent--lisp-path pos))
   ((fboundp 'treesit-parser-list)
    (let ((parsers (treesit-parser-list)))
      (cond ((cdr parsers) (list :languages (mapcar #'treesit-parser-language parsers)))
            (parsers (fatfingererr/agent--tree-path (car parsers) pos)))))))

(defun fatfingererr/agent-context (buffer &optional pos)
  "Return metadata and a syntax path for live BUFFER at POS or its point.
BUFFER is a name or buffer object.  Positions are one-based, ends exclusive.
Respect narrowing.  Never visit a file, create a parser or evaluate source."
  (unless (buffer-live-p (get-buffer buffer))
    (user-error "Expected a live buffer"))
  (with-current-buffer buffer
    (save-match-data
      (save-excursion
        (let ((at (or pos (point))))
          (unless (and (integerp at) (<= (point-min) at (point-max)))
            (user-error "Position outside accessible buffer"))
          (list :buffer (buffer-name) :file buffer-file-name :mode major-mode
                :tick (buffer-modified-tick) :modified (buffer-modified-p)
                :at at :range (list (point-min) (point-max))
                :syntax (fatfingererr/agent--syntax at)))))))

;;; agent-context.el ends here
