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
