;;; ui.el --- Fonts and moving between windows  -*- lexical-binding: t; -*-

;; Every window's text at 12 points, below the stock 14 (:height is in
;; tenths of a point).
(set-face-attribute 'default nil :height 120)

;; Romacs draws the cursor in its frame's `cursor-color', black when the
;; frame has none, and a frame made by C-x 5 2 has none: its cursor was black
;; on black.  Give every top-level frame the theme's cursor colour, when it is
;; made, when the theme changes, and now for frames already open.
(defun fatfingererr/give-frames-cursor-color (&rest _)
  "Set the `cursor-color' of every top-level frame to the cursor face's colour.
Child frames, such as floating prompts, keep the colour Romacs gives them."
  (let ((color (face-background 'cursor nil t)))
    (when (stringp color)
      (dolist (frame (frame-list))
        (unless (frame-parent frame)
          (set-frame-parameter frame 'cursor-color color))))))

(add-hook 'after-make-frame-functions #'fatfingererr/give-frames-cursor-color)
(add-hook 'enable-theme-functions #'fatfingererr/give-frames-cursor-color)
(fatfingererr/give-frames-cursor-color)

;; Move between windows with Meta and the arrow keys (M-<left> and so on).
;; Meta rather than Shift: Shift with the arrows selects text.
(windmove-default-keybindings 'meta)

;;; ui.el ends here
