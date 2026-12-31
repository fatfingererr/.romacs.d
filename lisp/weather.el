;;; weather.el --- Weather forecasts  -*- lexical-binding: t; -*-

(let ((sources (expand-file-name ".eask" my/config-directory)))
  (dolist (package '("wttrin" "xterm-color"))
    (let ((directory (expand-file-name package sources)))
      (when (file-directory-p directory)
        (add-to-list 'load-path directory)))))

(when (locate-library "wttrin")
  (autoload 'wttrin "wttrin" "Show the weather forecast." t))

(defun my/wttrin-curl (url callback)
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
    (advice-add 'wttrin--fetch-url :override #'my/wttrin-curl)))

(defun my/wttrin-display (display-weather &rest args)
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
  (advice-add 'wttrin--display-weather :around #'my/wttrin-display)
  (dolist (location '("Xindian District, New Taipei, Taiwan" "Taipei, Taiwan"))
    (add-to-list 'wttrin-default-locations location)))

(defvar-local my/weather-tw-fetch nil
  "Identify the latest forecast request for this buffer.")

(defconst my/weather-buffer "*Xindian and Taipei City Weather*"
  "Name of the buffer with both Taiwan forecasts.")

(defun my/weather-style ()
  "Display the forecast in fixed-width columns without wrapping."
  ;; Some monospace fonts still render the wttr.in arrows and dashes wider
  ;; than the box-drawing characters. DejaVu gives them the same advance.
  (let ((family "DejaVu Sans Mono"))
    (if (and (display-graphic-p) (member family (font-family-list)))
        (progn
          (buffer-face-set `(:family ,family))
          (text-scale-set -2))
      (text-scale-set -1)))
  (visual-line-mode -1)
  (setq-local truncate-lines t))

(defun my/weather-fit-han (forecast)
  "Give Han glyphs in FORECAST two table columns in the Windows weather font."
  ;; At the dashboard's DejaVu scale, the Windows Han fallback is narrower
  ;; than two Latin cells. Adjust only Han glyphs, keeping the ANSI colors.
  (when (and (eq system-type 'windows-nt)
             (equal buffer-face-mode-face '(:family "DejaVu Sans Mono")))
    (dotimes (i (length forecast))
      (when (eq (aref char-script-table (aref forecast i)) 'han)
        (add-face-text-property i (1+ i) '(:height 1.25) nil forecast))))
  forecast)

(defun my/weather-taiwan ()
  "Show today's weather for Xindian and Taipei City together."
  (interactive)
  (require 'wttrin)
  (let* ((buffer (get-buffer-create my/weather-buffer))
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
      (my/weather-style)
      (setq my/weather-tw-fetch request))
    (switch-to-buffer buffer)
    (funcall render)
    (let ((wttrin-display-options "1Fq&lang=zh-tw"))
      (cl-mapc
       (lambda (row location)
         (wttrin-fetch-raw-string
          location
          (lambda (raw &optional error-message)
            (when (and (buffer-live-p buffer)
                       (eq request (buffer-local-value
                                    'my/weather-tw-fetch buffer)))
              (setcdr row
                      (if (wttrin--validate-weather-data raw)
                          (with-current-buffer buffer
                            (require 'xterm-color)
                            (let ((xterm-color--state :char))
                              (let ((forecast (wttrin--process-weather-content raw)))
                                (if (string-match "^[ \t]*┌" forecast)
                                    (my/weather-fit-han (substring forecast (match-beginning 0)))
                                  "無法取得今日分時預報"))))
                        (or error-message "無法取得天氣資料")))
              (funcall render)))))
       rows '("Xindian District, New Taipei, Taiwan" "Taipei, Taiwan")))))

;; Restyle an existing forecast on reload without making another request.
(when-let* ((buffer (get-buffer my/weather-buffer)))
  (with-current-buffer buffer (my/weather-style)))
