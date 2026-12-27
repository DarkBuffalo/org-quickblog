;;; org-quickblog-indexes.el --- Archives and RSS for Quickblog -*- lexical-binding: t; -*-

;;; Code:

(require 'subr-x)
(require 'cl-lib)
(require 'url-util)

(defvar org-quickblog--archive-output "archives.html"
  "Archive path selected for the current build.")
(defvar org-quickblog--feed-output "feed.xml"
  "RSS path selected for the current build.")
(defvar org-quickblog--output-aliases nil
  "Generated output names mapped to their safe publication paths.")

(defun org-quickblog--output-name (name)
  "Return the resolved output path for NAME."
  (or (cdr (assoc name org-quickblog--output-aliases)) name))

(defun org-quickblog--escape (text)
  "Escape TEXT for HTML or XML."
  (replace-regexp-in-string
   "'" "&apos;"
   (string-replace "\"" "&quot;"
                   (string-replace ">" "&gt;"
                                   (string-replace "<" "&lt;"
                                                   (string-replace "&" "&amp;" text))))
   t t))

(defun org-quickblog--tag-page (tag)
  "Return a stable page name for TAG."
  (let ((slug (downcase (replace-regexp-in-string "[^[:alnum:]]+" "-" tag))))
    (format "tags/%s-%s.html"
            (if (string-empty-p slug) "tag" (truncate-string-to-width slug 60))
            (substring (secure-hash 'sha256 tag) 0 8))))

(defun org-quickblog--post-url-path (file)
  "Return the URL path of the published post FILE."
  (concat "posts/"
          (mapconcat #'url-hexify-string
                     (split-string
                      (concat (file-name-sans-extension
                               (file-relative-name file (org-quickblog--posts-directory)))
                              ".html") "/")
                     "/")))

(defun org-quickblog--index-date (post)
  "Return a date for POST without changing Org's publishing cache."
  (let* ((file (plist-get post :file))
         (date (or (plist-get post :date)
                   (and (string-match "[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}"
                                      (file-name-nondirectory file))
                        (match-string 0 (file-name-nondirectory file))))))
    (or (and date (condition-case nil (org-read-date nil t date) (error nil)))
        (file-attribute-modification-time (file-attributes file)))))

(defun org-quickblog--template-source (name fallback)
  "Read template NAME from the current blog, or return FALLBACK."
  (let ((file (org-quickblog--resolve-template name t)))
    (if file
        (with-temp-buffer (insert-file-contents file) (buffer-string))
      fallback)))

(defun org-quickblog--render-template (template values &optional depth)
  "Render Quickblog's simple placeholders in TEMPLATE using VALUES.
Only header and footer includes are supported for generated pages."
  (let ((result (string-replace
                 "{{format-time-string \"%Y\"}}"
                 (format-time-string "%Y")
                 (string-replace "{{site-url}}" (org-quickblog--escape org-quickblog-url)
                                 template))))
    (when (< (or depth 0) 4)
      (dolist (name '("header.html" "footer.html"))
        (let ((marker (format "{{:include \"%s\"}}" name)))
          (when (string-match-p (regexp-quote marker) result)
            (setq result
                  (string-replace
                   marker
                   (org-quickblog--render-template
                    (org-quickblog--template-source
                     name (if (equal name "header.html")
                              (org-quickblog-create-template-header)
                            (org-quickblog-create-template-footer)))
                    (cons (cons "title" (org-quickblog--escape org-quickblog-title))
                          (assoc-delete-all "title" (copy-sequence values)))
                    (1+ (or depth 0)))
                   result))))))
    ;; Replace placeholders in one pass so content containing braces stays intact.
    (replace-regexp-in-string
     "{{\\([[:alnum:]-]+\\)}}"
     (lambda (match)
       (or (cdr (assoc (substring match 2 -2) values)) match))
     result t t)))

(defun org-quickblog--index-page (title body root &optional template-name)
  "Render TITLE and BODY using TEMPLATE-NAME and relative ROOT."
  (let* ((name (or template-name "archives.html"))
         (file (org-quickblog--resolve-template name t)))
    (if (and file (require 'org-thtml nil t))
        ;; Use the same template parser as the Org exporter, including
        ;; :include, :if and Lisp expressions in the blog's templates.
        (eval `(let ((title ,(org-quickblog--escape title))
                     (site-title ,(org-quickblog--escape org-quickblog-title))
                     (contents ,body)
                     (root ,root)
                     (date ',(current-time))
                     (site-url ,(org-quickblog--escape org-quickblog-url))
                     (description ,(org-quickblog--escape org-quickblog-description))
                     (input-url ,(or template-name "archives.html"))
                     (image nil)
                     (image-url nil)
                     (image-width nil)
                     (image-height nil))
                 ,(org-quickblog--load-template name))
              t)
      (org-quickblog--render-template
       (org-quickblog--template-source
        (or template-name "archives.html") (org-quickblog-create-template-index-list))
       (list (cons "title" (org-quickblog--escape title))
             (cons "site-title" (org-quickblog--escape org-quickblog-title))
             (cons "contents" body) (cons "root" root))))))

(defun org-quickblog--archive-html (posts)
  "Render date-sorted POSTS as an archive grouped by year and month."
  (let ((months ["janvier" "février" "mars" "avril" "mai" "juin"
                 "juillet" "août" "septembre" "octobre" "novembre" "décembre"])
        (remaining posts)
        sections)
    (while remaining
      (let* ((year (format-time-string "%Y" (plist-get (car remaining) :published)))
             year-posts month-sections)
        (while (and remaining
                    (equal year (format-time-string "%Y" (plist-get (car remaining) :published))))
          (push (pop remaining) year-posts))
        (setq year-posts (nreverse year-posts))
        (let ((count (length year-posts)))
          (while year-posts
            (let* ((month (format-time-string "%m" (plist-get (car year-posts) :published)))
                   month-posts)
              (while (and year-posts
                          (equal month (format-time-string "%m" (plist-get (car year-posts) :published))))
                (push (pop year-posts) month-posts))
              (setq month-posts (nreverse month-posts))
              (push
               (format (concat "<div class=\"archive-month\"><h3>%s <sup>%d</sup></h3>"
                               "<div class=\"archive-entries\">%s</div></div>")
                       (capitalize (aref months (1- (string-to-number month))))
                       (length month-posts)
                       (mapconcat
                        (lambda (post)
                          (let* ((date (plist-get post :published))
                                 (file (plist-get post :file))
                                 (title (or (plist-get post :title) (file-name-base file))))
                            (format (concat "<article class=\"archive-entry\"><h4><a href=\"%s\">%s</a></h4>"
                                            "<div class=\"archive-meta\"><time datetime=\"%s\">%s</time>%s</div></article>")
                                    (org-quickblog--post-url-path file)
                                    (org-quickblog--escape title)
                                    (format-time-string "%Y-%m-%d" date)
                                    (format "%d %s %s" (string-to-number (format-time-string "%d" date))
                                            (aref months (1- (string-to-number month)))
                                            (format-time-string "%Y" date))
                                    (if (and (boundp 'org-quickblog-author)
                                             (stringp org-quickblog-author)
                                             (not (string-empty-p org-quickblog-author)))
                                        (concat " · " (org-quickblog--escape org-quickblog-author)) ""))))
                        month-posts "\n"))
               month-sections)))
          (push (format "<section class=\"archive-year\"><h2>%s <sup>%d</sup></h2>%s</section>"
                        year count (mapconcat #'identity (nreverse month-sections) "\n"))
                sections))))
    (concat "<div class=\"archive-list\">"
            (mapconcat #'identity (nreverse sections) "\n") "</div>")))

(defun org-quickblog--generated-indexes ()
  "Return an alist of relative output names and contents for public posts."
  (let* ((project (assoc "org-quickblog-posts" org-publish-project-alist))
         (files (org-publish-get-base-files project))
         posts tags)
    (dolist (file files)
      (let ((post (org-quickblog--parse-post file)))
        (unless (plist-get post :draft)
          (let ((date (org-quickblog--index-date post)))
            (push (plist-put post :published date) posts))
          (dolist (tag (plist-get post :tags))
            (cl-pushnew tag tags :test #'equal)))))
    (setq posts (sort posts (lambda (a b)
                              (time-less-p (plist-get b :published)
                                           (plist-get a :published))))
          tags (sort tags #'string<))
    (cl-labels
        ((links (items prefix)
           (concat "<ul>"
                   (mapconcat
                    (lambda (post)
                      (format "<li><a href=\"%s%s\">%s</a> <time>%s</time></li>"
                              prefix (org-quickblog--post-url-path (plist-get post :file))
                              (org-quickblog--escape
                               (or (plist-get post :title)
                                   (file-name-base (plist-get post :file))))
                              (format-time-string "%Y-%m-%d" (plist-get post :published))))
                    items "\n")
                   "</ul>")))
      (let* ((tag-links
              (mapconcat (lambda (tag)
                           (format "<a href=\"%s\">%s</a>" (org-quickblog--tag-page tag)
                                   (org-quickblog--escape tag)))
                         tags " · "))
             (tag-cloud
              (concat
               "<div class=\"tag-cloud\">"
               (mapconcat
                (lambda (tag)
                  (let ((count (cl-count-if
                                (lambda (post) (member tag (plist-get post :tags)))
                                posts)))
                    (format (concat "<a class=\"tag-link\" href=\"%s\">%s"
                                    "<sup>%d</sup></a>")
                            (org-quickblog--tag-page tag)
                            (org-quickblog--escape tag) count)))
                tags "\n")
               "</div>"))
             (base (concat (string-remove-suffix "/" org-quickblog-url) "/"))
             (rss
              (concat
               "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
               "<rss version=\"2.0\"><channel>"
               "<title>" (org-quickblog--escape org-quickblog-title) "</title>"
               "<link>" (org-quickblog--escape base) "</link>"
               "<description>" (org-quickblog--escape org-quickblog-description) "</description>"
               (mapconcat
                (lambda (post)
                  (let* ((title (or (plist-get post :title)
                                    (file-name-base (plist-get post :file))))
                         (url (org-quickblog--escape
                               (concat base (org-quickblog--post-url-path (plist-get post :file)))))
                         (system-time-locale "C"))
                    (format (concat "<item><title>%s</title><link>%s</link><guid>%s</guid>"
                                    "<description>%s</description><pubDate>%s</pubDate></item>")
                            (org-quickblog--escape title) url url
                            (org-quickblog--escape (or (plist-get post :description) title))
                            (format-time-string "%a, %d %b %Y %H:%M:%S GMT"
                                                (plist-get post :published) t))))
                posts "\n")
               "</channel></rss>\n")))
        (append
         (list (cons "archives.html"
                     (org-quickblog--index-page "Archives" (org-quickblog--archive-html posts) ""))
               (cons "tags.html"
                     (org-quickblog--index-page
                      "Tags" tag-cloud "" "tags.html"))
               (cons "feed.xml" rss))
         (mapcar
          (lambda (tag)
            (cons (org-quickblog--tag-page tag)
                  (org-quickblog--index-page
                   tag (links (cl-remove-if-not
                               (lambda (post) (member tag (plist-get post :tags))) posts)
                              "../") "../" "tag.html")))
          tags))))))

(defun org-quickblog--write-indexes (indexes)
  "Write INDEXES under the publication directory when contents change."
  (dolist (entry indexes)
    (let ((file (expand-file-name (car entry) org-quickblog-publish-directory))
          (content (cdr entry)))
      (unless (and (file-regular-p file)
                   (equal content (with-temp-buffer
                                    (insert-file-contents file)
                                    (buffer-string))))
        (make-directory (file-name-directory file) t)
        (unless (and (not (file-symlink-p file))
                     (file-in-directory-p (file-name-directory file)
                                          org-quickblog-publish-directory))
          (error "Unsafe index output path: %s" file))
        (let ((coding-system-for-write 'utf-8-unix))
          (with-temp-file file (insert content)))))))

(provide 'org-quickblog-indexes)
;;; org-quickblog-indexes.el ends here
