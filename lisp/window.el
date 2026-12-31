;;; window.el --- Splitting and selecting windows  -*- lexical-binding: t; -*-

(defvar my/layout-before nil
  "Frame, window configuration and displayed buffers before the current command.")

(defun my/layout-snapshot ()
  "Capture the selected frame, its window configuration and displayed buffers."
  (list (selected-frame) (current-window-configuration)
        (mapcar #'window-buffer (window-list nil 'no-minibuffer))))

(defun my/layout-pre ()
  "Capture the current frame's layout before a command outside the minibuffer."
  (unless (minibufferp)
    (setq my/layout-before (my/layout-snapshot))))

(defun my/layout-post ()
  "Save the previous layout if a command changes the frame's windows or buffers."
  (when (and my/layout-before
             (eq (car my/layout-before) (selected-frame))
             (not (minibufferp)))
    (let* ((now (my/layout-snapshot))
           (frame (car now)))
      (unless (and (equal (nth 2 now) (nth 2 my/layout-before))
                   (compare-window-configurations (nth 1 now)
                                                  (nth 1 my/layout-before)))
        (set-frame-parameter
         frame 'my/layout-back
         (seq-take (cons (nth 1 my/layout-before)
                         (frame-parameter frame 'my/layout-back)) 50))
        (set-frame-parameter frame 'my/layout-forward nil)))))

(defun my/layout-move (from to)
  "Restore a layout from frame parameter FROM and save the current layout in TO."
  (let* ((frame (selected-frame))
         (history (frame-parameter frame from))
         (current (current-window-configuration)))
    (unless history (user-error "No further frame layouts"))
    (set-window-configuration (car history))
    (set-frame-parameter frame from (cdr history))
    (set-frame-parameter frame to (cons current (frame-parameter frame to)))
    (setq my/layout-before nil)))

(when (bound-and-true-p tab-bar-history-mode)
  (tab-bar-history-mode -1))
(add-hook 'pre-command-hook #'my/layout-pre)
(add-hook 'post-command-hook #'my/layout-post)

(defun my/window-select (number &optional resize)
  "Select window NUMBER (starting at 1) and enter resizing when RESIZE is set."
  (let* ((frame (selected-frame))
         (windows (window-list frame 'no-minibuffer (frame-first-window frame)))
         (window (nth (1- number) windows)))
    (if window
        (progn
          (select-window window)
          (when resize (my/win-resize-repeat)))
      (user-error "No window %d in this frame" number))))

(defvar my/win-resize-exit nil
  "Function that exits the current window resizing map.")

(defun my/win-resize-repeat ()
  "Read repeated window size adjustments."
  (unless my/win-resize-exit
    (setq my/win-resize-exit
          (set-transient-map
           (define-keymap
             "[" #'my/window-widen
             "]" #'my/window-narrow
             "{" #'my/window-heighten
             "}" #'my/window-shorten
             "q" (lambda () (interactive) (funcall my/win-resize-exit)))
           t (lambda () (setq my/win-resize-exit nil))
           "Resize window: [ wider  ] narrower  { taller  } shorter  q exit"))))

(defun my/window-adjust (delta horizontal)
  "Resize the selected window by DELTA columns if HORIZONTAL, or lines otherwise."
  (let ((window (selected-window)))
    (if (not (zerop (window-resizable window delta horizontal)))
        (window-resize window delta horizontal)
      (message "Window cannot resize further in that direction")))
  (my/win-resize-repeat))

(defun my/window-narrow ()
  "Shrink the selected window horizontally."
  (interactive)
  (my/window-adjust -1 t))

(defun my/window-widen ()
  "Enlarge the selected window horizontally."
  (interactive)
  (my/window-adjust 1 t))

(defun my/window-shorten ()
  "Shrink the selected window vertically."
  (interactive)
  (my/window-adjust -1 nil))

(defun my/window-heighten ()
  "Enlarge the selected window vertically."
  (interactive)
  (my/window-adjust 1 nil))

(defun my/split-below-focus ()
  "Split the selected window in two, one above the other, and select the new one."
  (interactive)
  (select-window (split-window-below)))

(defun my/split-right-focus ()
  "Split the selected window in two, side by side, and select the new one."
  (interactive)
  (select-window (split-window-right)))

;;; window.el ends here
