;;; skill.el --- Release checks for an Elisp module -*- lexical-binding: t; -*-
(require 'agent-logic)
(declare-function fatfingererr/agent-ast "agent-elisp" (buffer))
(declare-function fatfingererr/agent-select "agent-elisp" (ast view &optional target limit offset))

;; The assignment of objects to resources is scoped to one task.
(fatfingererr/define-logical-skill logical-reasoning 1
  ((module elisp-file) (api interface))
  ((balanced (elisp-file) test) (exports (elisp-file interface) review))
  ((a test) (b review) (c publish))
  ((syntax "2.04" (fact balanced module))
   (surface "2.06" (fact exports module api))
   (checked "5.01" (and syntax surface))
   (blocked "5.1" (N checked))
   (ready "6.1" (not blocked)))
  (ready))

(defun fatfingererr/logic-check-module-v1 (lease event id)
  "Verify ID on an Elisp buffer matching LEASE's exact content revision.
The module is the buffer text. The interface is fatfingererr/plan-commit."
  (let* ((w (ffl--agent lease)) (spec (ffl--world-spec w))
         (tick (buffer-modified-tick)) truth ref)
    (unless (and (eq (plist-get spec :name) 'logical-reasoning)
                 (= (plist-get spec :version) 1)
                 (not (buffer-narrowed-p))
                 (equal (secure-hash 'sha256 (current-buffer)) (ffl--world-rev w)))
      (ffl--fail "Wrong module snapshot or contract"))
    (save-excursion
      (save-restriction
        (widen)
        (with-syntax-table emacs-lisp-mode-syntax-table
          (pcase id
            ('syntax
             (ffl--agent lease 'test w)
             (setq truth (condition-case nil (progn (check-parens) 'true)
                           (user-error 'false))
                   ref "check-parens"))
            ('surface
             (ffl--agent lease 'review w)
             (let ((ast (fatfingererr/agent-ast (current-buffer))))
               (when (or (plist-get ast :stopped)
                         (cl-some (lambda (d)
                                    (not (memq (cadr d) '(macro-arguments dynamic-callee
                                                          generalized-place multiple-definitions))))
                                  (plist-get ast :diagnostics)))
                 (ffl--fail "Incomplete AST"))
               (let ((r (fatfingererr/agent-select ast 'definitions "fatfingererr/plan-commit" 2)))
                 (setq truth (if (= 1 (plist-get r :total)) 'true 'false)
                       ref "agent-select: unique fatfingererr/plan-commit"))))
            (_ (ffl--fail "No module verifier for %s" id))))))
    (unless (= tick (buffer-modified-tick)) (ffl--fail "Module changed"))
    (fatfingererr/logic-record lease event id 'confirmed truth ref)
    truth))
;;; skill.el ends here
