;;; ui.el --- Fonts and moving between windows  -*- lexical-binding: t; -*-

;; Every window's text two `C-x C--' steps below the stock 14 points:
;; 140 / 1.2^2 (`text-scale-mode-step') is about 97, so 9.7 points.
(set-face-attribute 'default nil :height 97)

;; Move between windows with Meta and the arrow keys (M-<left> and so on).
;; Meta rather than Shift: Shift with the arrows selects text.
(windmove-default-keybindings 'meta)

;;; ui.el ends here
