;;; org-quickblog-preview.el --- Local preview for org-quickblog -*- lexical-binding: t; -*-

;;; Code:

(require 'cl-lib)
(require 'browse-url)
(require 'url-util)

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
(defvar org-quickblog--source-snapshot nil)

(defun org-quickblog--require-httpd ()
  "Load simple-httpd only when preview is requested."
  (unless (require 'simple-httpd nil t)
    (user-error "Preview requires simple-httpd; install it with M-x package-install RET simple-httpd")))

(defun org-quickblog--safe-clean-directory-p (directory)
  "Return non-nil if DIRECTORY does not overlap blog sources or home."
  (when (and (stringp directory) (file-directory-p directory)
             (not (file-symlink-p (directory-file-name directory))))
    (let* ((target (file-name-as-directory (file-truename directory)))
           (base (file-name-as-directory (file-truename org-quickblog-base-directory)))
           (home (file-name-as-directory (file-truename (expand-file-name "~")))))
      (and (not (string-prefix-p target home (memq system-type '(windows-nt ms-dos))))
           (not (equal target (file-name-directory (directory-file-name target))))
           ;; Never remove the blog root or any ancestor of it.
           (not (string-prefix-p target base (memq system-type '(windows-nt ms-dos))))
           (cl-every
            (lambda (name)
              (let ((source (file-name-as-directory
                             (file-truename (expand-file-name name base)))))
                (and (not (string-prefix-p source target (memq system-type '(windows-nt ms-dos))))
                     (not (string-prefix-p target source (memq system-type '(windows-nt ms-dos)))))))
            '("posts" "pages" "drafts" "templates" "css" "js" "images"))))))

(defun org-quickblog-clean ()
  "Delete generated files after validating the directory and confirming."
  (interactive)
  (let ((www-dir org-quickblog-publish-directory))
    (unless (org-quickblog--safe-clean-directory-p www-dir)
      (user-error "Refusing to clean an unsafe or missing publication directory: %s" www-dir))
    (when (yes-or-no-p (format "Delete all files in %s? " www-dir))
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
        org-quickblog--last-build-time (float-time)
        org-quickblog--source-snapshot (org-quickblog--source-snapshot))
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
        org-quickblog--preview-process nil
        org-quickblog--source-snapshot nil)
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
  "Return blog and theme source files, excluding published output."
  (let* ((output (file-name-as-directory
                  (expand-file-name org-quickblog-publish-directory)))
         (roots (delete-dups (delq nil (list org-quickblog-base-directory
                                            (org-quickblog--theme-directory)))))
         (windows (memq system-type '(windows-nt ms-dos))))
    (sort
     (delete-dups
      (cl-loop for root in roots when (file-directory-p root)
               append
               (cl-remove-if
                (lambda (file) (string-prefix-p output (expand-file-name file) windows))
                (directory-files-recursively
                 root "\\.\\(org\\|html\\|css\\|js\\|png\\|jpe?g\\|gif\\|svg\\|webp\\|pdf\\|ico\\|woff2?\\|ttf\\)\\'"
                 nil (lambda (dir)
                       (not (or (member (file-name-nondirectory (directory-file-name dir))
                                        '(".git" ".cache"))
                                (string-prefix-p output (file-name-as-directory
                                                        (expand-file-name dir)) windows))))))))
     #'string<)))

(defun org-quickblog--source-snapshot ()
  "Return file names and attributes to detect edits, additions and deletions."
  (mapcar (lambda (file)
            (let ((attrs (file-attributes file)))
              (list file (and attrs (file-attribute-modification-time attrs))
                    (and attrs (file-attribute-size attrs)))))
          (org-quickblog--source-files)))

(defun org-quickblog--files-changed-p ()
  "Return non-nil when source files differ from the last build."
  (not (equal org-quickblog--source-snapshot (org-quickblog--source-snapshot))))

(defun org-quickblog--check-and-rebuild ()
  "Rebuild preview when a source file changed."
  (let ((snapshot (org-quickblog--source-snapshot)))
    (unless (equal org-quickblog--source-snapshot snapshot)
      ;; Remember failed snapshots too, so the timer waits for another edit.
      (setq org-quickblog--source-snapshot snapshot)
      (condition-case err
          (progn
            (org-quickblog-publish)
            (setq org-quickblog--last-build-time (float-time))
            (message "Blog rebuilt due to source changes"))
        (error (message "Quickblog preview: %s" (error-message-string err)))))))

(defun org-quickblog-preview-post (post)
  "Publish and open POST, a plist returned by the UI."
  (interactive
   (list
    (let ((selected (get-text-property (point) 'org-quickblog-file)))
      (if selected
          (list :file selected)
        (let ((files (mapcar (lambda (item) (plist-get item :file))
                             (org-quickblog--posts))))
          (unless files (user-error "No posts available"))
          (list :file (completing-read "Preview post: " files nil t)))))))
  (let* ((file (plist-get post :file))
         (posts-dir (org-quickblog--posts-directory))
         (path (and file (expand-file-name file posts-dir))))
    (unless file (user-error "No post selected"))
    (unless (and (file-regular-p path) (file-in-directory-p path posts-dir))
      (user-error "Article introuvable : %s" path))
    (when (plist-get (org-quickblog--parse-post path) :draft)
      (user-error "Drafts are excluded from publication"))
    (org-quickblog-publish)
    (let* ((relative (concat (file-name-sans-extension
                              (file-relative-name path posts-dir)) ".html"))
           (output (expand-file-name relative
                                     (expand-file-name "posts" org-quickblog-publish-directory))))
      (unless (file-regular-p output)
        (user-error "Page générée introuvable : %s" output))
      (if (and (processp org-quickblog--preview-process)
               (process-live-p org-quickblog--preview-process))
          (browse-url
           (format "http://%s:%d/posts/%s" org-quickblog-preview-host
                   org-quickblog-preview-port
                   (mapconcat #'url-hexify-string (split-string relative "/") "/")))
        (browse-url-of-file output)))))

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
