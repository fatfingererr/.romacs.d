;;; window.el --- Splitting and selecting windows  -*- lexical-binding: t; -*-

(defun fatfingererr/select-numbered-window (number &optional resize)
  "Select window NUMBER (starting at 1) and enter resizing when RESIZE is set."
  (let* ((frame (selected-frame))
         (windows (window-list frame 'no-minibuffer (frame-first-window frame)))
         (window (nth (1- number) windows)))
    (if window
        (progn
          (select-window window)
          (when resize (fatfingererr/window-resize-repeat)))
      (user-error "No window %d in this frame" number))))

(defvar fatfingererr/window-resize-exit nil
  "Function that exits the current window resizing map.")

(defun fatfingererr/window-resize-repeat ()
  "Read repeated window size adjustments."
  (unless fatfingererr/window-resize-exit
    (setq fatfingererr/window-resize-exit
          (set-transient-map
           (define-keymap
             "[" #'fatfingererr/window-widen
             "]" #'fatfingererr/window-narrow
             "{" #'fatfingererr/window-heighten
             "}" #'fatfingererr/window-shorten
             "q" (lambda () (interactive) (funcall fatfingererr/window-resize-exit)))
           t (lambda () (setq fatfingererr/window-resize-exit nil))
           "Resize window: [ wider  ] narrower  { taller  } shorter  q exit"))))

(defun fatfingererr/window-adjust-size (delta horizontal)
  (let ((window (selected-window)))
    (if (not (zerop (window-resizable window delta horizontal)))
        (window-resize window delta horizontal)
      (message "Window cannot resize further in that direction")))
  (fatfingererr/window-resize-repeat))

(defun fatfingererr/window-narrow ()
  "Shrink the selected window horizontally."
  (interactive)
  (fatfingererr/window-adjust-size -1 t))

(defun fatfingererr/window-widen ()
  "Enlarge the selected window horizontally."
  (interactive)
  (fatfingererr/window-adjust-size 1 t))

(defun fatfingererr/window-shorten ()
  "Shrink the selected window vertically."
  (interactive)
  (fatfingererr/window-adjust-size -1 nil))

(defun fatfingererr/window-heighten ()
  "Enlarge the selected window vertically."
  (interactive)
  (fatfingererr/window-adjust-size 1 nil))

(defun fatfingererr/split-window-below-and-focus ()
  "Split the selected window in two, one above the other, and select the new one."
  (interactive)
  (select-window (split-window-below)))

(defun fatfingererr/split-window-right-and-focus ()
  "Split the selected window in two, side by side, and select the new one."
  (interactive)
  (select-window (split-window-right)))

;;; window.el ends here
