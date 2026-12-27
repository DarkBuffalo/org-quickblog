;;; org-quickblog-templates.el --- Layered blog templates -*- lexical-binding: t; -*-

;;; Code:
(require 'cl-lib)
(require 'subr-x)

(defvar org-quickblog--template-stack nil)

(defun org-quickblog--theme-directory ()
  "Return the selected external theme directory, if any."
  (when org-quickblog-theme
    (let* ((name (symbol-name org-quickblog-theme))
           (base (or (and org-quickblog-themes-directory
                          (expand-file-name org-quickblog-themes-directory
                                            org-quickblog-base-directory))
                     (expand-file-name "themes" org-quickblog-base-directory)))
           (directory (expand-file-name name base)))
      (unless (string-match-p "\\`[[:alnum:]_-]+\\'" name)
        (error "Invalid Quickblog theme name: %s" name))
      (when (or (not (memq org-quickblog-theme '(denden classic)))
                (file-directory-p directory))
        directory))))

(defun org-quickblog--builtin-denden-p ()
  "Return non-nil when using the bundled Denden stylesheet."
  (and (eq org-quickblog-theme 'denden) (not (org-quickblog--theme-directory))))

(defun org-quickblog--template-roots ()
  "Return template roots in override order."
  (let ((theme (org-quickblog--theme-directory)))
    (delq nil (list (expand-file-name "templates" org-quickblog-base-directory)
                    (and theme (expand-file-name "templates" theme))))))

(defun org-quickblog--resolve-template (name &optional noerror)
  "Find relative template NAME in the blog, then in its theme.
Return nil if missing and NOERROR is non-nil."
  (when (or (file-name-absolute-p name)
            (member ".." (split-string (subst-char-in-string ?\\ ?/ name) "/" t)))
    (error "Unsafe template path: %s" name))
  (or (cl-loop for root in (org-quickblog--template-roots)
               for file = (expand-file-name name root)
               when (file-regular-p file) return file)
      (unless noerror (error "Quickblog template not found: %s" name))))

(defun org-quickblog--include-template (form)
  "Load an org-thtml include from the layered template tree."
  (let* ((name (format "%s" (car form)))
         (current templated-html--current-template)
         (root (cl-find-if (lambda (dir) (file-in-directory-p current dir))
                           (org-quickblog--template-roots))))
    (unless (and root (not (file-name-absolute-p name)))
      (error "Invalid Quickblog include: %s" name))
    ;; Resolve relative to the including template before applying overrides.
    (let* ((absolute (expand-file-name name (file-name-directory current)))
           (relative (file-relative-name absolute root)))
      (org-quickblog--parse-template (org-quickblog--resolve-template relative)))))

(defun org-quickblog--parse-template (file)
  "Parse FILE while detecting recursive includes."
  (when (member file org-quickblog--template-stack)
    (error "Recursive Quickblog template include: %s" file))
  (let ((org-quickblog--template-stack (cons file org-quickblog--template-stack)))
    (templated-html--load-template file)))

(defun org-quickblog--load-template (name)
  "Parse NAME with org-thtml, resolving includes through the template layers."
  (cl-letf (((symbol-function 'templated-html--include)
             #'org-quickblog--include-template))
    (org-quickblog--parse-template (org-quickblog--resolve-template name))))

(defun org-quickblog--theme-has-file-p (file)
  "Return non-nil if the theme supplies the blog-relative FILE."
  (let ((theme (org-quickblog--theme-directory))
        (local org-quickblog-base-directory))
    (and theme
         (file-in-directory-p (file-name-directory file) local)
         (file-regular-p
          (expand-file-name (file-relative-name file local) theme)))))

(provide 'org-quickblog-templates)
;;; org-quickblog-templates.el ends here
