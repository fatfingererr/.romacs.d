;;; window.el --- Splitting and selecting windows  -*- lexical-binding: t; -*-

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
