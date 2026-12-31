;;; jump.el --- Source navigation  -*- lexical-binding: t; -*-

(require 'seq)
(require 'xref)

(defun my/rebuild-tags ()
  "Generate TAGS at the root of the current Git worktree and return its path.
Start in the visited file's directory, the current Dired directory,
or the buffer's working directory, including for agent buffers.
Index tracked and unignored new source files."
  (interactive)
  (let* ((dir (cond ((derived-mode-p 'dired-mode) (dired-current-directory))
                    (buffer-file-name (file-name-directory buffer-file-name))
                    (t default-directory)))
         (root (my/tags-git dir "rev-parse" "--show-toplevel"))
         (default-directory
          (if root
              (file-name-as-directory
               (expand-file-name (string-trim-right root "[\r\n]+") dir))
            (user-error "Not in a Git worktree: %s" dir)))
         (etags (or (executable-find "etags")
                    (user-error "Cannot find etags on exec-path")))
         (files
          (with-temp-buffer
            (unless (eq 0 (process-file "git" nil '(t t) nil "ls-files" "-z"
                                        "--cached" "--others" "--exclude-standard"
                                        "--" "*.el" "*.c" "*.h" "*.cc" "*.cpp"
                                        "*.cxx" "*.hh" "*.hpp" "*.hxx" "*.py" "*.rs"))
              (user-error "Cannot list Git source files: %s" (buffer-string)))
            (seq-filter
             (lambda (file)
               (and (file-regular-p file) (not (file-symlink-p file))))
             (split-string (buffer-string) "\0" t))))
         (tags (expand-file-name "TAGS")))
    (unless files
      (user-error "No supported source files in %s" default-directory))
    (let ((output (make-temp-file (expand-file-name ".TAGS-"))))
      (unwind-protect
          (with-temp-buffer
            (insert (mapconcat (lambda (file) (concat "./" file)) files "\n") "\n")
            (let ((coding-system-for-write 'utf-8-unix))
              (unless (eq 0 (call-process-region (point-min) (point-max)
                                                etags t t nil "-o" output "-"))
                (user-error "etags failed: %s" (buffer-string))))
            (rename-file output tags t))
        (when (file-exists-p output)
          (delete-file output))))
    (message "Indexed %d files in %s" (length files) tags)
    tags))

;; For C++ sources that define members as `Class::name(...)'.

(defun my/goto-define ()
  "On a `Class::name(' line, jump to the first place NAME occurs in the buffer."
  (interactive)
  (beginning-of-line)
  (search-forward "::")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-min))
    (search-forward name)
    (recenter-top-bottom)))

(defun my/goto-fn-line ()
  "Jump back to the previous `::' line, the definition point is in."
  (interactive)
  (search-backward "::"))

(defun my/quick-goto-define ()
  "From inside a definition, jump to where its name is first used."
  (interactive)
  (my/goto-fn-line)
  (my/goto-define))

(defun my/goto-function ()
  "On a declaration `TYPE name(', jump to its last `::name' definition."
  (interactive)
  (back-to-indentation)
  (search-forward " ")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-max))
    (search-backward (concat "::" name))
    (recenter-top-bottom)))


(require 'subr-x)

(defvar my/tags-pending (make-hash-table :test #'equal))

(defun my/tags-git (root &rest args)
  "Run Git with ARGS in ROOT and return its stdout on success."
  (let ((default-directory root)
        (coding-system-for-read 'utf-8-unix))
    (with-temp-buffer
      (when (eq 0 (apply #'process-file "git" nil '(t nil) nil args))
        (buffer-string)))))

(defun my/tags-cache (root)
  "Return the cache directory for Git worktree ROOT."
  (expand-file-name (secure-hash 'sha256 root)
                    (expand-file-name "cache/etags/" my/config-directory)))

(defun my/tags-exclude (root path rule)
  "Ensure Git worktree ROOT ignores PATH via local exclude RULE."
  (unless (my/tags-git root "check-ignore" "--" path)
    (let* ((result (my/tags-git root "rev-parse" "--git-path" "info/exclude"))
           (file (and result (expand-file-name (string-trim result) root))))
      (unless file (error "Cannot locate Git exclude in %s" root))
      (make-directory (file-name-directory file) t)
      (with-temp-buffer
        (when (file-exists-p file) (insert-file-contents file))
        (unless (save-excursion
                  (goto-char (point-min))
                  (re-search-forward (concat "^" (regexp-quote rule) "$") nil t))
          (goto-char (point-max))
          (unless (bolp) (insert "\n"))
          (insert rule "\n")
          (write-region (point-min) (point-max) file nil 'silent)))
      (unless (my/tags-git root "check-ignore" "--" path)
        (error "Git exclude does not cover %s in %s" path root)))))

(defun my/tags-build (root cache head)
  "Build TAGS from ROOT and publish it in CACHE for commit HEAD."
  (let* ((default-directory root)
         (etags (or (executable-find "etags") (error "Cannot find etags")))
         (raw (my/tags-git root "ls-files" "-z" "--cached" "--others"
                           "--exclude-standard" "--"
                           "*.el" "*.c" "*.h" "*.cc" "*.cpp" "*.cxx" "*.hh"
                           "*.hpp" "*.hxx" "*.py" "*.rs" "*.js" "*.ts"
                           "*.java" "*.go" "*.rb" "*.php" "*.sh"))
         (output (make-temp-file (expand-file-name ".TAGS-" cache)))
         (stamp (expand-file-name "HEAD" cache)))
    (unwind-protect
        (progn
          (unless raw (error "Cannot list source files in %s" root))
          (with-temp-buffer
            (dolist (file (delete-dups (split-string raw "\0" t)))
              (when (and (file-regular-p file) (not (file-symlink-p file)))
                (when (string-match-p "[\n\r]" file)
                  (error "etags cannot read this filename from stdin: %S" file))
                (insert (expand-file-name file root) "\n")))
            (unless (zerop (buffer-size))
              (let ((coding-system-for-write 'utf-8-unix))
                (unless (eq 0 (call-process-region
                               (point-min) (point-max) etags t t nil
                               "-o" output "-"))
                  (error "etags failed in %s: %s" root (buffer-string))))))
          (when (equal head (my/tags-git root "rev-parse" "--verify" "HEAD"))
            (when (file-exists-p stamp) (delete-file stamp))
            (rename-file output (expand-file-name "TAGS" cache) t)
            (write-region head nil stamp nil 'silent)))
      (when (file-exists-p output) (delete-file output)))))

(defun my/tags-refresh (root)
  "Ensure ROOT has a local Projectile marker and refresh its cached TAGS."
  (unwind-protect
      (let* ((head (my/tags-git root "rev-parse" "--verify" "HEAD"))
             (cache (my/tags-cache root))
             (stamp (expand-file-name "HEAD" cache))
             (marker (expand-file-name ".projectile" root)))
        (unless (or (file-exists-p marker) (file-symlink-p marker)
                    (my/tags-git root "ls-files" "--error-unmatch" "--" ".projectile"))
          (my/tags-exclude root ".projectile" "/.projectile")
          (write-region "" nil marker nil 'silent nil 'excl))
        (when (and head
                   (not (and (file-exists-p (expand-file-name "TAGS" cache))
                             (file-readable-p stamp)
                             (with-temp-buffer
                               (insert-file-contents-literally stamp)
                               (equal head (buffer-string))))))
          (my/tags-exclude my/config-directory
                           (file-relative-name (expand-file-name "TAGS" cache)
                                               my/config-directory)
                           "/cache/etags/")
          (make-directory cache t)
          (my/tags-build root cache head)))
    (remhash root my/tags-pending)))

(defun my/tags-queue (dir)
  "Queue a Git TAGS check for the local worktree containing DIR."
  (when (and (stringp dir) (not (file-remote-p dir)))
    (when-let* ((top (locate-dominating-file dir ".git"))
                (root (file-name-as-directory (file-truename top))))
      (unless (gethash root my/tags-pending)
        (puthash root
                 (run-with-idle-timer
                  0.2 nil
                  (lambda (worktree)
                    (condition-case err
                        (my/tags-refresh worktree)
                      (error (message "Project TAGS: %s" (error-message-string err)))))
                  root)
                 my/tags-pending))
      root)))

(defconst my/tags-source-regexp
  (rx "." (or "el" "c" "h" "cc" "cpp" "cxx" "hh" "hpp" "hxx"
              "py" "rs" "js" "ts" "java" "go" "rb" "php" "sh") eos)
  "File suffixes indexed by the automatic worktree TAGS builder.")

(defun my/clangd-build (root)
  "Return the local CMake build directory used to index worktree ROOT."
  (let ((path (directory-file-name
               (subst-char-in-string ?\\ ?/ (file-truename root)))))
    (expand-file-name (secure-hash 'sha256 (if (eq system-type 'windows-nt)
                                             (downcase path)
                                           path))
                      (expand-file-name "cache/clangd/" my/config-directory))))

(defun my/clangd-contact (&optional _interactive project)
  "Return the C/C++ server command for Eglot's PROJECT.
Use the resolved clangd executable and the project's compilation database
when available.  Fall back to ccls if clangd is unavailable."
  (let* ((project (or project (project-current)))
         (root (if project (project-root project) default-directory))
         (clangd (executable-find "clangd"))
         (database (my/clangd-build root))
         (previous (expand-file-name "build/clangd" root)))
    (cond
     ((not clangd) (list "ccls"))
     ((file-readable-p (expand-file-name "compile_commands.json" database))
      (list clangd "--background-index-priority=normal"
            (concat "--compile-commands-dir=" database)))
     ((file-readable-p (expand-file-name "compile_commands.json" previous))
      (list clangd (concat "--compile-commands-dir=" previous)))
     (t (list clangd)))))

(defun my/clangd-cmake (root build)
  "Return the CMake command to configure ROOT in BUILD, or nil without tools.
On Windows, use the local Visual Studio Build Tools environment if needed."
  (when-let ((cmake (executable-find "cmake")))
    (let* ((args (list "-S" root "-B" build "-G" "Ninja"
                       "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON"))
           (base (and (eq system-type 'windows-nt)
                      (getenv "ProgramFiles(x86)")))
           (vs (and base (expand-file-name "Microsoft Visual Studio/2022/BuildTools/" base)))
           (vcvars (and vs (expand-file-name "VC/Auxiliary/Build/vcvars64.bat" vs)))
           (ninja (and vs (expand-file-name
                           "Common7/IDE/CommonExtensions/Microsoft/CMake/Ninja/ninja.exe" vs))))
      (cond
       ((and vcvars (file-readable-p vcvars) (file-readable-p ninja))
        (list "cmd.exe" "/d" "/s" "/c"
              (concat "\"call \"" (convert-standard-filename vcvars) "\" && "
                      (mapconcat (lambda (arg) (concat "\"" arg "\""))
                                 (append (cons cmake args)
                                         (list "-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY"
                                               (concat "-DCMAKE_MAKE_PROGRAM=" ninja)))
                                 " ")
                      "\"")))
       ((executable-find "ninja") (cons cmake args))))))

(defun my/start-source-lsp (root)
  "Start Eglot for the current source file under ROOT without prompting.
For CMake C/C++ projects, generate a compilation database in
the local Romacs cache when CMake and Ninja are available."
  (require 'eglot)
  (unless (eglot-managed-p)
    (let* ((cpp (derived-mode-p 'c-mode 'c++-mode 'c-ts-mode 'c++-ts-mode))
           (build (my/clangd-build root))
           (log (format " *clangd CMake %s*" root))
           (configure (and cpp (executable-find "clangd")
                           (file-readable-p (expand-file-name "CMakeLists.txt" root))
                           (not (file-readable-p (expand-file-name "compile_commands.json" root)))
                           (not (file-readable-p (expand-file-name "build/clangd/compile_commands.json" root)))
                           (not (file-readable-p (expand-file-name "compile_commands.json" build)))
                           (my/clangd-cmake root build))))
      (if configure
          (unless (get-buffer-process log)
            (let ((default-directory root)
                  (w32-quote-process-args
                   (unless (equal (car configure) "cmd.exe") t))
                  (source (current-buffer)))
              (make-process
               :name "clangd CMake" :buffer (get-buffer-create log) :noquery t
               :command configure
               :sentinel
               (lambda (process _event)
                 (when (memq (process-status process) '(exit signal))
                   (unless (zerop (process-exit-status process))
                     (message "clangd CMake configure failed; see %s" log))
                   (when (buffer-live-p source)
                     (with-current-buffer source (eglot-ensure))))))))
        (when (or (not cpp) (executable-find "clangd") (executable-find "ccls"))
          (eglot-ensure))))))

(defun my/tags-attach ()
  "Queue a Git TAGS check and select the worktree table in this buffer."
  (when-let* ((root (my/tags-queue default-directory)))
    (let* ((cached (expand-file-name "TAGS" (my/tags-cache root)))
           (manual (expand-file-name "TAGS" root)))
      (setq-local tags-file-name nil)
      (setq-local tags-table-list
                  (if (file-readable-p manual) (list manual cached) (list cached)))
      (when (and buffer-file-name (derived-mode-p 'prog-mode)
                 (string-match-p my/tags-source-regexp buffer-file-name))
        ;; Eglot prepends its backend once it manages this buffer.
        (unless (or (bound-and-true-p xref-etags-mode)
                    (and (fboundp 'eglot-managed-p) (eglot-managed-p)))
          (xref-etags-mode 1))
        (unless (derived-mode-p 'emacs-lisp-mode)
          (condition-case err
              (my/start-source-lsp root)
            (error (message "Eglot startup: %s" (error-message-string err)))))))))

(defun my/tags-agent (cwd &rest _)
  "Queue a Git TAGS check when starting an agent in CWD."
  (my/tags-queue cwd))

(defun my/tags-projectile ()
  "Queue a Git TAGS check after Projectile switches projects."
  (my/tags-queue (projectile-project-root)))

(require 'etags)
;; Keep existing tables and reread rebuilt indexes without prompting.
(setq tags-add-tables t
      tags-revert-without-query t)
(add-hook 'find-file-hook #'my/tags-attach)
(add-hook 'dired-after-readin-hook #'my/tags-attach)

(cl-defmethod xref-backend-definitions :around ((backend (eql eglot)) identifier)
  "Look up IDENTIFIER through BACKEND, then search readable project TAGS on a miss."
  (or (cl-call-next-method)
      (let ((tags-table-list (seq-filter #'file-readable-p tags-table-list)))
        (when tags-table-list
          (when-let ((name (if (symbolp identifier)
                              (symbol-name identifier)
                            (substring-no-properties identifier))))
            (xref-backend-definitions 'etags name))))))

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '((c-mode c++-mode c-ts-mode c++-ts-mode) . my/clangd-contact)))
(with-eval-after-load 'projectile
  (add-hook 'projectile-after-switch-project-hook #'my/tags-projectile))
(advice-add 'romacs-agent-start :before #'my/tags-agent)

;;; jump.el ends here
