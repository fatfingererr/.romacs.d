;;; system-monitor.el --- Windows resource dashboard -*- lexical-binding: t; -*-

(require 'json)

(defconst fatfingererr/system-monitor-buffer "*System Monitor*")
(defconst fatfingererr/system-monitor-script
  (expand-file-name "system-monitor.ps1" (file-name-directory load-file-name)))
(defvar fatfingererr/system-monitor-data nil)
(defvar fatfingererr/system-monitor-process nil)
(defvar fatfingererr/system-monitor-error nil)
(defvar-local fatfingererr/system-monitor-timer nil)

(defun fatfingererr/system-monitor-percent (used total)
  (when (> total 0) (* 100.0 (/ (float used) total))))

(defun fatfingererr/system-monitor-sentinel (process _event)
  (when (memq (process-status process) '(exit signal))
    (unwind-protect
        (condition-case err
            (with-current-buffer (process-buffer process)
              (unless (zerop (process-exit-status process))
                (error "Windows sampler exited with status %s" (process-exit-status process)))
              (goto-char (point-min))
              (let* ((data (json-parse-buffer :object-type 'alist :array-type 'list))
                     (memory (alist-get 'memory data)))
                (push (cons 'percent (fatfingererr/system-monitor-percent
                                     (alist-get 'used memory) (alist-get 'total memory)))
                      (alist-get 'memory data))
                (setq fatfingererr/system-monitor-data (cons (cons 'sampled-at (float-time)) data)
                      fatfingererr/system-monitor-error nil)))
          (error (setq fatfingererr/system-monitor-error (error-message-string err))))
      (when (buffer-live-p (process-buffer process))
        (kill-buffer (process-buffer process)))
      (fatfingererr/system-monitor-render))))

(defun fatfingererr/system-monitor-request ()
  (unless (process-live-p fatfingererr/system-monitor-process)
    (let ((program (executable-find "powershell.exe"))
          (default-directory temporary-file-directory))
      (unless program (user-error "Windows PowerShell is unavailable"))
      (let ((buffer (generate-new-buffer " *system monitor sample*")))
        (condition-case err
            (setq fatfingererr/system-monitor-process
                  (make-process :name "system-monitor" :buffer buffer :noquery t
                                :coding 'utf-8 :connection-type 'pipe
                                :command (list program "-NoProfile" "-NonInteractive"
                                               "-File" fatfingererr/system-monitor-script)
                                :sentinel #'fatfingererr/system-monitor-sentinel))
          (error (kill-buffer buffer) (signal (car err) (cdr err))))))))

(defun fatfingererr/system-metrics (&optional metric)
  "Return Windows metrics as an alist, optionally for METRIC.
METRIC is cpu, memory, network or disks. Selected readings include sampled-at.
Memory and disk sizes are bytes, network rates and capacities are bytes/sec."
  (unless (memq metric '(nil cpu memory network disks))
    (user-error "Unknown system metric: %s" metric))
  (let ((stamp (alist-get 'sampled-at fatfingererr/system-monitor-data)))
    (when (or (null stamp) (> (- (float-time) stamp) 5))
      (fatfingererr/system-monitor-request)
      (let ((deadline (+ (float-time) 8)))
        (while (and (process-live-p fatfingererr/system-monitor-process)
                    (< (float-time) deadline))
          (accept-process-output fatfingererr/system-monitor-process 0.1))))
    (when fatfingererr/system-monitor-error
      (user-error "%s" fatfingererr/system-monitor-error))
    (let ((data (copy-tree fatfingererr/system-monitor-data)))
      (unless data (user-error "Windows metrics are still sampling"))
      (pcase metric
        ((or 'cpu 'memory) (cons (assq 'sampled-at data) (alist-get metric data)))
        ('nil data)
        (_ (list (assq 'sampled-at data) (assq metric data)))))))

(defun fatfingererr/system-monitor-row (label percent details)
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

(defun fatfingererr/system-monitor-capacity (used total)
  (let ((gib 1073741824.0))
    (format "%.1f / %.1f GiB (%.1f GiB)"
            (/ used gib) (/ total gib) (/ (- total used) gib))))

(defun fatfingererr/system-monitor-render ()
  (when-let ((buffer (get-buffer fatfingererr/system-monitor-buffer)))
    (with-current-buffer buffer
      (let* ((inhibit-read-only t)
             (data fatfingererr/system-monitor-data)
             (cpu (alist-get 'cpu data))
             (memory (alist-get 'memory data))
             (stamp (alist-get 'sampled-at data)))
        (erase-buffer)
        (insert (propertize "SYSTEM MONITOR" 'face 'bold)
                "   " (if stamp (format-time-string "%H:%M:%S" stamp) "Sampling…")
                "   g Refresh   q Hide\n\n")
        (when fatfingererr/system-monitor-error
          (insert (propertize fatfingererr/system-monitor-error 'face 'error) "\n\n"))
        (when stamp
          (let ((current (alist-get 'current_mhz cpu))
                (reference (alist-get 'reference_mhz cpu)))
            (fatfingererr/system-monitor-row
             "CPU" (alist-get 'percent cpu)
             (format "%s / %s GHz%s"
                     (if (numberp current) (format "%.1f" (/ current 1000.0)) "n/a")
                     (if (numberp reference) (format "%.1f" (/ reference 1000.0)) "n/a")
                     (if (and (numberp current) (numberp reference) (> reference 0))
                         (format " (%.1f%%)" (fatfingererr/system-monitor-percent current reference))
                       ""))))
          (fatfingererr/system-monitor-row
           "Memory" (alist-get 'percent memory)
           (fatfingererr/system-monitor-capacity
            (alist-get 'used memory) (alist-get 'total memory)))
          (insert "\n" (propertize "Network · fraction of reported link speed" 'face 'bold) "\n")
          (unless (alist-get 'network data) (insert "No link counters available\n"))
          (dolist (link (alist-get 'network data))
            (insert (alist-get 'name link) "\n")
            (dolist (direction '(rx tx))
              (let ((rate (alist-get direction link)))
                (fatfingererr/system-monitor-row
                 (upcase (symbol-name direction))
                 (fatfingererr/system-monitor-percent rate (alist-get 'capacity link))
                 (concat (file-size-human-readable rate 'iec) "/s")))))
          (insert "\n" (propertize "Disk · fixed volumes" 'face 'bold) "\n")
          (dolist (disk (alist-get 'disks data))
            (let ((used (alist-get 'used disk)) (total (alist-get 'total disk)))
              (fatfingererr/system-monitor-row
               (alist-get 'name disk) (fatfingererr/system-monitor-percent used total)
               (fatfingererr/system-monitor-capacity used total)))))
        (goto-char (point-min))))))

(defun fatfingererr/system-monitor-tick ()
  (when (get-buffer-window fatfingererr/system-monitor-buffer t)
    (condition-case err
        (fatfingererr/system-monitor-request)
      (error
       (setq fatfingererr/system-monitor-error (error-message-string err))
       (fatfingererr/system-monitor-render)))))

(define-derived-mode fatfingererr/system-monitor-mode special-mode "System Monitor"
  (setq-local truncate-lines t)
  (local-set-key (kbd "g") #'fatfingererr/system-monitor-tick)
  (setq fatfingererr/system-monitor-timer
        (run-with-timer 5 5 #'fatfingererr/system-monitor-tick))
  (add-hook 'kill-buffer-hook
            (lambda () (cancel-timer fatfingererr/system-monitor-timer)) nil t))

(defun fatfingererr/system-monitor ()
  "Open the Windows resource dashboard."
  (interactive)
  (let ((buffer (get-buffer-create fatfingererr/system-monitor-buffer)))
    (with-current-buffer buffer
      (unless (derived-mode-p 'fatfingererr/system-monitor-mode)
        (fatfingererr/system-monitor-mode)))
    (display-buffer buffer '(display-buffer-at-bottom (window-height . 0.4)))
    (fatfingererr/system-monitor-render)
    (fatfingererr/system-monitor-tick)))

(when (eq system-type 'windows-nt)
  (add-hook 'emacs-startup-hook #'fatfingererr/system-monitor t))
