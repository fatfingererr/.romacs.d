;;; system-monitor.el --- Windows resource dashboard -*- lexical-binding: t; -*-

(require 'json)

(defconst my/sysmon-buffer "*System Monitor*")
(defconst my/sysmon-script
  (expand-file-name "system-monitor.ps1" (file-name-directory load-file-name)))
(defvar my/sysmon-data nil)
(defvar my/sysmon-process nil)
(defvar my/sysmon-error nil)
(defvar-local my/sysmon-timer nil)

(defun my/sysmon-percent (used total)
  (when (> total 0) (* 100.0 (/ (float used) total))))

(defun my/sysmon-sentinel (process _event)
  (when (memq (process-status process) '(exit signal))
    (unwind-protect
        (condition-case err
            (with-current-buffer (process-buffer process)
              (unless (zerop (process-exit-status process))
                (error "Windows sampler exited with status %s" (process-exit-status process)))
              (goto-char (point-min))
              (let* ((data (json-parse-buffer :object-type 'alist :array-type 'list))
                     (memory (alist-get 'memory data)))
                (push (cons 'percent (my/sysmon-percent
                                     (alist-get 'used memory) (alist-get 'total memory)))
                      (alist-get 'memory data))
                (setq my/sysmon-data (cons (cons 'sampled-at (float-time)) data)
                      my/sysmon-error nil)))
          (error (setq my/sysmon-error (error-message-string err))))
      (when (buffer-live-p (process-buffer process))
        (kill-buffer (process-buffer process)))
      (my/sysmon-render))))

(defun my/sysmon-request ()
  (unless (process-live-p my/sysmon-process)
    (let ((program (executable-find "powershell.exe"))
          (default-directory temporary-file-directory))
      (unless program (user-error "Windows PowerShell is unavailable"))
      (let ((buffer (generate-new-buffer " *system monitor sample*")))
        (condition-case err
            (setq my/sysmon-process
                  (make-process :name "system-monitor" :buffer buffer :noquery t
                                :coding 'utf-8 :connection-type 'pipe
                                :command (list program "-NoProfile" "-NonInteractive"
                                               "-File" my/sysmon-script)
                                :sentinel #'my/sysmon-sentinel))
          (error (kill-buffer buffer) (signal (car err) (cdr err))))))))

(defun my/system-metrics (&optional metric)
  "Return Windows metrics as an alist, optionally for METRIC.
METRIC is cpu, memory, network or disks. Selected readings include sampled-at.
Memory and disk sizes are bytes, network rates and capacities are bytes/sec."
  (unless (memq metric '(nil cpu memory network disks))
    (user-error "Unknown system metric: %s" metric))
  (let ((stamp (alist-get 'sampled-at my/sysmon-data)))
    (when (or (null stamp) (> (- (float-time) stamp) 5))
      (my/sysmon-request)
      (let ((deadline (+ (float-time) 8)))
        (while (and (process-live-p my/sysmon-process)
                    (< (float-time) deadline))
          (accept-process-output my/sysmon-process 0.1))))
    (when my/sysmon-error
      (user-error "%s" my/sysmon-error))
    (let ((data (copy-tree my/sysmon-data)))
      (unless data (user-error "Windows metrics are still sampling"))
      (pcase metric
        ((or 'cpu 'memory) (cons (assq 'sampled-at data) (alist-get metric data)))
        ('nil data)
        (_ (list (assq 'sampled-at data) (assq metric data)))))))

(defun my/sysmon-row (label percent details)
  (let* ((width 22)
         (filled (round (* width (/ (min 100 (max 0 (or percent 0))) 100.0)))))
    (insert (format "%-10s [" label)
            (propertize (make-string filled ?#) 'face
                        (cond ((>= (or percent 0) 90) 'error)
                              ((>= (or percent 0) 70) 'warning)
                              (t 'success)))
            (make-string (- width filled) ?.) "] "
            (if percent (format "%6.1f%%" percent) "    n/a")
            "  " details "\n")))

(defun my/sysmon-capacity (used total)
  (let ((gib 1073741824.0))
    (format "%.1f / %.1f GiB (%.1f GiB)"
            (/ used gib) (/ total gib) (/ (- total used) gib))))

(defun my/sysmon-render ()
  (when-let ((buffer (get-buffer my/sysmon-buffer)))
    (with-current-buffer buffer
      (let* ((inhibit-read-only t)
             (data my/sysmon-data)
             (cpu (alist-get 'cpu data))
             (memory (alist-get 'memory data))
             (stamp (alist-get 'sampled-at data)))
        (erase-buffer)
        (insert (propertize "SYSTEM MONITOR" 'face 'bold)
                "   " (if stamp (format-time-string "%H:%M:%S" stamp) "Sampling…")
                "   g Refresh   q Hide\n\n")
        (when my/sysmon-error
          (insert (propertize my/sysmon-error 'face 'error) "\n\n"))
        (when stamp
          (let ((current (alist-get 'current_mhz cpu))
                (reference (alist-get 'reference_mhz cpu)))
            (my/sysmon-row
             "CPU" (alist-get 'percent cpu)
             (format "%s / %s GHz%s"
                     (if (numberp current) (format "%.1f" (/ current 1000.0)) "n/a")
                     (if (numberp reference) (format "%.1f" (/ reference 1000.0)) "n/a")
                     (if (and (numberp current) (numberp reference) (> reference 0))
                         (format " (%.1f%%)" (my/sysmon-percent current reference))
                       ""))))
          (my/sysmon-row
           "Memory" (alist-get 'percent memory)
           (my/sysmon-capacity
            (alist-get 'used memory) (alist-get 'total memory)))
          (insert "\n" (propertize "Network · fraction of reported link speed" 'face 'bold) "\n")
          (unless (alist-get 'network data) (insert "No link counters available\n"))
          (dolist (link (alist-get 'network data))
            (insert (alist-get 'name link) "\n")
            (dolist (direction '(rx tx))
              (let ((rate (alist-get direction link)))
                (my/sysmon-row
                 (upcase (symbol-name direction))
                 (my/sysmon-percent rate (alist-get 'capacity link))
                 (concat (file-size-human-readable rate 'iec) "/s")))))
          (insert "\n" (propertize "Disk · fixed volumes" 'face 'bold) "\n")
          (dolist (disk (alist-get 'disks data))
            (let ((used (alist-get 'used disk)) (total (alist-get 'total disk)))
              (my/sysmon-row
               (alist-get 'name disk) (my/sysmon-percent used total)
               (my/sysmon-capacity used total)))))
        (goto-char (point-min))))))

(defun my/sysmon-tick ()
  "Refresh the Windows resource sample while the System Monitor is visible."
  (when (get-buffer-window my/sysmon-buffer t)
    (condition-case err
        (my/sysmon-request)
      (error
       (setq my/sysmon-error (error-message-string err))
       (my/sysmon-render)))))

(define-derived-mode my/sysmon-mode special-mode "System Monitor"
  (setq-local truncate-lines t)
  (local-set-key (kbd "g") #'my/sysmon-tick)
  (setq my/sysmon-timer
        (run-with-timer 5 5 #'my/sysmon-tick))
  (add-hook 'kill-buffer-hook
            (lambda () (cancel-timer my/sysmon-timer)) nil t))

(defun my/system-monitor ()
  "Open the Windows resource dashboard."
  (interactive)
  (let ((buffer (get-buffer-create my/sysmon-buffer)))
    (with-current-buffer buffer
      (unless (derived-mode-p 'my/sysmon-mode)
        (my/sysmon-mode)))
    (display-buffer buffer '(display-buffer-at-bottom (window-height . 0.4)))
    (my/sysmon-render)
    (my/sysmon-tick)))

(when (eq system-type 'windows-nt)
  (add-hook 'emacs-startup-hook #'my/system-monitor t))
