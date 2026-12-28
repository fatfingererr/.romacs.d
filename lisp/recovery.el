;;; recovery.el --- Crash checkpoint instructions -*- lexical-binding: t; -*-

(defun fatfingererr/checkpoint-record-instructions (record)
  "Describe the next step for a checkpoint recovery RECORD."
  (let* ((name (plist-get record :buffer))
         (destination (plist-get record :into))
         (buffer (and destination (get-buffer destination)))
         (file (and buffer (buffer-file-name buffer))))
    (cond
     ((plist-get record :lost)
      (format "%s：未能還原。用 M-x romacs-checkpoint-report 查看結果。" name))
     ((eq (plist-get record :action) 'already-saved)
      (format "%s：內容已儲存，無需處理。" name))
     ((memq (plist-get record :action) '(conflict-beside beside))
      (format "%s → %s：先開啟原檔或原緩衝區，用 M-x ediff-buffers 比較。把要保留的修改合併到原緩衝區，確認後再儲存。"
              name destination))
     (file
      (format "%s：檢查復原的修改，確認要保留後按 C-x C-s。\n  %s"
              destination file))
     (destination
      (format "%s：檢查是否有要留的文字。有的話先複製到其他檔案，或用 C-x C-w 另存。"
              destination))
     (t
      (format "%s：用 M-x romacs-checkpoint-report 查看還原結果。" name)))))

(defun fatfingererr/checkpoint-summary (summary results)
  "Append buffer names and next steps to a checkpoint warning SUMMARY."
  (if (cdr summary)
      (let ((instructions
             (mapcan (lambda (result)
                       (mapcar #'fatfingererr/checkpoint-record-instructions
                               (plist-get result :records)))
                     results)))
        (cons (concat (car summary)
                      (when instructions
                        (concat "\n\n逐一處理復原的緩衝區\n- "
                                (mapconcat #'identity instructions "\n- ")))
                      "\n\n完整報告：M-x romacs-checkpoint-report")
              (cdr summary)))
    summary))

(with-eval-after-load 'romacs-checkpoint
  (when (fboundp 'romacs-checkpoint--summary)
    ;; The original summary receives RESULTS, so pass both it and its return
    ;; value to the formatter.
    (advice-add 'romacs-checkpoint--summary :around
                #'fatfingererr/checkpoint-summary-with-instructions)))

(defun fatfingererr/checkpoint-summary-with-instructions (original results)
  "Call ORIGINAL on RESULTS and add recovery instructions."
  (fatfingererr/checkpoint-summary (funcall original results) results))

;;; recovery.el ends here
