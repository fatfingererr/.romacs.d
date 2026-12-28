;;; wakatime.el --- WakaTime: coding time from every file buffer  -*- lexical-binding: t; -*-

;; The API key is read by wakatime-cli from ~/.wakatime.cfg ([settings]
;; api_key = ...), shared with other editors and kept out of this repository;
;; leaving `wakatime-api-key' unset keeps the key off every command line.
;;
;; wakatime-cli is the one in ~/.wakatime/ (wakatime-cli-windows-amd64.exe),
;; found by wakatime-mode itself.  Its own download and update go through
;; url.el, which Romacs's Windows build cannot use yet: install or update the
;; cli outside Romacs (another editor's WakaTime plugin does).

(defun fatfingererr/wakatime-skip-update-check (callback)
  "Report no newer wakatime-cli, to CALLBACK, without asking GitHub."
  (funcall callback nil))

(use-package wakatime-mode
  :vc (:url "https://github.com/wakatime/wakatime-mode")
  :config
  ;; Without network connections the update check fails, and says so, at
  ;; every start.  Skip it until Romacs connects (its Windows build does not
  ;; offer IPv4 sockets yet); the check comes back by itself once it does.
  (unless (featurep 'make-network-process '(:family ipv4))
    (advice-add 'wakatime-fetch-latest-version :override #'fatfingererr/wakatime-skip-update-check))
  (global-wakatime-mode 1))

;;; wakatime.el ends here
