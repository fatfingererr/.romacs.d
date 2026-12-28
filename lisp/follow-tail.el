;;; follow-tail.el --- Follow a buffer's end, as `tail -f' does  -*- lexical-binding: t; -*-

(defvar fatfingererr/follow-tail-interval 0.5
  "Seconds between checks that a followed buffer's windows show its end.")

(defvar fatfingererr/follow-tail--timer nil
  "The timer that keeps followed buffers at their end, while any is followed.")

(define-minor-mode fatfingererr/follow-tail-mode
  "Keep every window showing this buffer at its end as text arrives.
Point moves to the end and the last line stays at the window's bottom."
  :lighter " Tail"
  (fatfingererr/follow-tail--sync-timer)
  (when fatfingererr/follow-tail-mode (fatfingererr/follow-tail--tick)))

(defun fatfingererr/follow-tail--buffers ()
  "The live buffers with `fatfingererr/follow-tail-mode' on."
  (seq-filter (lambda (buffer) (buffer-local-value 'fatfingererr/follow-tail-mode buffer))
              (buffer-list)))

(defun fatfingererr/follow-tail--show-end (window)
  "Move WINDOW's point to its buffer's end and keep that end in view."
  (let ((end (with-current-buffer (window-buffer window) (point-max))))
    (unless (= (window-point window) end) (set-window-point window end))
    (unless (pos-visible-in-window-p end window)
      (with-selected-window window (recenter -1)))))

(defun fatfingererr/follow-tail--tick (&rest _)
  "Bring every followed buffer's point, and every window showing it, to its
end: a buffer switched to then opens on its last line."
  (dolist (buffer (fatfingererr/follow-tail--buffers))
    (with-current-buffer buffer (goto-char (point-max)))
    (dolist (window (get-buffer-window-list buffer nil t))
      (fatfingererr/follow-tail--show-end window))))

;; A window switched to a followed buffer shows its end at once, not at the
;; next tick.
(add-hook 'window-buffer-change-functions #'fatfingererr/follow-tail--tick)

(defun fatfingererr/follow-tail--sync-timer ()
  "Run the timer while a buffer is followed, and stop it when none is."
  (cond ((and (fatfingererr/follow-tail--buffers) (not fatfingererr/follow-tail--timer))
         (setq fatfingererr/follow-tail--timer
               (run-at-time 0 fatfingererr/follow-tail-interval #'fatfingererr/follow-tail--tick)))
        ((and (not (fatfingererr/follow-tail--buffers)) fatfingererr/follow-tail--timer)
         (cancel-timer fatfingererr/follow-tail--timer)
         (setq fatfingererr/follow-tail--timer nil))))

(defun fatfingererr/follow-tail-on ()
  "Keep this buffer's windows at its end as text arrives."
  (interactive)
  (fatfingererr/follow-tail-mode 1)
  (message "Following the end of %s" (buffer-name)))

(defun fatfingererr/follow-tail-off ()
  "Stop keeping this buffer's windows at its end."
  (interactive)
  (fatfingererr/follow-tail-mode -1)
  (message "Stopped following %s" (buffer-name)))

;;; follow-tail.el ends here
