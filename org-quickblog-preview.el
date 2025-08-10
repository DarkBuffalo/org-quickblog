;;; org-quickblog-preview.el --- Preview functionality for org-quickblog -*- lexical-binding: t; -*-

;; Copyright (C) 2021-2025 DarkBuffalo

;; Author: DarkBuffalo <darkbuffalo@gnu.re>
;; Keywords: comm, news

;;; Commentary:
;; Local preview server functionality for org-quickblog

;;; Code:

(require 'org-quickblog)
(require 'simple-httpd)

;;;; Preview Configuration

(defcustom org-quickblog-preview-port 8080
  "Port for preview server."
  :type 'integer
  :group 'org-quickblog)

(defcustom org-quickblog-preview-host "localhost"
  "Host for preview server."
  :group 'org-quickblog
  :type 'string)

(defcustom org-quickblog-preview-refresh-delay 2
  "Delay in seconds before refreshing preview after changes."
  :group 'org-quickblog
  :type 'integer)

(defcustom org-quickblog-preview-watch-files t
  "Whether to watch files for changes during preview."
  :group 'org-quickblog
  :type 'boolean)

;;;; Variables

(defvar org-quickblog--preview-timer nil
  "Timer for auto-refresh.")

(defvar org-quickblog--preview-process nil
  "Simple-httpd process.")



;;;; Build and Deploy Functions

(defun org-quickblog-clean ()
  "Clean the www directory."
  (interactive)
  (org-quickblog-with-env
    (let ((www-dir (expand-file-name "www" org-quickblog-basedir)))
      (when (file-directory-p www-dir)
        (when (yes-or-no-p (format "Delete all files in %s? " www-dir))
          (delete-directory www-dir t)
          (make-directory www-dir t)
          (message "Cleaned www directory"))))))

;; (defun org-quickblog-build ()
;;   "Build the blog (generate HTML files)."
;;   (interactive)
;;   (org-quickblog-setup-publish-project)
;;   (org-quickblog-with-env
;;     (let ((project-name (concat "org-quickblog-"
;;                                 (file-name-nondirectory
;;                                  (directory-file-name org-quickblog-basedir))))
;;           (www-dir (expand-file-name "www" org-quickblog-basedir)))

;;       ;; Ensure www directory exists
;;       (unless (file-directory-p www-dir)
;;         (make-directory www-dir t))

;;       ;; Clear template cache to ensure fresh templates
;;       (clrhash org-quickblog--templates-cache)

;;       ;; Generate index and tags pages FIRST
;;       (org-quickblog-generate-index)
;;       (org-quickblog-generate-tags)

;;       ;; Force republish all files
;;       (org-publish-project project-name t)

;;       ;; Check if the archive.org was generated in www
;;       (let ((archive-in-www (expand-file-name org-quickblog-sitemap-filename www-dir)))
;;         (when (file-exists-p archive-in-www)
;;           ;; Publish the archive file separately
;;           (org-publish-file archive-in-www
;;                             (assoc (concat project-name "-archive")
;;                                    org-publish-project-alist))))

;;       ;; Check if any HTML files were generated
;;       (let ((html-files (directory-files www-dir nil "\\.html$")))
;;         (if html-files
;;             (message "Blog built successfully! Generated %d HTML files" (length html-files))
;;           (message "Warning: No HTML files generated. Check your posts directory."))))))

;;;; Preview Functions

;;;###autoload
(defun org-quickblog-preview-server ()
  "Start local preview server."
  (interactive)
  (unless (featurep 'simple-httpd)
    (user-error "simple-httpd is not installed. Please install it first"))

  ;; Load simple-httpd
  (org-quickblog-initialize)  ;; Ensure initialization
  (org-quickblog-with-env
    ;; Build the blog first
    ;;(require 'org-quickblog-publish)  ;; Need this for build
    (org-quickblog-build)

    ;; Start the server
    (let ((www-dir (expand-file-name "www" org-quickblog-basedir)))
      (unless (file-directory-p www-dir)
        (make-directory www-dir t))

      ;; Check if index.html exists
      (unless (file-exists-p (expand-file-name "index.html" www-dir))
        (message "Warning: index.html not found in %s" www-dir)
        (message "Creating a simple index.html...")
        (with-temp-file (expand-file-name "index.html" www-dir)
          (insert "<html><body><h1>Welcome to org-quickblog</h1>
<p>No posts found. Create your first post!</p></body></html>")))

      ;; Set httpd-root BEFORE setting other variables
      (setq httpd-root www-dir)
      (setq httpd-port org-quickblog-preview-port)
      (setq httpd-host org-quickblog-preview-host)

      ;; Stop existing server if running
      (when (and (boundp 'httpd-process)
                 httpd-process
                 (process-live-p httpd-process))
        (httpd-stop))

      ;; Start the server
      (httpd-start)
      (setq org-quickblog--preview-process (and (boundp 'httpd-process) httpd-process))

      ;; Start file watcher if enabled
      (when org-quickblog-preview-watch-files
        (org-quickblog--start-file-watcher))

      ;; Open in browser
      (let ((url (format "http://%s:%d/"
                         org-quickblog-preview-host
                         org-quickblog-preview-port)))
        (browse-url url)
        (message "Preview server started at %s (serving from %s)" url www-dir)))))

(defun org-quickblog-preview-stop ()
  "Stop preview server."
  (interactive)
  (when (and (featurep 'simple-httpd)
             (boundp 'httpd-process)
             httpd-process
             (process-live-p httpd-process))
    (httpd-stop))
  (when org-quickblog--preview-timer
    (cancel-timer org-quickblog--preview-timer)
    (setq org-quickblog--preview-timer nil))
  (message "Preview server stopped"))

(defun org-quickblog--start-file-watcher ()
  "Start watching for file changes."
  (when org-quickblog--preview-timer
    (cancel-timer org-quickblog--preview-timer))
  (setq org-quickblog--preview-timer
        (run-with-timer org-quickblog-preview-refresh-delay
                        org-quickblog-preview-refresh-delay
                        #'org-quickblog--check-and-rebuild)))

(defun org-quickblog--check-and-rebuild ()
  "Check for changes and rebuild if necessary."
  (when (org-quickblog--files-changed-p)
    (org-quickblog-build)
    (message "Blog rebuilt due to file changes")))

(defvar org-quickblog--last-build-time nil
  "Time of last build.")

(defun org-quickblog--files-changed-p ()
  "Check if any source files have changed since last build."
  (let ((changed nil)
        (last-time (or org-quickblog--last-build-time 0)))
    (org-quickblog-with-env
      (dolist (file (directory-files-recursively org-quickblog-postdir "\\.org$"))
        (when (> (float-time (nth 5 (file-attributes file))) last-time)
          (setq changed t))))
    (when changed
      (setq org-quickblog--last-build-time (float-time)))
    changed))

;;;; Live reload functionality

(defun org-quickblog-preview-with-live-reload ()
  "Start preview server with live reload functionality."
  (interactive)
  (org-quickblog-preview)
  (org-quickblog--inject-live-reload))

(defun org-quickblog--inject-live-reload ()
  "Inject live reload script into HTML files."
  (org-quickblog-with-env
    (dolist (html-file (directory-files-recursively
                        (expand-file-name "www") "\\.html$"))
      (with-temp-buffer
        (insert-file-contents html-file)
        (goto-char (point-min))
        (when (search-forward "</body>" nil t)
          (goto-char (match-beginning 0))
          (insert "<script>
// Live reload script
(function() {
  var lastModified = '';
  setInterval(function() {
    fetch(window.location.href, { method: 'HEAD' })
      .then(function(response) {
        var modified = response.headers.get('last-modified');
        if (lastModified && modified !== lastModified) {
          window.location.reload();
        }
        lastModified = modified;
      });
  }, 2000);
})();
</script>\n")
          (write-file html-file))))))

;;;; Development server commands

(defun org-quickblog-preview-current-post ()
  "Preview only the current post."
  (interactive)
  (unless (org-quickblog--in-blog-post-p)
    (user-error "Not in a blog post"))
  (save-buffer)
  (org-quickblog-with-env
    (org-publish-file (buffer-file-name)
                      (assoc (concat "org-quickblog-"
                                     (file-name-nondirectory
                                      (directory-file-name org-quickblog-basedir))
                                     "-posts")
                             org-publish-project-alist))
    (let ((html-file (concat (file-name-sans-extension
                              (file-relative-name (buffer-file-name)
                                                  (expand-file-name org-quickblog-postdir
                                                                    org-quickblog-basedir)))
                             ".html")))
      (browse-url (format "http://%s:%d/%s"
                          org-quickblog-preview-host
                          org-quickblog-preview-port
                          html-file)))))

(defun org-quickblog-preview-browse-index ()
  "Open blog index in browser."
  (interactive)
  (browse-url (format "http://%s:%d/"
                      org-quickblog-preview-host
                      org-quickblog-preview-port)))

(defun org-quickblog-preview-browse-current ()
  "Open current post in browser."
  (interactive)
  (unless (org-quickblog--in-blog-post-p)
    (user-error "Not in a blog post"))
  (let ((html-file (concat (file-name-sans-extension
                            (file-relative-name (buffer-file-name)
                                                (expand-file-name org-quickblog-postdir
                                                                  org-quickblog-basedir)))
                           ".html")))
    (browse-url (format "http://%s:%d/%s"
                        org-quickblog-preview-host
                        org-quickblog-preview-port
                        html-file))))

;;;; Preview buffer

(defun org-quickblog-preview-in-buffer ()
  "Preview current post in Emacs buffer using eww."
  (interactive)
  (unless (org-quickblog--in-blog-post-p)
    (user-error "Not in a blog post"))
  (save-buffer)
  (org-quickblog-preview-current-post)
  (let ((html-file (expand-file-name
                    (concat (file-name-sans-extension
                             (file-relative-name (buffer-file-name)
                                                 (expand-file-name org-quickblog-postdir
                                                                   org-quickblog-basedir)))
                            ".html")
                    (expand-file-name "www" org-quickblog-basedir))))
    (eww-open-file html-file)))

;;;; Debug and diagnostic functions

(defun org-quickblog-preview-diagnose ()
  "Diagnose preview server issues."
  (interactive)
  (org-quickblog-with-env
    (let ((www-dir (expand-file-name "www" org-quickblog-basedir)))
      (message "=== org-quickblog Preview Diagnostics ===")
      (message "Base directory: %s" org-quickblog-basedir)
      (message "WWW directory: %s" www-dir)
      (message "WWW exists: %s" (file-directory-p www-dir))
      (when (file-directory-p www-dir)
        (message "Files in WWW:")
        (dolist (file (directory-files www-dir nil "^[^.]"))
          (message "  - %s" file)))
      (message "Current httpd-root: %s" (bound-and-true-p httpd-root))
      (message "Server running: %s" (and (boundp 'httpd-process)
                                         httpd-process
                                         (process-live-p httpd-process)))
      (message "========================================"))))

(provide 'org-quickblog-preview)
;;; org-quickblog-preview.el ends here
