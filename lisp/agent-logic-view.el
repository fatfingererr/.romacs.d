;;; agent-logic-view.el --- Inspect a logical world and run a local example -*- lexical-binding: t; -*-

(require 'agent-logic)
(require 'button)
(defvar fatfingererr/config-directory)
(declare-function fatfingererr/logic-check-module-v1 "skill" (lease event id))

(defconst ffl-view--chapters
  '("World" "States of affairs" "Picture" "Proposition"
    "Truth functions" "General form" "Limits"))
(defvar-local ffl-view--ticket nil)
(defvar-local ffl-view--id nil)
(defvar-local ffl-view--page nil)

(defvar fatfingererr/logic-mode-map
  (let ((m (make-sparse-keymap)))
    (set-keymap-parent m special-mode-map)
    (define-key m (kbd "g") #'fatfingererr/logic-refresh)
    (define-key m (kbd "TAB") #'fatfingererr/logic-cycle)
    (define-key m (kbd "n") #'fatfingererr/logic-next)
    (define-key m (kbd "p") #'fatfingererr/logic-previous)
    m))

(define-derived-mode fatfingererr/logic-mode special-mode "Logical world"
  "Inspect a pinned task. Use n/p, TAB, RET on a claim, g or q."
  (setq-local truncate-lines nil))

(defun ffl-view--link (id label)
  (insert-text-button label 'follow-link t 'action
                      (lambda (_) (setq ffl-view--id id) (fatfingererr/logic-refresh))))

(defun ffl-view--order (w)
  (sort (copy-sequence (plist-get (ffl--world-spec w) :claims))
        (lambda (x y) (string< (cadr x) (cadr y)))))

(defun ffl-view--move (delta)
  (let* ((w (ffl--current ffl-view--ticket))
         (ids (mapcar #'car (ffl-view--order w))))
    (setq ffl-view--id
          (nth (mod (+ (cl-position ffl-view--id ids) delta) (length ids)) ids))
    (fatfingererr/logic-refresh)))

(defun fatfingererr/logic-next () (interactive) (ffl-view--move 1))
(defun fatfingererr/logic-previous () (interactive) (ffl-view--move -1))

(defun fatfingererr/logic-cycle ()
  "Change the projection without changing the selected proposition."
  (interactive)
  (setq ffl-view--page (pcase ffl-view--page
                         ('evidence 'graph) ('graph 'table)
                         ('table 'history) (_ 'evidence)))
  (fatfingererr/logic-refresh))

(defun ffl-view--detail (w id)
  (let* ((spec (ffl--world-spec w)) (deps (plist-get spec :deps))
         (expr (nth 2 (ffl--claim w id))) (v (ffl--value w id)))
    (insert (format "\n%s   %s   %S\n\n" ffl-view--page id expr))
    (pcase ffl-view--page
      ('graph
       (dolist (edge deps)
         (ffl-view--link (car edge) (format "%-15s" (car edge)))
         (insert " requires  ")
         (if (cdr edge)
             (dolist (d (cdr edge)) (ffl-view--link d (format "%s " d)))
           (insert "external evidence"))
         (insert "\n")))
      ('table
       (let ((table (fatfingererr/logic-table
                     (if (cdr (assq id deps)) expr id))))
         (insert "Classical assignments to immediate inputs\n")
         (dolist (row (cons (car table) (cadr table)))
           (insert (mapconcat #'symbol-name row "    ") "\n"))))
      ('history
       (dolist (snapshot (ffl--world-history w))
         (insert (format "%s  %S\n" (plist-get snapshot :revision)
                         (cdr (assq id (plist-get snapshot :claims))))))
       (unless (ffl--world-history w) (insert "No prior generation.\n")))
      (_
       (insert (format "State %s   Evidence IDs %S\n" (plist-get v :state)
                       (plist-get v :evidence)))
       (dolist (e (reverse (ffl--world-events w)))
         (when (or (eq id (plist-get e :claim))
                   (member (plist-get e :id) (plist-get v :evidence)))
           (insert (format "%s  %s / %s   %s %s   %s\n"
                           (plist-get e :id) (plist-get e :role)
                           (plist-get e :session) (plist-get e :kind)
                           (plist-get e :truth) (plist-get e :ref)))))))))

(defun fatfingererr/logic-refresh ()
  "Render a single world. Never silently switch to a newer generation."
  (interactive)
  (let ((inhibit-read-only t) (ticket ffl-view--ticket) pos)
    (erase-buffer)
    (condition-case err
        (let* ((w (ffl--current ticket)) (spec (ffl--world-spec w))
               (cs (ffl-view--order w)) (plan (ffl--world-plan w)))
          (insert (propertize (format "%s    %s v%d\n" (car ticket) (plist-get spec :name)
                                      (plist-get spec :version)) 'face 'bold)
                  (format "%s   %s\n" (ffl--world-source w) (ffl--world-rev w))
                  "n/p select   RET follow   TAB change view   g refresh   q quit\n\n")
          (cl-loop for name in ffl-view--chapters for i from 1 do
                   (insert (format "%d  %s\n" i name))
                   (dolist (c cs)
                     (when (string-prefix-p (number-to-string i) (cadr c))
                       (let* ((id (car c)) (v (ffl--value w id)) (sel (eq id ffl-view--id)))
                         (insert (if sel " > " "   ")
                                 (make-string (max 0 (- (length (cadr c)) 2)) ?\s))
                         (when sel (setq pos (point)))
                         (ffl-view--link id (format "%-8s %-16s" (cadr c) id))
                         (insert (format "%-8s %s\n" (or (plist-get v :truth) "—")
                                         (plist-get v :state)))))))
          (insert (format "\nGoals %S   Roles %S   Publication %S\n" (plist-get spec :goals)
                          (mapcar #'car (ffl--world-roles w)) (ffl--world-publication w)))
          (when plan (insert (format "Next %S\n" (fatfingererr/plan-next plan))))
          (ffl-view--detail w ffl-view--id))
      (error (insert (format "\nUnavailable — %s\n" (error-message-string err)))))
    (goto-char (or pos (point-min)))
    (set-buffer-modified-p nil)))

(defun fatfingererr/logic-inspect (task)
  "Open the current generation of TASK. Each task has its own view."
  (interactive
   (list (intern-soft (completing-read "Task: " (mapcar #'symbol-name (hash-table-keys ffl--worlds))
                                       nil t))))
  (let* ((w (gethash task ffl--worlds))
         (name (format "*Logic %s*" task)) (existing (get-buffer name)))
    (unless w (ffl--fail "No active task"))
    (when (and existing (not (eq (buffer-local-value 'major-mode existing)
                                 'fatfingererr/logic-mode)))
      (ffl--fail "View buffer name already in use"))
    (pop-to-buffer (get-buffer-create name))
    (fatfingererr/logic-mode)
    (setq ffl-view--ticket (ffl--copy (ffl--world-ticket w))
          ffl-view--id (car (plist-get (ffl--world-spec w) :goals))
          ffl-view--page 'evidence)
    (fatfingererr/logic-refresh)))

(defun ffl-demo--observe (h)
  "Perform two independent checks of a fixed, inert source buffer."
  (let* ((a (fatfingererr/logic-join h 'a "demo-test"))
         (b (fatfingererr/logic-join h 'b "demo-review"))
         (c (fatfingererr/logic-join h 'c "demo-check"))
         (plan (fatfingererr/logic-plan
                h '((1 "Balance" nil consp t) (2 "API" nil consp t)
                    (3 "Decision" ((1 0) (2 0)) consp))))
         (ok (fatfingererr/logic-check-module-v1 a "parse" 'syntax)))
    (fatfingererr/plan-commit plan 1 (list ok))
    (let ((found (fatfingererr/logic-check-module-v1 b "api" 'surface)))
      (fatfingererr/plan-commit plan 2 (list found)))
    (let ((answer (plist-get (ffl--value (ffl--current h) 'ready) :truth)))
      (fatfingererr/plan-commit plan 3 (list answer))
      (list c answer (fatfingererr/logic-publish c)))))

(defun fatfingererr/logic-demo (&optional keep)
  "Check a repository module, then rename a definition in a private copy.
Interactively keep the task open for inspection. Never run the inspected code."
  (interactive "p")
  (let ((source "lisp/agent-plan.el") (task 'logic-demo) h peer result done)
    (unwind-protect
        (with-temp-buffer
          (insert-file-contents (expand-file-name source fatfingererr/config-directory))
          (set-syntax-table emacs-lisp-mode-syntax-table)
          (let ((rev (secure-hash 'sha256 (current-buffer))))
            (setq h (fatfingererr/logic-open 'logical-reasoning task source rev))
            (let* ((first (ffl-demo--observe h))
                   (before (fatfingererr/logic-picture (car first) 'ready)))
              (setq peer (fatfingererr/logic-open 'logical-reasoning 'logic-peer source rev))
              (let* ((reader (fatfingererr/logic-join peer 'c "demo-reader"))
                     (shared (fatfingererr/logic-reuse reader (nth 2 first))))
                (unless (equal shared before) (ffl--fail "Handoff mismatch")))
              (goto-char (point-min))
              (search-forward "(defun fatfingererr/plan-commit ")
              (replace-match "(defun demo-renamed " t t)
              (setq h (fatfingererr/logic-advance h (secure-hash 'sha256 (current-buffer))))
              (let* ((stale (plist-get (ffl--value (ffl--current h) 'ready) :state))
                     (second (ffl-demo--observe h)))
                (setq result
                      (list :task h :first (cadr first) :after-edit stale :second (cadr second)
                            :metrics (fatfingererr/runtime-run 'logic-stats (symbol-name task))
                            :reader (fatfingererr/logic-stats 'logic-peer))
                      done t)))))
      (when peer (fatfingererr/logic-close peer))
      (when (and h (not (and keep done))) (fatfingererr/logic-close h)))
    (when (called-interactively-p 'interactive) (fatfingererr/logic-inspect task))
    result))

(defun fatfingererr/logic-end-view-task ()
  "Discard the task only if this view still owns the current ticket."
  (interactive)
  (when (and ffl-view--ticket (yes-or-no-p "Release this task and its history? "))
    (fatfingererr/logic-close ffl-view--ticket)
    (quit-window t)))

(provide 'agent-logic-view)
;;; agent-logic-view.el ends here
