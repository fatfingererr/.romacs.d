;;; startup-layout.el --- Personal startup windows -*- lexical-binding: t; -*-

(defvar romacs-agent-board-display)

(defun my/start-layout ()
  "Arrange the startup dashboards, scratch buffer and private memo.
Split the frame into two columns. Reserve the top quarter of the left
column for System Monitor and Limits, and split its remaining height
between scratch and the agent board. Split the right column equally
between the Taiwan forecast and memo.org, then focus the memo."
  (when (and (>= (frame-width) (* 4 window-min-width))
             (>= (window-total-height (frame-root-window)) (* 4 window-min-height)))
    (let ((original (current-window-configuration)))
      (condition-case err
          (progn
            (delete-other-windows)
            (let* ((monitor (selected-window))
                   (height (window-total-height monitor))
                   (weather (split-window monitor (/ (frame-width) 2) 'right))
                   (memo (split-window weather (/ height 2) 'below))
                   (scratch (split-window monitor (/ height 4) 'below))
                   (agents (split-window scratch (/ (window-total-height scratch) 2) 'below))
                   (limits (split-window monitor (/ (window-total-width monitor) 2) 'right))
                   (display-buffer-overriding-action '(display-buffer-same-window)))
              (set-window-buffer scratch (get-buffer-create "*scratch*"))
              (set-window-buffer memo (find-file-noselect my/memo-file))
              (with-selected-window monitor (my/system-monitor))
              (with-selected-window limits (romacs-agent-limits))
              (with-selected-window agents
                (let ((romacs-agent-board-display 'window))
                  (romacs-agents)))
              (with-selected-window weather
                (let ((buffer (get-buffer my/weather-buffer)))
                  (cond
                   (buffer (set-window-buffer weather buffer))
                   ((and (locate-library "wttrin") (locate-library "xterm-color"))
                    (my/weather-taiwan))
                   (t
                    (with-current-buffer (get-buffer-create my/weather-buffer)
                      (insert "天氣預報需要 wttrin 和 xterm-color。\n")
                      (special-mode)
                      (set-window-buffer weather (current-buffer)))))))
              (select-window memo)))
        (error
         (set-window-configuration original)
         (message "Could not arrange the startup windows: %s" (error-message-string err)))))))

(add-hook 'window-setup-hook #'my/start-layout t)

;;; startup-layout.el ends here
