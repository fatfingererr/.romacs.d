;;; follow-tail.el --- Follow a buffer's end, as `tail -f' does  -*- lexical-binding: t; -*-

;; A followed buffer keeps its windows at its end as text arrives.  A command
;; run in it (moving up to answer y/n, say) pauses that for
;; `fatfingererr/follow-tail-pause' seconds after the last one; commands in
;; other buffers, such as typing in an agent's composer, do not.  Switching a
;; window to a followed buffer always shows its end at once.

(defvar fatfingererr/follow-tail-interval 0.5
  "Seconds between checks that a followed buffer's windows show its end.")

(defvar fatfingererr/follow-tail-pause 5
  "Seconds after the last command run in a followed buffer before it follows again.")

(defvar fatfingererr/follow-tail--timer nil
  "The timer that keeps followed buffers at their end, while any is followed.")

(defvar-local fatfingererr/follow-tail--last-command 0
  "When a command last ran in this buffer, as `float-time'.")

(define-minor-mode fatfingererr/follow-tail-mode
  "Keep every window showing this buffer at its end as text arrives.
Point moves to the end and the last line stays at the window's bottom.  A
command run in this buffer pauses it for `fatfingererr/follow-tail-pause'
seconds after the last one."
  :lighter " Tail"
  (if fatfingererr/follow-tail-mode
      (add-hook 'post-command-hook #'fatfingererr/follow-tail--note-command nil t)
    (remove-hook 'post-command-hook #'fatfingererr/follow-tail--note-command t))
  (fatfingererr/follow-tail--sync-timer)
  (when fatfingererr/follow-tail-mode (fatfingererr/follow-tail--follow (current-buffer))))

(defun fatfingererr/follow-tail--note-command ()
  "Note that a command just ran in this buffer."
  (setq fatfingererr/follow-tail--last-command (float-time)))

(defun fatfingererr/follow-tail--buffers ()
  "The live buffers with `fatfingererr/follow-tail-mode' on."
  (seq-filter (lambda (buffer) (buffer-local-value 'fatfingererr/follow-tail-mode buffer))
              (buffer-list)))

(defun fatfingererr/follow-tail--paused-p (buffer)
  "Whether a command ran in BUFFER less than the pause ago."
  (< (- (float-time) (buffer-local-value 'fatfingererr/follow-tail--last-command buffer))
     fatfingererr/follow-tail-pause))

(defun fatfingererr/follow-tail--show-end (window)
  "Move WINDOW's point to its buffer's end and keep that end in view."
  (let ((end (with-current-buffer (window-buffer window) (point-max))))
    (unless (= (window-point window) end) (set-window-point window end))
    (unless (pos-visible-in-window-p end window)
      (with-selected-window window (recenter -1)))))

(defun fatfingererr/follow-tail--follow (buffer)
  "Bring BUFFER's point, and every window showing it, to its end."
  (with-current-buffer buffer (goto-char (point-max)))
  (dolist (window (get-buffer-window-list buffer nil t))
    (fatfingererr/follow-tail--show-end window)))

(defun fatfingererr/follow-tail--tick (&rest _)
  "Bring every followed buffer that is not paused to its end."
  (dolist (buffer (fatfingererr/follow-tail--buffers))
    (unless (fatfingererr/follow-tail--paused-p buffer)
      (fatfingererr/follow-tail--follow buffer))))

(defvar fatfingererr/follow-tail--shown (make-hash-table :test #'eq :weakness 'key)
  "The buffer each window showed when the hook last ran.  Kept here rather
than read from `window-old-buffer', which Romacs does not keep reliably.")

(defun fatfingererr/follow-tail--on-show (&optional frame)
  "Show the end of each followed buffer a window of FRAME was just switched
to, paused or not: a buffer switched to opens on its last line."
  (dolist (window (window-list (if (framep frame) frame (selected-frame)) 'no-minibuffer))
    (let ((buffer (window-buffer window)))
      (unless (eq buffer (gethash window fatfingererr/follow-tail--shown))
        (puthash window buffer fatfingererr/follow-tail--shown)
        (when (buffer-local-value 'fatfingererr/follow-tail-mode buffer)
          (fatfingererr/follow-tail--follow buffer))))))

;; An earlier version hooked the tick itself here; a reload replaces it.
(remove-hook 'window-buffer-change-functions #'fatfingererr/follow-tail--tick)
(add-hook 'window-buffer-change-functions #'fatfingererr/follow-tail--on-show)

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

;; Every agent chat follows from the start; M-m w f d turns one off.
(defun fatfingererr/follow-tail-agent-chat ()
  "Follow the end of this agent chat."
  (fatfingererr/follow-tail-mode 1))

(add-hook 'romacs-agent-log-mode-hook #'fatfingererr/follow-tail-agent-chat)

;; On a reload only agent chats are followed: turn it on in the open ones, and
;; off in any other buffer where it was turned on by hand.
(dolist (buffer (buffer-list))
  (with-current-buffer buffer
    (cond ((derived-mode-p 'romacs-agent-log-mode)
           (fatfingererr/follow-tail-agent-chat))
          (fatfingererr/follow-tail-mode
           (fatfingererr/follow-tail-mode -1)))))

;;; follow-tail.el ends here
