;;; window.el --- Splitting windows  -*- lexical-binding: t; -*-

(defun fatfingererr/split-window-below-and-focus ()
  "Split the selected window in two, one above the other, and select the new one."
  (interactive)
  (select-window (split-window-below)))

(defun fatfingererr/split-window-right-and-focus ()
  "Split the selected window in two, side by side, and select the new one."
  (interactive)
  (select-window (split-window-right)))

;;; window.el ends here
