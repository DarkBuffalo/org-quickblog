;;; org-quickblog-gallery.el --- Photo albums for Quickblog -*- lexical-binding: t; -*-
;;; Code:
(require 'cl-lib)
(require 'subr-x)
(require 'url-util)

(defcustom org-quickblog-gallery-enabled t
  "Generate a gallery when the gallery source directory exists."
  :type 'boolean :group 'org-quickblog)
(defcustom org-quickblog-gallery-thumbnail-width 480
  "Maximum thumbnail dimension in pixels."
  :type 'integer :group 'org-quickblog)
(defcustom org-quickblog-gallery-cover-width 800
  "Maximum album cover dimension in pixels."
  :type 'integer :group 'org-quickblog)
(defcustom org-quickblog-gallery-image-max-width 1920
  "Maximum dimension of images in the lightbox."
  :type 'integer :group 'org-quickblog)
(defcustom org-quickblog-gallery-quality 85
  "JPEG quality for public gallery images."
  :type 'integer :group 'org-quickblog)
(defcustom org-quickblog-gallery-lightbox t
  "Enable the gallery lightbox."
  :type 'boolean :group 'org-quickblog)

(defvar org-quickblog--gallery-active nil
  "Non-nil while building a blog with public gallery albums.")

(defun org-quickblog--gallery-present-p ()
  "Return non-nil if there is at least one public album."
  (let ((root (expand-file-name "gallery" org-quickblog-base-directory)))
    (and org-quickblog-gallery-enabled (file-directory-p root)
         (not (file-symlink-p root))
         (cl-some
          (lambda (dir)
            (and (file-directory-p dir) (not (file-symlink-p dir))
                 (org-quickblog--gallery-images dir)
                 (let ((index (expand-file-name "index.org" dir)))
                   (or (not (file-regular-p index))
                       (not (plist-get (org-quickblog--parse-post index) :draft))))))
          (directory-files root t "^[^.]" t)))))

(defun org-quickblog--gallery-check (previous _pages)
  "Reject unmanaged files in the reserved public gallery directory.
PREVIOUS contains paths owned by the last successful build."
  (let ((root (expand-file-name "gallery" org-quickblog-publish-directory)))
    (when (file-symlink-p root) (error "Galerie publique : lien symbolique interdit"))
    (when (file-directory-p root)
      (dolist (file (directory-files-recursively root "." nil nil nil))
        (let ((relative (file-relative-name file org-quickblog-publish-directory)))
          (when (or (file-symlink-p file) (not (member relative previous)))
            (error "Fichier de galerie non géré dans le site publié : %s. Déplacez-le avant la génération" file)))))))

(defun org-quickblog--gallery-media-p (name)
  "Return non-nil for a generated gallery media path NAME."
  (string-match-p
   (rx string-start "gallery/_media/" (= 64 (in "0-9a-f")) "-"
       (+ digit) ".jpg" string-end)
   name))

(defun org-quickblog--gallery-images (directory)
  "List supported, non-hidden regular image files in DIRECTORY."
  (let ((case-fold-search t))
    (cl-remove-if-not
     (lambda (file)
       (and (file-regular-p file) (not (file-symlink-p file))
            (not (string-prefix-p "." (file-name-nondirectory file)))
            (string-match-p "\\.\\(?:jpe?g\\|png\\|webp\\|avif\\)\\'" file)))
     (directory-files directory t "^[^.]" t))))

(defun org-quickblog--gallery-key (file)
  "Hash FILE contents and image processing settings."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (secure-hash 'sha256
                 (concat (secure-hash 'sha256 (current-buffer))
                         (format "gallery-v1:%s" org-quickblog-gallery-quality)))))

(defun org-quickblog--gallery-media (key size)
  "Return the public path for KEY at SIZE."
  (format "gallery/_media/%s-%d.jpg" key size))

(defun org-quickblog--gallery-render-image (source size destination)
  "Write a stripped, oriented sRGB JPEG from SOURCE to DESTINATION.
Use ASCII temporary filenames for Windows ImageMagick compatibility."
  (let ((magick (or (executable-find "magick")
                    (and (not (eq system-type 'windows-nt)) (executable-find "convert"))))
        (temp (make-temp-file "quickblog-gallery-" t)))
    (unwind-protect
        (progn
          (unless magick (user-error "ImageMagick est requis pour la galerie"))
          (copy-file source (expand-file-name "input" temp))
          (let ((default-directory (file-name-as-directory temp)))
            (with-temp-buffer
              (let ((status (call-process magick nil t nil "input[0]" "-auto-orient"
                                          "-colorspace" "sRGB" "-strip"
                                          "-resize" (format "%dx%d>" size size)
                                          "-background" "white" "-alpha" "remove" "-alpha" "off"
                                          "-quality" (number-to-string org-quickblog-gallery-quality)
                                          "output.jpg")))
                (unless (and (integerp status) (zerop status)
                             (file-regular-p (expand-file-name "output.jpg" temp)))
                  (error "ImageMagick : %s" (buffer-string))))))
          (let ((parent (file-name-directory destination)))
            (make-directory parent t)
            (unless (file-in-directory-p parent org-quickblog-publish-directory)
              (error "Unsafe gallery destination: %s" destination))
            (copy-file (expand-file-name "output.jpg" temp) destination t)))
      (delete-directory temp t))))

(defun org-quickblog--gallery-plan ()
  "Return (HTML . MEDIA) for public gallery pages and image jobs.
MEDIA entries are (relative-path source size).  Source files are never
copied directly to the published site."
  (let ((root (expand-file-name "gallery" org-quickblog-base-directory))
        (sizes (list org-quickblog-gallery-thumbnail-width
                     org-quickblog-gallery-cover-width
                     org-quickblog-gallery-image-max-width))
         pages media albums)
    (when org-quickblog--gallery-active
      (unless (and (cl-every (lambda (n) (and (integerp n) (> n 0))) sizes)
                   (integerp org-quickblog-gallery-quality)
                   (<= 1 org-quickblog-gallery-quality 100))
        (user-error "Tailles ou qualité de galerie invalides"))
      (dolist (dir (directory-files root t "^[^.]" t))
        (when (and (file-directory-p dir) (not (file-symlink-p dir)))
          (let* ((files (org-quickblog--gallery-images dir))
                 (index (expand-file-name "index.org" dir))
                 (metadata (and (file-regular-p index) (org-quickblog--parse-post index))))
            (when (and files (not (plist-get metadata :draft)))
              (let* ((slug (file-name-nondirectory dir))
                     (title (or (plist-get metadata :title) slug))
                     (cover (or (cl-find-if
                                 (lambda (file)
                                   (string-prefix-p "feature." (downcase (file-name-nondirectory file))))
                                 files)
                                (car files)))
                     (cover-key (org-quickblog--gallery-key cover))
                     (cover-path (org-quickblog--gallery-media cover-key (nth 1 sizes)))
                     (photos (if (and (> (length files) 1)
                                      (string-prefix-p "feature." (downcase (file-name-nondirectory cover))))
                                 (remove cover files) files))
                     items)
                (push (list cover-path cover (nth 1 sizes)) media)
                (dolist (file photos)
                  (let* ((key (org-quickblog--gallery-key file))
                         (thumb (org-quickblog--gallery-media key (nth 0 sizes)))
                         (full (org-quickblog--gallery-media key (nth 2 sizes))))
                    (push (list thumb file (nth 0 sizes)) media)
                    (push (list full file (nth 2 sizes)) media)
                    (push (format
                           (concat "<a class=\"qb-gallery-photo\" href=\"../%s\"%s>"
                                   "<img src=\"../%s\" alt=\"%s\" loading=\"lazy\"></a>")
                           (string-remove-prefix "gallery/" full)
                           (if org-quickblog-gallery-lightbox " data-qb-lightbox" "")
                           (string-remove-prefix "gallery/" thumb)
                           (org-quickblog--escape (file-name-base file)))
                          items)))
                (push (cons (format "gallery/%s/index.html" slug)
                            (org-quickblog--index-page
                             title
                             (concat
                              (when (plist-get metadata :description)
                                (format "<p>%s</p>" (org-quickblog--escape (plist-get metadata :description))))
                              "<div class=\"qb-gallery-grid\">" (mapconcat #'identity (nreverse items) "\n")
                              "</div><p><a href=\"../index.html\">Retour à la galerie</a></p>")
                             "../../" (if (org-quickblog--resolve-template "album.html" t)
                                          "album.html" "page.html")))
                      pages)
                (push
                 (format (concat "<a class=\"qb-gallery-card\" href=\"%s/index.html\">"
                                 "<img src=\"%s\" alt=\"\" loading=\"lazy\">"
                                 "<span>%s</span><small>%d photo(s)</small></a>")
                         (url-hexify-string slug) (string-remove-prefix "gallery/" cover-path)
                         (org-quickblog--escape title) (length photos))
                 albums))))))
      (when albums
        (push (cons "gallery/index.html"
                    (org-quickblog--index-page
                     "Galerie" (concat "<div class=\"qb-gallery-albums\">"
                                       (mapconcat #'identity (nreverse albums) "\n") "</div>")
                     "../" (if (org-quickblog--resolve-template "gallery.html" t)
                               "gallery.html" "page.html")))
              pages)))
    (cons (nreverse pages)
          (cl-delete-duplicates (nreverse media) :key #'car :test #'equal))))

(defun org-quickblog--gallery-write-media (media previous)
  "Generate missing MEDIA, protecting unmanaged files listed in PREVIOUS."
  (let (created)
    (condition-case err
        (dolist (job media)
          (let* ((relative (nth 0 job))
                 (destination (expand-file-name relative org-quickblog-publish-directory)))
            (unless (org-quickblog--gallery-media-p relative)
              (error "Unsafe gallery media path: %s" relative))
            (when (or (file-symlink-p destination)
                      (and (file-exists-p destination) (not (member relative previous))))
              (error "Fichier de galerie non géré : %s" destination))
            (unless (file-regular-p destination)
              (org-quickblog--gallery-render-image (nth 1 job) (nth 2 job) destination)
              (push destination created))))
      (error
       (dolist (file created)
         (when (and (file-regular-p file) (not (file-symlink-p file))
                    (file-in-directory-p file org-quickblog-publish-directory))
           (delete-file file)))
       (signal (car err) (cdr err))))))

(provide 'org-quickblog-gallery)
;;; org-quickblog-gallery.el ends here
