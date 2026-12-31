;;; emoticon.el --- Insert favourite emoticons  -*- lexical-binding: t; -*-

(defconst my/emoticons
  '((happy    . "ヽ(∀ﾟ )人(ﾟ∀ﾟ)人( ﾟ∀)人(∀ﾟ )人(ﾟ∀ﾟ)人( ﾟ∀)ﾉ")
    (nothing  . "_(:3 」∠ )_")
    (cry      . "。･ﾟ･(つд`ﾟ)･ﾟ･")
    (haha     . "(ﾟ∀。)")
    (shock    . "Σ(*ﾟдﾟﾉ)ﾉ")
    (fuck     . "(╯‵□′)╯︵┴─┴")
    (hehehe   . " (΄◞ิ౪◟ิ‵)")
    (smoke    . "( ￣ 3￣)y▂ξ")
    (hit      . "#ﾟÅﾟ）⊂彡☆))ﾟДﾟ)･∵")
    (helpless . "╮(╯_╰)╭"))
  "Emoticons by name, in the order their keys number them (1 to 9, then 0).")

(defun my/insert-emoticon (name)
  "Insert the emoticon NAME, read with completion."
  (interactive (list (intern (completing-read "Emoticon: " (mapcar (lambda (e) (symbol-name (car e)))
                                                                   my/emoticons)
                                              nil t))))
  (insert (alist-get name my/emoticons)))

;; One command per emoticon, for the numbered keys: my/emoticon-happy...
(dolist (entry my/emoticons)
  (let ((name (car entry)))
    (defalias (intern (format "my/emoticon-%s" name))
      (lambda () (interactive) (my/insert-emoticon name))
      (format "Insert the %s emoticon." name))))

;;; emoticon.el ends here
