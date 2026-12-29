;;; weather.el --- Weather forecasts  -*- lexical-binding: t; -*-

(let ((sources (expand-file-name ".eask" fatfingererr/config-directory)))
  (dolist (package '("wttrin" "xterm-color"))
    (let ((directory (expand-file-name package sources)))
      (when (file-directory-p directory)
        (add-to-list 'load-path directory)))))

(when (locate-library "wttrin")
  (autoload 'wttrin "wttrin" "Show the weather forecast." t))

(defun fatfingererr/wttrin-fetch-with-curl (url callback)
  "Fetch URL with curl and pass the weather response to CALLBACK."
  (let ((curl (or (executable-find "curl.exe") (executable-find "curl")))
        (coding-system-for-read 'utf-8))
    (with-temp-buffer
      (if (and curl
               (equal 0 (process-file
                         curl nil (current-buffer) nil
                         "--fail" "--silent" "--max-time" "15"
                         "--user-agent" "curl"
                         "--header" (concat (car wttrin-default-languages) ": "
                                            (cdr wttrin-default-languages))
                         "--url" url)))
          (funcall callback (buffer-string))
        (funcall callback nil
                 (wttrin--error-message 'wttrin-network-error
                                        "Could not fetch weather with curl"))))))

(unless (featurep 'make-network-process '(:family ipv4))
  (with-eval-after-load 'wttrin
    (advice-add 'wttrin--fetch-url :override #'fatfingererr/wttrin-fetch-with-curl)))

(defun fatfingererr/wttrin-display-in-place (display-weather &rest args)
  "Render a completed weather query without selecting its window."
  (let ((weather-buffer (get-buffer "*wttr.in*"))
        (switch-buffer (symbol-function 'switch-to-buffer)))
    (when weather-buffer
      (with-current-buffer weather-buffer
        (cl-letf (((symbol-function 'switch-to-buffer)
                   (lambda (buffer &rest options)
                     (if (eq buffer weather-buffer)
                         (set-buffer buffer)
                       (apply switch-buffer buffer options)))))
          (apply display-weather args))))))

(with-eval-after-load 'wttrin
  (require 'cl-lib)
  (advice-add 'wttrin--display-weather :around #'fatfingererr/wttrin-display-in-place)
  (dolist (location '("Xindian District, New Taipei, Taiwan" "Taipei, Taiwan"))
    (add-to-list 'wttrin-default-locations location)))

(defvar-local fatfingererr/weather-taiwan-request nil
  "Identify the latest forecast request for this buffer.")

(defun fatfingererr/weather-taiwan ()
  "Show today's weather for Xindian and Taipei City together."
  (interactive)
  (require 'wttrin)
  (let* ((buffer (get-buffer-create "*Xindian and Taipei City Weather*"))
         (request (cons nil nil))
         (rows (list (cons "Xindian" "查詢中…") (cons "Taipei City" "查詢中…")))
         (render (lambda ()
                   (when (buffer-live-p buffer)
                     (with-current-buffer buffer
                       (let ((inhibit-read-only t))
                         (erase-buffer)
                         (dolist (row rows)
                           (insert (propertize (car row) 'face 'bold)
                                   "\n" (cdr row) "\n\n"))
                         (goto-char (point-min))))))))
    (with-current-buffer buffer
      (special-mode)
      (text-scale-set -1)
      (setq fatfingererr/weather-taiwan-request request))
    (switch-to-buffer buffer)
    (funcall render)
    (let ((wttrin-display-options "1Fq"))
      (cl-mapc
       (lambda (row location)
         (wttrin-fetch-raw-string
          location
          (lambda (raw &optional error-message)
            (when (and (buffer-live-p buffer)
                       (eq request (buffer-local-value
                                    'fatfingererr/weather-taiwan-request buffer)))
              (setcdr row
                      (if (wttrin--validate-weather-data raw)
                          (with-current-buffer buffer
                            (require 'xterm-color)
                            (let ((xterm-color--state :char))
                              (let ((forecast (wttrin--process-weather-content raw)))
                                (if (string-match "^[ \t]*┌" forecast)
                                    (substring forecast (match-beginning 0))
                                  "無法取得今日分時預報"))))
                        (or error-message "無法取得天氣資料")))
              (funcall render)))))
       rows '("Xindian District, New Taipei, Taiwan" "Taipei, Taiwan")))))

(when (locate-library "wttrin")
  (add-hook 'emacs-startup-hook #'fatfingererr/weather-taiwan t))
