;;; follow-tail.el --- Follow a buffer's end, as `tail -f' does  -*- lexical-binding: t; -*-

;; A followed buffer keeps its windows at its end as text arrives.  A command
;; run in it (moving up to answer y/n, say) pauses that for
;; `my/follow-tail-pause' seconds after the last one; commands in
;; other buffers, such as typing in an agent's composer, do not.  Switching a
;; window to a followed buffer always shows its end at once.

(defvar my/tail-interval 0.5
  "Seconds between checks that a followed buffer's windows show its end.")

(defvar my/follow-tail-pause 5
  "Seconds after the last command run in a followed buffer before it follows again.")

(defvar my/tail--timer nil
  "The timer that keeps followed buffers at their end, while any is followed.")

(defvar-local my/tail--last-cmd 0
  "When a command last ran in this buffer, as `float-time'.")

(define-minor-mode my/follow-tail-mode
  "Keep every window showing this buffer at its end as text arrives.
Point moves to the end and the last line stays at the window's bottom.  A
command run in this buffer pauses it for `my/follow-tail-pause'
seconds after the last one."
  :lighter " Tail"
  (if my/follow-tail-mode
      (add-hook 'post-command-hook #'my/tail--note-cmd nil t)
    (remove-hook 'post-command-hook #'my/tail--note-cmd t))
  (my/tail--sync-timer)
  (when my/follow-tail-mode (my/tail--follow (current-buffer))))

(defun my/tail--note-cmd ()
  "Note that a command just ran in this buffer."
  (setq my/tail--last-cmd (float-time)))

(defun my/tail--buffers ()
  "The live buffers with `my/follow-tail-mode' on."
  (seq-filter (lambda (buffer) (buffer-local-value 'my/follow-tail-mode buffer))
              (buffer-list)))

(defun my/tail--paused-p (buffer)
  "Whether a command ran in BUFFER less than the pause ago."
  (< (- (float-time) (buffer-local-value 'my/tail--last-cmd buffer))
     my/follow-tail-pause))

(defun my/tail--jump (&optional preserve-mark)
  "Run the M-< and M-> scrolling sequence, optionally keeping the mark."
  ;; A plain universal prefix suppresses mark pushes without moving by tenths.
  (let ((current-prefix-arg (and preserve-mark '(4)))
        (displayed (eq (current-buffer) (window-buffer))))
    (call-interactively #'beginning-of-buffer)
    ;; Apply the first jump's scroll before the second command checks visibility.
    (when displayed
      (set-window-start (selected-window) (point)))
    (call-interactively #'end-of-buffer)
    (when (and displayed (> (window-start) (point-min)))
      (recenter -1))))

(defun my/tail--show-end (window)
  "Follow WINDOW's buffer unless it already fits or its point is at the bottom."
  (let* ((buffer (window-buffer window))
         (end (with-current-buffer buffer (point-max)))
         (visible (pos-visible-in-window-p end window t)))
    (if (and visible (not (cddr visible))
             (or (= (window-start window) (with-current-buffer buffer (point-min)))
                 (and (= (window-point window) end)
                      ;; Allow for the final row and a partially filled row.
                      (<= (- (nth 3 (window-inside-pixel-edges window))
                             (nth 1 (window-pixel-edges window))
                             (cadr visible))
                          (* 2 (frame-char-height (window-frame window)))))))
        (unless (= (window-point window) end) (set-window-point window end))
      (with-selected-window window (my/tail--jump t)))))

(defun my/tail--follow (buffer)
  "Bring BUFFER's point, and every window showing it, to its end."
  (dolist (window (get-buffer-window-list buffer nil t))
    (my/tail--show-end window))
  (with-current-buffer buffer (goto-char (point-max))))

(defun my/tail--tick (&rest _)
  "Bring every followed buffer that is not paused to its end."
  (dolist (buffer (my/tail--buffers))
    (unless (my/tail--paused-p buffer)
      (my/tail--follow buffer))))

(defvar my/tail--shown (make-hash-table :test #'eq :weakness 'key)
  "The buffer each window showed when the hook last ran.  Kept here rather
than read from `window-old-buffer', which Romacs does not keep reliably.")

(defun my/tail--on-show (&optional frame)
  "Show the end of each followed buffer a window of FRAME was just switched
to, paused or not: a buffer switched to opens on its last line."
  (dolist (window (window-list (if (framep frame) frame (selected-frame)) 'no-minibuffer))
    (let ((buffer (window-buffer window)))
      (unless (eq buffer (gethash window my/tail--shown))
        (puthash window buffer my/tail--shown)
        (when (buffer-local-value 'my/follow-tail-mode buffer)
          (my/tail--follow buffer))))))

;; An earlier version hooked the tick itself here; a reload replaces it.
(remove-hook 'window-buffer-change-functions #'my/tail--tick)
(add-hook 'window-buffer-change-functions #'my/tail--on-show)

(defun my/tail--sync-timer ()
  "Run the timer while a buffer is followed, and stop it when none is."
  (cond ((and (my/tail--buffers) (not my/tail--timer))
         (setq my/tail--timer
               (run-at-time 0 my/tail-interval #'my/tail--tick)))
        ((and (not (my/tail--buffers)) my/tail--timer)
         (cancel-timer my/tail--timer)
         (setq my/tail--timer nil))))

(defun my/follow-tail-on ()
  "Scroll from the beginning to the end, then follow new text.
Use the same scrolling behavior as M-< followed by M-> so the window
shows the preceding text when following starts."
  (interactive)
  (my/tail--jump)
  (my/follow-tail-mode 1)
  (message "Following the end of %s" (buffer-name)))

(defun my/follow-tail-off ()
  "Stop keeping this buffer's windows at its end."
  (interactive)
  (my/follow-tail-mode -1)
  (message "Stopped following %s" (buffer-name)))

;; Every agent chat follows from the start; M-m w f d turns one off.
(defun my/tail-agent-chat ()
  "Follow the end of this agent chat."
  (my/follow-tail-mode 1))

(add-hook 'romacs-agent-log-mode-hook #'my/tail-agent-chat)

;; On a reload only agent chats are followed: turn it on in the open ones, and
;; off in any other buffer where it was turned on by hand.
(dolist (buffer (buffer-list))
  (with-current-buffer buffer
    (cond ((derived-mode-p 'romacs-agent-log-mode)
           (my/tail-agent-chat))
          (my/follow-tail-mode
           (my/follow-tail-mode -1)))))

;;; follow-tail.el ends here
