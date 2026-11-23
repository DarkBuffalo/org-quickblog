;;; org-quickblog-preview.el --- Local preview for org-quickblog -*- lexical-binding: t; -*-

;;; Code:

(defcustom org-quickblog-preview-port 8080
  "Port used by the local preview server."
  :type 'integer
  :group 'org-quickblog)

(defcustom org-quickblog-preview-host "localhost"
  "Host used by the local preview server."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-preview-refresh-delay 2
  "Seconds between source file checks while preview is running."
  :type 'integer
  :group 'org-quickblog)

(defcustom org-quickblog-preview-watch-files t
  "Whether preview rebuilds the site after source changes."
  :type 'boolean
  :group 'org-quickblog)

(defvar org-quickblog--preview-process nil)
(defvar org-quickblog--preview-timer nil)
(defvar org-quickblog--last-build-time nil)

(defun org-quickblog--require-httpd ()
  "Load simple-httpd only when preview is requested."
  (unless (require 'simple-httpd nil t)
    (user-error "Preview requires simple-httpd; install it with M-x package-install RET simple-httpd")))

(defun org-quickblog-clean ()
  "Delete generated files after explicit confirmation."
  (interactive)
  (let ((www-dir org-quickblog-publish-directory))
    (when (and (file-directory-p www-dir)
               (yes-or-no-p (format "Delete all files in %s? " www-dir)))
      (delete-directory www-dir t)
      (make-directory www-dir t)
      (message "Cleaned %s" www-dir))))

(defun org-quickblog-preview-server ()
  "Build the site and start a local simple-httpd server."
  (interactive)
  (org-quickblog--require-httpd)
  (org-quickblog-publish)
  (setq httpd-root org-quickblog-publish-directory
        httpd-port org-quickblog-preview-port
        httpd-host org-quickblog-preview-host)
  (when (and (boundp 'httpd-process) (process-live-p httpd-process))
    (httpd-stop))
  (httpd-start)
  (setq org-quickblog--preview-process (and (boundp 'httpd-process) httpd-process)
        org-quickblog--last-build-time (float-time))
  (when org-quickblog-preview-watch-files
    (org-quickblog--start-file-watcher))
  (let ((url (format "http://%s:%d/" org-quickblog-preview-host org-quickblog-preview-port)))
    (browse-url url)
    (message "Preview server started at %s" url)))

(defun org-quickblog-preview-stop ()
  "Stop the local preview server and source watcher."
  (interactive)
  (when (and (featurep 'simple-httpd) (boundp 'httpd-process)
             (process-live-p httpd-process))
    (httpd-stop))
  (when (timerp org-quickblog--preview-timer)
    (cancel-timer org-quickblog--preview-timer))
  (setq org-quickblog--preview-timer nil
        org-quickblog--preview-process nil)
  (message "Preview server stopped"))

(defun org-quickblog--start-file-watcher ()
  "Start the periodic preview source watcher."
  (when (timerp org-quickblog--preview-timer)
    (cancel-timer org-quickblog--preview-timer))
  (setq org-quickblog--preview-timer
        (run-with-timer org-quickblog-preview-refresh-delay
                        org-quickblog-preview-refresh-delay
                        #'org-quickblog--check-and-rebuild)))

(defun org-quickblog--source-files ()
  "Return all Org and template source files for the current blog."
  (append (directory-files-recursively org-quickblog-base-directory "\\.org\\'")
          (directory-files-recursively
           (expand-file-name "templates" org-quickblog-base-directory) "\\.html\\'")))

(defun org-quickblog--files-changed-p ()
  "Return non-nil when a source was changed after the last build."
  (cl-some (lambda (file)
             (> (float-time (file-attribute-modification-time (file-attributes file)))
                (or org-quickblog--last-build-time 0)))
           (org-quickblog--source-files)))

(defun org-quickblog--check-and-rebuild ()
  "Rebuild preview when a source file changed."
  (when (org-quickblog--files-changed-p)
    (org-quickblog-publish)
    (setq org-quickblog--last-build-time (float-time))
    (message "Blog rebuilt due to source changes")))

(defun org-quickblog-preview-post (post)
  "Publish and open POST, a plist returned by the UI."
  (interactive (list (car (org-quickblog--posts))))
  (let ((file (plist-get post :file)))
    (unless file (user-error "No post selected"))
    (org-quickblog-publish)
    (browse-url-of-file
     (expand-file-name (concat (file-name-base file) ".html")
                       (expand-file-name "posts" org-quickblog-publish-directory)))))

(defun org-quickblog-preview-current-post ()
  "Publish and open the current post in the browser."
  (interactive)
  (unless (org-quickblog--in-blog-post-p)
    (user-error "Not in a blog post"))
  (save-buffer)
  (org-quickblog-publish)
  (browse-url-of-file
   (expand-file-name (concat (file-name-base (buffer-file-name)) ".html")
                     (expand-file-name "posts" org-quickblog-publish-directory))))

(defun org-quickblog-preview-browse-index ()
  "Open the preview index in a browser."
  (interactive)
  (browse-url (format "http://%s:%d/" org-quickblog-preview-host org-quickblog-preview-port)))

(defun org-quickblog-preview-browse-current ()
  "Open the current post through the local preview server."
  (interactive)
  (unless (org-quickblog--in-blog-post-p)
    (user-error "Not in a blog post"))
  (browse-url (format "http://%s:%d/posts/%s.html"
                      org-quickblog-preview-host org-quickblog-preview-port
                      (file-name-base (buffer-file-name)))))

(provide 'org-quickblog-preview)
;;; org-quickblog-preview.el ends here
