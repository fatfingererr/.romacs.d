;;; agent-github.el --- Read GitHub from Romacs -*- lexical-binding: t; -*-

(require 'json)
(require 'pp)
(require 'project)
(require 'subr-x)

(declare-function romacs-term-create-command-buffer "romacs-term"
                  (name program args directory cols rows &optional focus))
(declare-function romacs-term-running-p "romacs-term" ())

(define-error 'my/gh-auth-error "GitHub authentication required" 'user-error)
(defvar my/gh-login-buffer nil "Terminal running the current GitHub CLI login.")

(defun my/github-login ()
  "Open an interactive GitHub CLI login in a Romacs terminal.
M-x my/github-login resumes an active login or starts a fresh one.
Complete the prompts in the terminal, then retry M-x my/github-show."
  (interactive)
  (require 'romacs-term)
  (if (and (buffer-live-p my/gh-login-buffer)
           (with-current-buffer my/gh-login-buffer (romacs-term-running-p)))
      (pop-to-buffer my/gh-login-buffer)
    (setq my/gh-login-buffer
          (romacs-term-create-command-buffer
           "*GitHub Login*" (or (executable-find "gh") (user-error "Cannot find gh"))
           '("auth" "login" "--hostname" "github.com") (expand-file-name "~/")
           (window-body-width) (window-body-height) t))))

(defun my/gh-failure (status repo kind)
  "Report a failed gh query of KIND for REPO using STATUS and buffer output.
Signal a distinct login error without echoing raw command output."
  (let ((case-fold-search t))
    (cond
     ((or (eql status 4)
          (re-search-forward
           "gh auth login\\|HTTP 401\\|bad credentials\\|requires authentication\\|not logged in"
           nil t))
      (signal 'my/gh-auth-error '("Run M-x my/github-login")))
     ((and (memq kind '(issues issue))
           (re-search-forward "disabled issues\\|issues.*disabled" nil t))
      (user-error "GitHub Issues is disabled for %s" repo))
     (t (user-error "GitHub %s query failed for %s (%s). Check access and connectivity"
                    kind repo status)))))

(defun my/gh-url-repo (url)
  "Return OWNER/REPO for a github.com Git URL, or nil for other hosts.
Accept HTTP(S), Git, SSH and scp-style remotes without exposing userinfo."
  (let ((case-fold-search t))
    (when (string-match
           (concat "\\`\\(?:\\(?:https?\\|ssh\\|git\\)://"
                   "\\(?:[^/@[:space:]]+@\\)?github\\.com\\(?::[0-9]+\\)?/"
                   "\\|\\(?:[^/@:[:space:]]+@\\)?github\\.com:\\)"
                   "\\([a-z0-9-]+\\)/\\([a-z0-9_.-]+\\)/?\\'")
           url)
      (let ((owner (match-string 1 url))
            (repo (string-remove-suffix ".git" (match-string 2 url))))
        (unless (member repo '("" "." ".."))
          (concat owner "/" repo))))))

(defun my/gh-project-repo (&optional choose)
  "Find the current project's GitHub OWNER/REPO from fetch remotes.
Prefer origin, then upstream, then other remotes. With CHOOSE, prompt
in the minibuffer when distinct repositories are available, showing each
remote name beside its OWNER/REPO. Return nil when none can be resolved."
  (condition-case nil
      (when-let* ((root (if-let* ((project (project-current nil)))
                             (project-root project)
                           (locate-dominating-file default-directory ".git"))))
        (let ((default-directory (file-name-as-directory (expand-file-name root)))
              (process-environment (cons "LC_ALL=C" process-environment))
              (case-fold-search nil)
              origin upstream other seen choices)
          (with-temp-buffer
            (when (eql 0 (process-file "git" nil '(t nil) nil "remote" "-v"))
              (goto-char (point-min))
              (while (re-search-forward
                      "^\\([^[:space:]]+\\)\t\\([^[:space:]]+\\) (fetch)" nil t)
                (let* ((name (match-string 1))
                       (repo (my/gh-url-repo (match-string 2))))
                  (when repo
                    (let ((entry (cons (format "%s  %s" name repo) repo)))
                      (pcase name
                        ("origin" (push entry origin))
                        ("upstream" (push entry upstream))
                        (_ (push entry other)))))))
              (dolist (entry (append (nreverse origin) (nreverse upstream)
                                     (nreverse other)))
                (let ((repo (downcase (cdr entry))))
                  (unless (member repo seen)
                    (push repo seen)
                    (push entry choices))))
              (setq choices (nreverse choices))
              (if (and choose (cdr choices))
                  (cdr (assoc (completing-read "Repository: " choices nil t
                                               nil nil (caar choices))
                              choices))
                (cdar choices))))))
    (file-error nil)))

(defun my/github-query (kind repo &optional number limit)
  "Read KIND from explicit OWNER/REPO and return decoded JSON.
NUMBER selects an issue or pull request. LIMIT caps lists at 100."
  (unless (and (stringp repo)
               (string-match-p "\\`[A-Za-z0-9-]+/[A-Za-z0-9_.-]+\\'" repo))
    (user-error "Use OWNER/REPO"))
  (when (and (memq kind '(issue pull))
             (not (and (integerp number) (> number 0))))
    (user-error "Supply a positive issue or pull request number"))
  (setq limit (or limit 20))
  (unless (and (integerp limit) (<= 1 limit 100))
    (user-error "Use a limit from 1 to 100"))
  (let* ((args
          (pcase kind
            ('repo (list "repo" "view" repo "--json"
                         "nameWithOwner,description,url,defaultBranchRef,isPrivate"))
            ((or 'issues 'pulls)
             (list (if (eq kind 'issues) "issue" "pr") "list"
                   "--repo" repo "--state" "all" "--limit" (number-to-string limit)
                   "--json" "number,title,state,updatedAt,url"))
            ((or 'issue 'pull)
             (list (if (eq kind 'issue) "issue" "pr") "view"
                   (number-to-string number) "--repo" repo "--json"
                   "number,title,state,body,comments,labels,url"))
            ('releases (list "release" "list" "--repo" repo "--limit"
                             (number-to-string limit) "--json"
                             "tagName,name,publishedAt,isDraft,isPrerelease"))
            ('runs (list "run" "list" "--repo" repo "--limit"
                         (number-to-string limit) "--json"
                         "databaseId,displayTitle,status,conclusion,url"))
            (_ (user-error "Unknown GitHub query type: %s" kind))))
         (program (or (executable-find "gh") (user-error "Cannot find gh")))
         (coding-system-for-read 'utf-8)
         (process-environment (append '("GH_PROMPT_DISABLED=1" "GH_NO_UPDATE_NOTIFIER=1")
                                      process-environment)))
    (with-temp-buffer
      (let ((status (apply #'process-file program nil '(t t) nil args)))
        (goto-char (point-min))
        (unless (eql status 0)
          (my/gh-failure status repo kind))
        (json-parse-buffer :object-type 'alist :array-type 'list)))))

(defun my/github-show (kind repo &optional number limit)
  "Display KIND for REPO in a read-only buffer.
Interactively infer OWNER/REPO from the current project's GitHub
remotes. Choose a repository in the minibuffer when several match, or
enter OWNER/REPO manually when none match. NUMBER selects an issue or
pull request.  LIMIT caps list results.  Run with M-x my/github-show.
When authentication fails, open M-x my/github-login for manual login."
  (interactive
   (let ((kind (intern (completing-read "GitHub query: "
                                       '("repo" "issues" "issue" "pulls" "pull"
                                         "releases" "runs") nil t))))
     (list kind (or (my/gh-project-repo t)
                    (read-string "Repository (OWNER/REPO): "))
           (when (memq kind '(issue pull)) (read-number "Number: ")))))
  (let ((data (condition-case nil
                  (my/github-query kind repo number limit)
                (my/gh-auth-error
                 (my/github-login)
                 (user-error "Complete gh auth login in the terminal, then retry M-x my/github-show"))))
        (buffer (get-buffer-create (format "*GitHub %s %s%s*" repo kind
                                           (if number (format " #%d" number) "")))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (if (memq kind '(issue pull))
            (progn
              (insert (alist-get 'title data) "\n" (alist-get 'url data) "\n\n"
                      (or (alist-get 'body data) "") "\n")
              (dolist (comment (alist-get 'comments data))
                (insert "\n" (or (alist-get 'login (alist-get 'author comment)) "")
                        "\n" (or (alist-get 'body comment) "") "\n")))
          (pp data (current-buffer)))
        (goto-char (point-min))
        (special-mode)))
    (pop-to-buffer buffer)))

(provide 'agent-github)
