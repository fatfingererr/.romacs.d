;;; jump.el --- Source navigation  -*- lexical-binding: t; -*-

(require 'seq)

(defun fatfingererr/rebuild-config-tags ()
  "Recursively index source files in the Romacs repository with etags.
Include tracked and unignored new files, and write TAGS at the root."
  (interactive)
  (let* ((default-directory fatfingererr/config-directory)
         (etags (or (executable-find "etags")
                    (user-error "Cannot find etags on exec-path")))
         (files
          (with-temp-buffer
            (unless (eq 0 (call-process "git" nil t nil "ls-files" "-z"
                                        "--cached" "--others" "--exclude-standard"
                                        "--" "*.el" "*.c" "*.h" "*.cc" "*.cpp"
                                        "*.cxx" "*.hh" "*.hpp" "*.hxx" "*.py" "*.rs"))
              (user-error "Cannot list Romacs source files: %s" (buffer-string)))
            (seq-filter
             (lambda (file)
               (and (file-regular-p file) (not (file-symlink-p file))))
             (split-string (buffer-string) "\0" t))))
         (tags (expand-file-name "TAGS")))
    (unless files
      (user-error "No supported source files in %s" default-directory))
    (let ((output (make-temp-file (expand-file-name ".TAGS-"))))
      (unwind-protect
          (with-temp-buffer
            (insert (mapconcat (lambda (file) (concat "./" file)) files "\n") "\n")
            (let ((coding-system-for-write 'utf-8-unix))
              (unless (eq 0 (call-process-region (point-min) (point-max)
                                                etags t t nil "-o" output "-"))
                (user-error "etags failed: %s" (buffer-string))))
            (rename-file output tags t))
        (when (file-exists-p output)
          (delete-file output))))
    (message "Indexed %d files in %s" (length files) tags)
    tags))

;; For C++ sources that define members as `Class::name(...)'.

(defun fatfingererr/goto-define ()
  "On a `Class::name(' line, jump to the first place NAME occurs in the buffer."
  (interactive)
  (beginning-of-line)
  (search-forward "::")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-min))
    (search-forward name)
    (recenter-top-bottom)))

(defun fatfingererr/goto-function-line ()
  "Jump back to the previous `::' line, the definition point is in."
  (interactive)
  (search-backward "::"))

(defun fatfingererr/quick-goto-define ()
  "From inside a definition, jump to where its name is first used."
  (interactive)
  (fatfingererr/goto-function-line)
  (fatfingererr/goto-define))

(defun fatfingererr/goto-function ()
  "On a declaration `TYPE name(', jump to its last `::name' definition."
  (interactive)
  (back-to-indentation)
  (search-forward " ")
  (let ((name (buffer-substring-no-properties (point) (1- (search-forward "(")))))
    (goto-char (point-max))
    (search-backward (concat "::" name))
    (recenter-top-bottom)))

;;; jump.el ends here
