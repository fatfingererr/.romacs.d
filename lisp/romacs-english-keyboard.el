;;; romacs-english-keyboard.el --- Use English for Windows shortcuts -*- lexical-binding: t; -*-

(defconst romacs-english-keyboard--script
  (expand-file-name "../romacs-english-on-modifier.ps1"
                    (file-name-directory (or load-file-name buffer-file-name))))

(defvar romacs-english-keyboard--directory nil)
(defvar romacs-english-keyboard--commands nil)
(defvar romacs-english-keyboard--depth nil)
(defvar romacs-english-keyboard--confirming nil)
(defvar romacs-english-keyboard--prefix nil)
(defvar romacs--key-read-functions)

(defun romacs-english-keyboard--marker ()
  (expand-file-name "prompt-active" romacs-english-keyboard--directory))

(defun romacs-english-keyboard--retain ()
  (when romacs-english-keyboard--directory
    ;; Windows can remove the temporary directory while the helper is alive.
    ;; A marker failure must never interrupt the command loop.
    (condition-case nil
        (let ((marker (romacs-english-keyboard--marker)))
          (unless (file-exists-p marker)
            (make-directory romacs-english-keyboard--directory t)
            (write-region "" nil marker nil 'silent)))
      (file-error nil))))

(defun romacs-english-keyboard--release ()
  (unless (or romacs-english-keyboard--depth romacs-english-keyboard--confirming
              romacs-english-keyboard--prefix)
    (let ((marker (romacs-english-keyboard--marker)))
      (when (file-exists-p marker)
        (condition-case nil
            (delete-file marker)
          (file-error nil))))))

(defun romacs-english-keyboard--enter ()
  (when (and (null romacs-english-keyboard--depth)
             (memq this-command romacs-english-keyboard--commands))
    (setq romacs-english-keyboard--depth (minibuffer-depth))
    (setq romacs-english-keyboard--prefix nil)
    (romacs-english-keyboard--retain)))

(defun romacs-english-keyboard--exit ()
  (when (eql (minibuffer-depth) romacs-english-keyboard--depth)
    (setq romacs-english-keyboard--depth nil)
    (romacs-english-keyboard--release)))

(defun romacs-english-keyboard--confirm (original &rest args)
  (unwind-protect
      (let ((romacs-english-keyboard--confirming t))
        (romacs-english-keyboard--retain)
        (apply original args))
    (romacs-english-keyboard--release)))

(defun romacs-english-keyboard--read-key (event)
  (when romacs--reading-command-keys
    (let* ((prefix (and (vectorp romacs-english-keyboard--prefix)
                        romacs-english-keyboard--prefix))
           (keys (vconcat prefix (vector event)))
           (binding (key-binding keys)))
      (cond
       ((keymapp binding)
        (setq romacs-english-keyboard--prefix keys)
        (unless prefix
          (romacs-english-keyboard--retain)))
       (prefix
        ;; Transfer the hold to the selected minibuffer when it opens.
        (setq romacs-english-keyboard--prefix
              (and (memq binding romacs-english-keyboard--commands) t))
        (romacs-english-keyboard--release))))))

(defun romacs-english-keyboard--finish-command ()
  (when romacs-english-keyboard--prefix
    (setq romacs-english-keyboard--prefix nil)
    (romacs-english-keyboard--release)))

(defun romacs-english-keyboard--cleanup ()
  (remove-hook 'minibuffer-setup-hook #'romacs-english-keyboard--enter)
  (remove-hook 'minibuffer-exit-hook #'romacs-english-keyboard--exit)
  (remove-hook 'romacs--key-read-functions #'romacs-english-keyboard--read-key)
  (remove-hook 'post-command-hook #'romacs-english-keyboard--finish-command)
  (remove-hook 'kill-emacs-hook #'romacs-english-keyboard--cleanup)
  (dolist (command '(y-or-n-p yes-or-no-p))
    (advice-remove command #'romacs-english-keyboard--confirm))
  (when romacs-english-keyboard--directory
    (setq romacs-english-keyboard--depth nil
          romacs-english-keyboard--prefix nil)
    (romacs-english-keyboard--release)
    (when (file-directory-p romacs-english-keyboard--directory)
      (condition-case nil
          (progn
            (delete-file (expand-file-name "composer-zhuyin"
                                           romacs-english-keyboard--directory))
            (delete-directory romacs-english-keyboard--directory))
        (file-error nil)))
    (setq romacs-english-keyboard--directory nil)))

;;;###autoload
(defun romacs-english-keyboard-start ()
  "Use US English for shortcuts in the current Windows Romacs process.
Retain English while reading prefix keys and in selected prompts."
  (interactive)
  (unless (eq system-type 'windows-nt)
    (user-error "This keyboard helper requires Windows"))
  (unless (process-live-p (get-process "romacs-english-keyboard"))
    (setq romacs-english-keyboard--directory
          (make-temp-file "romacs-english-keyboard-" t))
    (condition-case err
        (let ((process
               (make-process
                :name "romacs-english-keyboard"
                :buffer " *romacs-english-keyboard*"
                :command (list "powershell.exe" "-NoProfile" "-WindowStyle"
                               "Hidden" "-File" romacs-english-keyboard--script
                               "-RomacsProcessId" (number-to-string (emacs-pid))
                               "-MinibufferMarker" (romacs-english-keyboard--marker))
                :connection-type 'pipe
                :noquery t
                :sentinel (lambda (process _event)
                            (when (and (not (process-live-p process))
                                       (equal (process-get process 'marker-directory)
                                              romacs-english-keyboard--directory))
                              (romacs-english-keyboard--cleanup))))))
          (process-put process 'marker-directory romacs-english-keyboard--directory)
          (setq romacs-english-keyboard--commands
                (delq nil (mapcar #'key-binding
                                  (list (kbd "M-x") (kbd "M-:") (kbd "C-x b")))))
          (add-hook 'minibuffer-setup-hook #'romacs-english-keyboard--enter)
          (add-hook 'minibuffer-exit-hook #'romacs-english-keyboard--exit)
          (when (boundp 'romacs--key-read-functions)
            (add-hook 'romacs--key-read-functions #'romacs-english-keyboard--read-key)
            (add-hook 'post-command-hook #'romacs-english-keyboard--finish-command))
          (add-hook 'kill-emacs-hook #'romacs-english-keyboard--cleanup)
          (dolist (command '(y-or-n-p yes-or-no-p))
            (advice-add command :around #'romacs-english-keyboard--confirm))
          process)
      (error
       (romacs-english-keyboard--cleanup)
       (signal (car err) (cdr err))))))

(defun my/chat-zhuyin (_buffer)
  "Request Windows Zhuyin when the agent composer opens in BUFFER.
The keyboard helper skips the request while Ctrl or Alt is held."
  (when romacs-english-keyboard--directory
    (condition-case nil
        (write-region "" nil
                      (expand-file-name "composer-zhuyin"
                                        romacs-english-keyboard--directory)
                      nil 'silent)
      (file-error nil))))

(add-hook 'romacs-agent-composer-open-functions #'my/chat-zhuyin)

(provide 'romacs-english-keyboard)
;;; romacs-english-keyboard.el ends here
