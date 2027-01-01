;;; org-quickblog-deploy.el --- FTP deployment -*- lexical-binding: t; -*-
;;; Code:
(require 'subr-x)
(require 'cl-lib)
(require 'url-util)

(defcustom org-quickblog-ftp-url nil
  "Destination directory URL, for example ftp://example.org/public_html/."
  :type '(choice (const nil) string) :group 'org-quickblog)

(defcustom org-quickblog-ftp-allow-plaintext nil
  "Allow unencrypted FTP.  The default requires TLS."
  :type 'boolean :group 'org-quickblog)

(defun org-quickblog--curl-quote (value)
  "Quote VALUE for a curl configuration file."
  (when (string-match-p "[\r\n\0]" value)
    (user-error "Identifiant FTP invalide"))
  (concat "\"" (replace-regexp-in-string
                  "[\\\\\"]" (lambda (s) (concat "\\" s)) value t t) "\""))

(defun org-quickblog--ftp-files (directory)
  "Return regular files under DIRECTORY, excluding Quickblog's manifest."
  (cl-remove-if
   (lambda (file)
     (or (file-symlink-p file)
         (not (file-regular-p file))
         (equal (file-relative-name file directory) ".quickblog-manifest.json")))
   (directory-files-recursively directory ".")))

(defun org-quickblog--curl-upload (file target config buffer)
  "Upload FILE to TARGET using CONFIG on stdin, writing diagnostics to BUFFER.
On Windows, stage non-ASCII paths under an ASCII filename so curl can
open the file regardless of its command-line encoding."
  (let* ((stage (and (eq system-type 'windows-nt)
                     (cl-some (lambda (char) (> char 127)) (string-to-list file))))
         (temporary (and stage (make-temp-file "quickblog-upload-"))))
    (unwind-protect
        (progn
          (when temporary (copy-file file temporary t))
          (let* ((default-directory (if temporary
                                        (file-name-directory temporary)
                                      default-directory))
                 (upload (if temporary (file-name-nondirectory temporary)
                           (expand-file-name file)))
                 (args (append '("--disable" "--config" "-" "--fail" "--silent" "--show-error"
                                 "--ftp-create-dirs" "--globoff")
                               (unless org-quickblog-ftp-allow-plaintext '("--ssl-reqd"))
                               (list "--upload-file" upload "--url" target)))
                 (coding-system-for-write 'utf-8-unix))
            (with-temp-buffer
              (insert config)
              (apply #'call-process-region (point-min) (point-max)
                     "curl" nil buffer nil args))))
      (when (and temporary (file-exists-p temporary))
        (delete-file temporary)))))

;;;###autoload
(defun org-quickblog-deploy-ftp ()
  "Upload the existing published site with curl over FTP with TLS.
Credentials are prompted for and supplied to curl via standard input.
Existing remote files are overwritten.  Remote files are never deleted."
  (interactive)
  (unless (and (stringp org-quickblog-ftp-url)
               (string-match-p "\\`ftps?://[^/@?#[:space:]]+/[^?#[:space:]]*\\'" org-quickblog-ftp-url))
    (user-error "Configurez org-quickblog-ftp-url avec une URL FTP sans identifiants"))
  (unless (executable-find "curl")
    (user-error "curl est requis pour le déploiement FTP"))
  (unless (file-directory-p org-quickblog-publish-directory)
    (user-error "Publiez le site avant le déploiement"))
  (let* ((files (org-quickblog--ftp-files org-quickblog-publish-directory))
         (base (file-name-as-directory org-quickblog-publish-directory))
         (url (concat (string-remove-suffix "/" org-quickblog-ftp-url) "/")))
    (unless files (user-error "Aucun fichier à envoyer"))
    (when (yes-or-no-p (format "Envoyer %d fichiers vers %s (écrasement des fichiers existants) ? "
                               (length files) url))
      (let* ((user (read-string "Utilisateur FTP : "))
             (password (read-passwd "Mot de passe FTP : "))
             (config (concat "user = " (org-quickblog--curl-quote (concat user ":" password)) "\n"))
             (buffer (get-buffer-create "*Quickblog FTP*"))
             (count 0))
        (unwind-protect
            (progn
              (with-current-buffer buffer (let ((inhibit-read-only t)) (erase-buffer)))
              (dolist (file files)
                (let* ((relative (file-relative-name file base))
                       (target (concat url (mapconcat #'url-hexify-string
                                                       (split-string relative "/") "/")))
                       (status (org-quickblog--curl-upload file target config buffer)))
                  (unless (and (integerp status) (zerop status))
                    (error "Échec FTP pour %s (curl %s). Voir *Quickblog FTP*" relative status))
                  (cl-incf count)))
              (message "%d fichiers envoyés par FTP" count))
          (setq password nil config nil))))))

(provide 'org-quickblog-deploy)
;;; org-quickblog-deploy.el ends here
