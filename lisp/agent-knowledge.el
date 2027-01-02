;;; agent-knowledge.el --- Browse project knowledge -*- lexical-binding: t; -*-

(require 'button)
(require 'json)
(require 'outline)
(require 'project)
(require 'subr-x)

(defvar-local my/kg-file nil)
(defvar-local my/kg-document nil)
(defvar-local my/kg-links nil)

(defun my/kg-jump (button)
  "Jump to the node or evidence row referenced by BUTTON and reveal its context."
  (let* ((key (button-get button 'my/kg-target))
         (pos (gethash key my/kg-links)))
    (unless pos (user-error "Missing graph reference: %s" (cdr key)))
    (goto-char pos)
    (save-excursion
      (re-search-backward "^\\* ")
      (outline-show-children))
    (outline-show-entry)))

(defun my/kg-source (button)
  "Visit BUTTON's local project source at its referenced line or symbol."
  (let* ((loc (button-get button 'my/kg-locator))
         (split (string-match "\\(?:#\\(.+\\)\\|:\\([0-9]+\\)\\)\\'" loc))
         (symbol (and split (match-string 1 loc)))
         (line (and split (match-string 2 loc)))
         (file (expand-file-name (if split (substring loc 0 split) loc) default-directory)))
    (unless (and (file-in-directory-p file default-directory) (file-regular-p file))
      (user-error "Source is unavailable in this project: %s" loc))
    (find-file file)
    (when (or line symbol) (goto-char (point-min)))
    (cond (line (forward-line (1- (string-to-number line))))
          (symbol
           (when (search-forward symbol nil t) (beginning-of-line))))))

(defun my/kg-ref (kind id label)
  "Insert a clickable LABEL for the graph row identified by KIND and ID."
  (insert-text-button label 'follow-link t 'action #'my/kg-jump
                      'my/kg-target (cons kind id)))

(defun my/kg-refs (ids)
  "Insert a row of clickable evidence links for IDS."
  (when ids
    (insert "  ")
    (dolist (id ids)
      (my/kg-ref 'evidence id id)
      (insert "  "))
    (insert "\n")))

(defun my/kg-fold-click (button)
  "Toggle the outline section containing BUTTON."
  (goto-char (button-start button))
  (beginning-of-line)
  (outline-cycle))

(defun my/kg-activate ()
  "Press RET to follow a link at point or toggle the current heading."
  (interactive)
  (if-let* ((button (button-at (point))))
      (button-activate button)
    (outline-cycle)))

(defun my/kg-fold-all ()
  "Press 0 to fold the tree to its top-level sections."
  (interactive)
  (outline-hide-sublevels 1))

(defun my/kg-status (status)
  "Format STATUS with a face that distinguishes verified, open and stale claims."
  (propertize (or status "") 'face
              (pcase status
                ("verified" 'success)
                ((or "conflicting" "stale") 'error)
                ((or "unknown" "inferred" "reported") 'warning)
                (_ 'shadow))))

(defun my/kg-heading (depth format-string &rest args)
  "Insert a heading at DEPTH using FORMAT-STRING and ARGS."
  (insert (propertize (concat (make-string depth ?*) " ")
                      'display (make-string (* 2 (1- depth)) ?\s)))
  (insert-text-button "▸" 'follow-link t 'face 'shadow 'action #'my/kg-fold-click
                      'help-echo "Toggle this branch")
  (insert " " (propertize (replace-regexp-in-string "[[:cntrl:]]" " "
                                                    (apply #'format format-string args))
                           'face (if (= depth 1) 'font-lock-keyword-face
                                   'font-lock-function-name-face))
          "\n"))

(defun my/kg-body (value)
  "Insert VALUE as indented body text so it cannot introduce a heading."
  (when (stringp value)
    (dolist (line (split-string value "\n"))
      (insert "  " line "\n"))))

(defun my/kg-draw (document)
  "Render DOCUMENT as an outline of its handoff, nodes, relationships and evidence."
  (pcase-let* ((file (or my/kg-file "Preview in this session"))
               (start (string-match "^```json[ \t]*\r?\n" document))
               (json-start (and start (match-end 0)))
               (end (and json-start (string-match "^```[ \t]*\r?$" document json-start)))
               (graph (and end (json-parse-string (substring document json-start end)
                                                 :object-type 'alist :array-type 'list)))
               (nodes (alist-get 'nodes graph))
               (edges (alist-get 'edges graph))
               (evidence (alist-get 'evidence graph))
               (snapshot (alist-get 'snapshot graph))
               (labels (make-hash-table :test 'equal)))
    (unless (eq (alist-get 'schema_version graph) 1)
      (user-error "Expected a schema version 1 knowledge graph"))
    (dolist (node nodes)
      (puthash (alist-get 'id node) (alist-get 'label node) labels))
    (let ((inhibit-read-only t))
      (erase-buffer)
      (setq my/kg-document document
            my/kg-links (make-hash-table :test 'equal))
      (insert (propertize (buffer-name) 'face 'bold) "\n" file "\n"
              "TAB fold   RET open   n/p move   a expand   0 fold all   g refresh   q quit\n\n")
      (my/kg-heading 1 "Handoff")
      (my/kg-body (string-trim (substring document 0
                                         (or (string-match "^```mermaid" document) start))))
      (my/kg-heading 1 "Snapshot")
      (dolist (field '(branch head captured_at scope))
        (when-let* ((value (alist-get field snapshot)))
          (my/kg-body (format "%s  %s" field value))))
      (my/kg-heading 1 "Knowledge (%d)" (length nodes))
      (dolist (node nodes)
        (let ((id (alist-get 'id node)))
          (puthash (cons 'node id) (point) my/kg-links)
          (my/kg-heading 2 "%s" (alist-get 'label node))
          (end-of-line 0)
          (insert "  " (propertize (alist-get 'kind node) 'face 'shadow)
                  "  " (my/kg-status (alist-get 'status node)))
          (forward-line 1)
          (my/kg-body (alist-get 'summary node))
          (dolist (edge edges)
            (when (equal id (alist-get 'from edge))
              (let ((target (alist-get 'to edge)))
                (my/kg-heading 3 "%s →" (alist-get 'relation edge))
                (end-of-line 0)
                (insert " ")
                (my/kg-ref 'node target (gethash target labels target))
                (insert "  " (my/kg-status (alist-get 'status edge)))
                (forward-line 1)
                (my/kg-refs (alist-get 'evidence edge)))))
          (when-let* ((refs (alist-get 'evidence node)))
            (my/kg-heading 3 "Evidence")
            (my/kg-refs refs))))
      (my/kg-heading 1 "Evidence (%d)" (length evidence))
      (dolist (row evidence)
        (puthash (cons 'evidence (alist-get 'id row)) (point) my/kg-links)
        (my/kg-heading 2 "%s  [%s]" (alist-get 'id row) (alist-get 'kind row))
        (when-let* ((loc (alist-get 'locator row)))
          (insert "  ")
          (insert-text-button loc 'follow-link t 'action #'my/kg-source 'my/kg-locator loc)
          (insert "\n"))
        (dolist (field '(note revision observed_at fingerprint))
          (my/kg-body (alist-get field row)))
        (when (eq (alist-get 'unsaved row) t)
          (my/kg-body "Unsaved buffer")))
      (outline-hide-sublevels 2)
      (goto-char (point-min))
      (set-buffer-modified-p nil))))

(defun my/kg-refresh ()
  "Press g to reload this project's saved graph and reset the outline."
  (interactive)
  (unless my/kg-file
    (user-error "This preview has no saved graph to reload"))
  (let ((file my/kg-file))
    (my/kg-draw (with-temp-buffer
                  (insert-file-contents file)
                  (buffer-string)))))

(defvar my/kg-mode-map)
(setq my/kg-mode-map
  (let ((map (make-sparse-keymap)))
    (dolist (key '("TAB" "<tab>"))
      (define-key map (kbd key) #'outline-cycle))
    (define-key map (kbd "RET") #'my/kg-activate)
    (define-key map (kbd "n") #'outline-next-visible-heading)
    (define-key map (kbd "p") #'outline-previous-visible-heading)
    (define-key map (kbd "a") #'outline-show-all)
    (define-key map (kbd "0") #'my/kg-fold-all)
    (define-key map (kbd "g") #'my/kg-refresh)
    map))

(define-derived-mode my/kg-mode special-mode "Romacs Knowledge"
  "Browse a read-only project knowledge tree.
Use TAB to fold, RET to follow links, n and p to move, a and 0 to
expand or fold all sections, and g to reload the source."
  (setq-local outline-regexp "\\*+")
  (outline-minor-mode 1))

(defun my/kg-tree (&optional root)
  "Open the saved knowledge graph for ROOT in its project-named tree.
With no ROOT, use the current project. With a prefix, prompt for ROOT.
Use M-m p k to open the tree or return to an existing preview.
Press TAB to toggle a heading, RET to follow links, n or p to move,
g to reload, and q to quit."
  (interactive (list (when current-prefix-arg (read-directory-name "Project root: "))))
  (let* ((dir (file-name-as-directory
               (file-truename (or root (when-let* ((p (project-current))) (project-root p))
                                  default-directory))))
         (file (expand-file-name ".romacs/knowledge-graph.md" dir))
         (name (format "*%s: Romacs Knowledge*" (file-name-nondirectory (directory-file-name dir))))
         (b (get-buffer name))
         (saved (file-readable-p file)))
    (unless (or saved b) (user-error "No readable knowledge graph at %s" file))
    (when (and b (not (with-current-buffer b
                        (and (derived-mode-p 'my/kg-mode) (equal default-directory dir)))))
      (user-error "Knowledge buffer name already in use: %s" name))
    (with-current-buffer (or b (setq b (get-buffer-create name)))
      (unless (derived-mode-p 'my/kg-mode) (my/kg-mode))
      (when saved
        (setq default-directory dir my/kg-file file)
        (my/kg-refresh)))
    (pop-to-buffer b)))

(provide 'agent-knowledge)
;;; agent-knowledge.el ends here
