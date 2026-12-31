;;; agent-github.el --- Read GitHub from Romacs -*- lexical-binding: t; -*-

(require 'json)
(require 'pp)

(defun fatfingererr/github-query (kind repo &optional number limit)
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
         (process-environment (cons "GH_PROMPT_DISABLED=1" process-environment)))
    (with-temp-buffer
      (let ((status (apply #'process-file program nil '(t nil) nil args)))
        (unless (eql status 0)
          (user-error "GitHub query failed (%s); check gh authentication, access and connectivity"
                      status))
        (goto-char (point-min))
        (json-parse-buffer :object-type 'alist :array-type 'list)))))

(defun fatfingererr/github-show (kind repo &optional number limit)
  "Display a GitHub query in a read-only Romacs buffer."
  (interactive
   (let ((kind (intern (completing-read "GitHub query: "
                                       '("repo" "issues" "issue" "pulls" "pull"
                                         "releases" "runs") nil t))))
     (list kind (read-string "Repository (OWNER/REPO): ")
           (when (memq kind '(issue pull)) (read-number "Number: ")))))
  (let ((data (fatfingererr/github-query kind repo number limit))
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
