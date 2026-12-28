;;; window.el --- Splitting and selecting windows  -*- lexical-binding: t; -*-

(defun fatfingererr/select-numbered-window (number)
  "Select window NUMBER (starting at 1) in the current frame."
  (let* ((frame (selected-frame))
         (windows (window-list frame 'no-minibuffer (frame-first-window frame)))
         (window (nth (1- number) windows)))
    (if window
        (select-window window)
      (user-error "No window %d in this frame" number))))

(defun fatfingererr/split-window-below-and-focus ()
  "Split the selected window in two, one above the other, and select the new one."
  (interactive)
  (select-window (split-window-below)))

(defun fatfingererr/split-window-right-and-focus ()
  "Split the selected window in two, side by side, and select the new one."
  (interactive)
  (select-window (split-window-right)))

;;; window.el ends here
