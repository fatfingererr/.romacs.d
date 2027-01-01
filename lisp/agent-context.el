;;; agent-context.el --- Small live queries for Romacs agents  -*- lexical-binding: t; -*-

;; The launch note is identical across projects.  No editor state goes into
;; the system prompt. Keep scratch bindings short and local. Resolve shared
;; names against their owner and version before reusing them.
(defun my/agent-dir-note (_directory)
  "Advertise the local skill to harnesses that have Romacs tools."
  (when (romacs-agent--local-sockets-p)
    (list :note
          (concat
           "For editor, code, config and data tasks where Romacs helps, "
           "use query-romacs. Read it once via romacs_eval with "
           "(my/agent-skill). For GitHub queries and issue reply drafts, "
           "read (my/agent-skill 'romacs-github). "
           "For Windows metrics, use (my/system-metrics 'cpu) "
           "or (my/system-metrics 'memory) through romacs_eval. "
           "For reusable rules and decisions, read (my/agent-skill 'domain-logic) "
           "and check (my/skill-index). For data-backed recommendations, "
           "scenario comparisons and audits, also read (my/agent-skill 'logical-reasoning). "
           "Model the decision before analysis, run typed rules on actual inputs, "
           "record evidence and check the resulting goals before answering. "
           "Prefer focused read-only Elisp. Use short, clear locals in tight scopes. "
           "Check shared references against their owner and version. "
           "Use my/agent-context for live buffers, "
           "my/agent-symbol for runtime bindings and "
           "my/agent-query or my/agent-file-query "
           "for the Elisp AST, scopes, references and calls. "
           "For packages, use the skill's inspection examples before file searches "
           "or listings. Return compact Lisp values directly. "
           "Use directory-files and file-truename for paths. "
           "When reaching for rg, read (my/agent-skill 'romacs-commands) "
           "and call my/agent-rg through romacs_eval. "
           "Use scripts or temporary files only as needed. Respect permissions. "
           "For navigation and toolchain diagnosis, use the query-romacs source navigation examples. "
           "For Git, read (my/agent-skill 'romacs-git) "
           "or invoke /romacs-git in Claude Code. Run Git directly through "
           "Romacs Elisp, without a shell."))))

(with-eval-after-load 'romacs-agent-core
  (add-hook 'romacs-agent-directory-functions #'my/agent-dir-note t))

(defun my/agent-skill (&optional skill)
  "Return SKILL text, preferring a visiting buffer including unsaved edits.
SKILL is a symbol or string, optionally prefixed with $ or /, and
defaults to query-romacs.  Search Romacs skills before user-installed
agent skills.  Reject unknown names and paths without visiting files."
  (let* ((id (or skill 'query-romacs))
         (raw (if (symbolp id) (symbol-name id) id))
         (name (cond
                 ((equal raw "/romacs-plan") "plan")
                 ((equal raw "/unittes") "unittest")
                 ((stringp raw)
                  (let ((s (if (string-match-p "\\`[$/]" raw) (substring raw 1) raw)))
                    (and (string-match-p "\\`[a-z0-9]+\\(?:-[a-z0-9]+\\)*\\'" s) s)))))
         (file (and name
                    (locate-file (concat name "/SKILL.md")
                                 (list (expand-file-name "skills" my/config-directory)
                                       (expand-file-name "~/.agents/skills"))
                                 '("") #'file-regular-p))))
    (unless file
      (user-error "Unknown Romacs skill: %s" skill))
    (if-let* ((buffer (get-file-buffer file)))
        (with-current-buffer buffer
          (buffer-substring-no-properties (point-min) (point-max)))
      (with-temp-buffer
        (insert-file-contents file)
        (buffer-substring-no-properties (point-min) (point-max))))))

(autoload 'my/github-query
  (expand-file-name "lisp/agent-github.el" my/config-directory))
(autoload 'my/github-show
  (expand-file-name "lisp/agent-github.el" my/config-directory) nil t)
(autoload 'my/github-login
  (expand-file-name "lisp/agent-github.el" my/config-directory) nil t)

(defun my/agent-rg (directory pattern &optional paths globs limit)
  "Search disk under DIRECTORY for an rg regexp PATTERN.
A nil PATTERN lists files.  PATHS are search roots and GLOBS are rg
include or exclude patterns.  Return :status, :source, :lines and :more.
LIMIT bounds returned lines and defaults to 20.  Exit status 1 means
no matches.  Use `my/agent-search' for unsaved Elisp changes or
`my/project-read' for a complete project file of any source type."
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

(defun my/git-check-tree (directory &rest paths)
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

(defun my/git-check-patch (directory patch)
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

(defun my/tree-usage (path)
  "Measure logical bytes beneath local PATH without following links.
Return a plist with the absolute path, bytes, file count, skipped link
count and inaccessible entry count.  Sizes are logical file lengths.
For a drive breakdown call this on each immediate child separately."
  (when (file-remote-p path)
    (user-error "Storage measurements require a local path"))
  (let* ((path (directory-file-name (expand-file-name path)))
         (pending (list (cons path (file-attributes path))))
         (bytes 0) (files 0) (links 0) (errors 0))
    (while pending
      (let* ((entry (pop pending))
             (name (car entry))
             (attrs (cdr entry))
             (kind (file-attribute-type attrs)))
        (cond
         ((null attrs) (cl-incf errors))
         ((stringp kind) (cl-incf links))
         ((eq kind t)
          (condition-case nil
              (dolist (child (directory-files-and-attributes
                              name t directory-files-no-dot-files-regexp t))
                (push child pending))
            (file-error (cl-incf errors))))
         (t
          (cl-incf files)
          (cl-incf bytes (file-attribute-size attrs))))))
    (list :path path :bytes bytes :files files :links links :errors errors)))

(defun my/agent-wmi-query (class properties)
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

(defun my/win-counter-count (metric)
  "Return the number of WMI rows available for CPU, MEMORY, or NETWORK METRIC."
  (let ((class (alist-get metric
                          '((cpu . "Win32_PerfRawData_Counters_ProcessorInformation")
                            (memory . "Win32_OperatingSystem")
                            (network . "Win32_PerfRawData_Tcpip_NetworkInterface")))))
    (unless class
      (user-error "Expected cpu, memory, or network"))
    (length (my/agent-wmi-query class '("__CLASS")))))

(defun my/agent-symbol (name)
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

(defun my/agent--token ()
  "Take a short symbol token at point without invoking the Lisp reader."
  (skip-chars-forward " \t\r\n")
  (let ((start (point)))
    (when (> (skip-syntax-forward "w_" (min (point-max) (+ start 65))) 0)
      (when (<= (- (point) start) 64)
        (buffer-substring-no-properties start (point))))))

(defun my/agent--form (start)
  "Summarize the list at START.  Leave an unfinished end unknown."
  (goto-char (1+ start))
  (let ((head (and (eq (char-after start) ?\() (my/agent--token))))
    (list head start (condition-case nil (scan-sexps start 1) (scan-error nil))
          (when (member head '("defun" "defmacro" "defsubst" "defvar" "defconst"
                               "defcustom" "cl-defun" "cl-defmacro" "ert-deftest"))
            (my/agent--token)))))

(defun my/agent--lisp-path (pos)
  "Describe the innermost eight enclosing forms at POS, outside in."
  (let* ((parse-sexp-ignore-comments t)
         (state (parse-partial-sexp (point-min) pos))
         (kind (cond ((nth 3 state) 'string) ((nth 4 state) 'comment) (t 'code)))
         (starts (nth 9 state)))
    (when (and (eq kind 'code) (not (nth 5 state))
               (memq (char-after pos) '(?\( ?\[)))
      (setq starts (append starts (list pos))))
    (list :in kind :depth (length starts)
          :forms (mapcar #'my/agent--form (last starts 8)))))

(defun my/agent--tree-path (parser pos)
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

(defun my/agent--syntax (pos)
  "Use the active syntax table or existing parsers at POS."
  (cond
   ((buffer-narrowed-p) 'narrowed)
   ((or (and (boundp 'emacs-lisp-mode-syntax-table)
             (eq (syntax-table) emacs-lisp-mode-syntax-table))
        (derived-mode-p 'lisp-data-mode 'emacs-lisp-mode 'lisp-mode
                        'scheme-mode 'clojure-mode))
    (my/agent--lisp-path pos))
   ((fboundp 'treesit-parser-list)
    (let ((parsers (treesit-parser-list)))
      (cond ((cdr parsers) (list :languages (mapcar #'treesit-parser-language parsers)))
            (parsers (my/agent--tree-path (car parsers) pos)))))))

(defun my/agent-context (buffer &optional pos)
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
                :syntax (my/agent--syntax at)))))))

;;; agent-context.el ends here
