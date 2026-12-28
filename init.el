;;; init.el --- Personal Romacs configuration  -*- lexical-binding: t; -*-

;; Romacs reads ~/.config/romacs/init.el, which loads this file: install.ps1
;; adds that line.  Each concern is a module in lisp/, as the Spacemacs layer
;; kept them; keys.el holds every personal key.
;;
;; lisp/ is loaded file by file and kept off the load-path: its names (org.el,
;; files.el, window.el) are GNU libraries' too, and on the load-path they would
;; shadow them, so (require 'org) would load the wrong file.

(defconst fatfingererr/modules
  '("defaults"     ; auto-save, file types, shells
    "ui"           ; font size, moving between windows
    "agents"       ; agent harness arguments and accounts
    "org"          ; Org editing, Babel, HTML export
    "editing"      ; timestamps, revision lines, alignment
    "emoticon"     ; emoticons by name and number
    "files"        ; finding files from home, opening Google
    "window"       ; splitting and selecting the new window
    "follow-tail"  ; keeping a buffer's windows at its end
    "jump"         ; C++ Class::name jumps
    "keys")        ; every personal key, last: it binds the commands above
  "The modules in lisp/, in the order they load.")

(let ((dir (expand-file-name "lisp" (file-name-directory (or load-file-name buffer-file-name)))))
  (dolist (module fatfingererr/modules)
    (load (expand-file-name (concat module ".el") dir) nil t t)))

;;; init.el ends here
