;;; ui.el --- Fonts and moving between windows  -*- lexical-binding: t; -*-

;; Every window's text at 12 points, below the stock 14 (:height is in
;; tenths of a point).
(set-face-attribute 'default nil :height 120)

;; Move between windows with Meta and the arrow keys (M-<left> and so on).
;; Meta rather than Shift: Shift with the arrows selects text.
(windmove-default-keybindings 'meta)

;;; ui.el ends here
