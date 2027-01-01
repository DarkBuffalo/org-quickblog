;;; org-quickblog-features.el --- Website features -*- lexical-binding: t; -*-
;;; Code:
(require 'cl-lib)
(require 'json)
(require 'subr-x)
(require 'org-quickblog-assets)

(defcustom org-quickblog-giscus nil
  "Giscus configuration plist, or nil to disable comments.
Required keys are :repo, :repo-id, :category and :category-id.
Optional keys are :theme and :lang."
  :type '(choice (const :tag "Désactivé" nil) sexp) :group 'org-quickblog)

(defun org-quickblog--giscus-html ()
  "Return the Giscus embed for the current configuration."
  (when org-quickblog-giscus
    (dolist (key '(:repo :repo-id :category :category-id))
      (unless (and (stringp (plist-get org-quickblog-giscus key))
                   (not (string-empty-p (plist-get org-quickblog-giscus key))))
        (user-error "Configuration giscus incomplète : %s" key)))
    (let ((attributes
           (list (cons "repo" (plist-get org-quickblog-giscus :repo))
                 (cons "repo-id" (plist-get org-quickblog-giscus :repo-id))
                 (cons "category" (plist-get org-quickblog-giscus :category))
                 (cons "category-id" (plist-get org-quickblog-giscus :category-id))
                 (cons "mapping" "pathname")
                 (cons "strict" "1")
                 (cons "reactions-enabled" "1")
                 (cons "emit-metadata" "0")
                 (cons "input-position" "bottom")
                 (cons "theme" (or (plist-get org-quickblog-giscus :theme) "preferred_color_scheme"))
                 (cons "lang" (or (plist-get org-quickblog-giscus :lang) "fr")))))
      (concat "<!-- qb-giscus-start -->\n<section class=\"quickblog-comments\" aria-label=\"Commentaires\">\n"
              "<script src=\"https://giscus.app/client.js\"\n"
              (mapconcat (lambda (attribute)
                           (format "  data-%s=\"%s\"" (car attribute)
                                   (org-quickblog--escape (cdr attribute))))
                         attributes "\n")
              "\n  crossorigin=\"anonymous\" async></script>\n</section>\n<!-- qb-giscus-end -->\n"))))

(defun org-quickblog--legacy-runtime-p (file)
  "Return non-nil if FILE is the previously bundled, unmodified runtime."
  (and (file-regular-p file) (not (file-symlink-p file))
       (member (with-temp-buffer
                 (insert-file-contents file)
                 (secure-hash 'sha256 (encode-coding-string (buffer-string) 'utf-8-unix)))
               '("4633cacf4659631ba8cf46f2e5f10b63a56bbd947da39210b53ebcb68e7f292c"
                 "cdd843636d72b76bb8c33841a1ab336171fa2b9c6765948229b5383c82821325"
                 "8e1207ac1213f706da6953aabeeb422e42a0d5cf4c5c130f1766379ea5fcee7d"))))

(defun org-quickblog--legacy-stylesheet-p (file)
  "Return non-nil for the unmodified stylesheet preceding gallery support."
  (and (file-regular-p file) (not (file-symlink-p file))
       (equal "fbdc29881220eb5136301860c2f3078c954a484f309d8485b4796b5b447af5e3"
              (with-temp-buffer
                (insert-file-contents file)
                (secure-hash 'sha256 (encode-coding-string (buffer-string) 'utf-8-unix))))))

(defun org-quickblog--install-feature-assets ()
  "Copy bundled assets without overwriting blog customizations."
  (dolist (asset '(("quickblog-features.css" . "css/quickblog-features.css")
                   ("quickblog-features.js" . "js/quickblog-features.js")))
    (let ((content (cdr (assoc (car asset) org-quickblog--bundled-assets)))
          (target (expand-file-name (cdr asset) org-quickblog-base-directory)))
      (unless (or (file-exists-p target) (file-symlink-p target))
        (unless content (error "Missing bundled Quickblog asset: %s" (car asset)))
        (make-directory (file-name-directory target) t)
        (condition-case err
            (let ((coding-system-for-write 'utf-8-unix))
              (with-temp-buffer
                (insert content)
                (write-region (point-min) (point-max) target nil 'silent nil 'excl)))
          (file-error
           (signal 'file-error
                   (list "Cannot install Quickblog asset; check destination permissions"
                         target (error-message-string err))))))
      (when (or (and (equal (car asset) "quickblog-features.js")
                     (org-quickblog--legacy-runtime-p target))
                (and (equal (car asset) "quickblog-features.css")
                     (org-quickblog--legacy-stylesheet-p target)))
        (let ((coding-system-for-write 'utf-8-unix))
          (with-temp-file target (insert content)))))))

(defun org-quickblog--navigation-items ()
  "Return navigation links, including the gallery when present."
  (if (and (bound-and-true-p org-quickblog--gallery-active)
           (not (cl-find "gallery/index.html" org-quickblog-navigation
                         :key #'cdr :test #'equal)))
      (append org-quickblog-navigation '(("Galerie" . "gallery/index.html")))
    org-quickblog-navigation))

(defun org-quickblog-template-navigation (root)
  "Return navigation items as plists for an org-thtml template.
ROOT is the relative path from the current page to the site root."
  (mapcar
   (lambda (item)
     (let ((url (pcase (cdr item)
                  ("archives.html" org-quickblog--archive-output)
                  ("feed.xml" org-quickblog--feed-output)
                  ("tags.html" (org-quickblog--output-name "tags.html"))
                  (_ (cdr item)))))
       (list :title (org-quickblog--escape (car item))
             :url (org-quickblog--escape
                   (if (or (string-match-p "\\`[[:alpha:]][[:alnum:]+.-]*:" url)
                           (string-prefix-p "#" url) (string-prefix-p "/" url))
                       url (concat root url))))))
   (org-quickblog--navigation-items)))

(defun org-quickblog--navigation-html (root)
  "Render a navigation template relative to ROOT."
  (let* ((source (org-quickblog--template-source
                  "navigation.html"
                  "<nav class=\"quickblog-navigation\" aria-label=\"Navigation principale\" data-qb-index=\"{{index-url}}\" data-qb-version=\"{{version-url}}\">{{links}} {{search}} {{theme}}</nav>")))
    (if (string-match-p "{{:each" source)
        (progn
          (org-quickblog--require-org-thtml)
          (eval `(let ((root ,root)) ,(org-quickblog--load-template "navigation.html")) t))
      (org-quickblog--legacy-navigation-html root source))))

(defun org-quickblog--legacy-navigation-html (root source)
  "Render an older navigation template SOURCE relative to ROOT."
  (org-quickblog--render-template
   source
   (list
    (cons "root" root)
    (cons "index-url" (org-quickblog--escape (org-quickblog--output-name "search-index.json")))
    (cons "version-url" (org-quickblog--escape (org-quickblog--output-name "build-version.txt")))
    (cons "links" (mapconcat
    (lambda (item)
      (let ((url (pcase (cdr item)
                   ("archives.html" org-quickblog--archive-output)
                   ("feed.xml" org-quickblog--feed-output)
                   ("tags.html" (org-quickblog--output-name "tags.html"))
                   (_ (cdr item)))))
        (org-quickblog--render-template
         (org-quickblog--template-source
          "navigation-link.html" "<a href=\"{{url}}\">{{label}}</a>")
         (list (cons "url" (org-quickblog--escape
                            (if (or (string-match-p "\\`[[:alpha:]][[:alnum:]+.-]*:" url)
                                    (string-prefix-p "#" url) (string-prefix-p "/" url))
                                url (concat root url))))
               (cons "label" (org-quickblog--escape (car item)))))))
    (org-quickblog--navigation-items) " "))
    (cons "search" "<button type=\"button\" data-qb-search>Recherche</button>")
    (cons "theme" (concat "<label>Thème <select data-qb-theme><option value=\"system\">Système</option>"
                          "<option value=\"light\">Clair</option><option value=\"dark\">Sombre</option></select></label>")))))

(defun org-quickblog--card-name (file)
  "Return a stable SVG card path for FILE."
  (concat "cards/" (substring (secure-hash 'sha256
                                          (file-relative-name file org-quickblog-base-directory))
                              0 16) ".svg"))

(defun org-quickblog--source-name (file)
  "Return the public Org source path for published post FILE."
  (concat "sources/posts/" (file-relative-name file (org-quickblog--posts-directory))))

(defun org-quickblog--source-link (file)
  "Return a download link to FILE relative to its published article."
  (when (and (file-regular-p file)
             (file-in-directory-p file (org-quickblog--posts-directory)))
    (let* ((relative (file-relative-name file (org-quickblog--posts-directory)))
           (page (expand-file-name (concat (file-name-sans-extension relative) ".html")
                                   (expand-file-name "posts" org-quickblog-publish-directory)))
           (name (org-quickblog--source-name file))
           (source (expand-file-name (or (cdr (assoc name org-quickblog--output-aliases)) name)
                                     org-quickblog-publish-directory))
           (url (file-relative-name source (file-name-directory page))))
      (format "<a class=\"post-source\" style=\"float: right; margin-left: 1em\" href=\"%s\" download>Source Org</a>"
              (org-quickblog--escape
               (mapconcat #'url-hexify-string (split-string url "/") "/"))))))

(defun org-quickblog--feature-outputs ()
  "Return search index and social cards for published posts."
  (let* ((project (assoc "org-quickblog-posts" org-publish-project-alist))
         (files (org-publish-get-base-files project))
         entries cards)
    (dolist (file files)
      (let ((post (org-quickblog--parse-post file)))
        (unless (plist-get post :draft)
          (let ((title (or (plist-get post :title) (file-name-base file)))
                (card (org-quickblog--card-name file)))
            (push (cons (org-quickblog--source-name file)
                        (with-temp-buffer
                          (insert-file-contents file)
                          (buffer-string)))
                  cards)
            (push (list (cons 'title title) (cons 'url (org-quickblog--post-url-path file))
                        (cons 'tags (mapconcat #'identity (plist-get post :tags) " "))) entries)
            (push
             (cons card
                   (format (concat "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 1200 630\">"
                                   "<rect width=\"1200\" height=\"630\" fill=\"#202833\"/>"
                                   "<text x=\"70\" y=\"100\" fill=\"#a9c8ef\" font-size=\"36\">%s</text>"
                                   "<text x=\"70\" y=\"300\" fill=\"white\" font-size=\"48\">%s</text></svg>\n")
                           (org-quickblog--escape org-quickblog-title)
                           (org-quickblog--escape (truncate-string-to-width title 42))))
             cards)))))
    (when (eq org-quickblog-theme 'papermod)
      (push
       (cons "search.html"
             (org-quickblog--index-page
              "Recherche"
              (concat "<section class=\"post-search\" data-qb-search-page>"
                      "<label for=\"search-input\">Rechercher un article</label>"
                      "<input id=\"search-input\" type=\"search\" autocomplete=\"off\">"
                      "<ul data-qb-search-results aria-live=\"polite\"></ul></section>")
              "" "page.html"))
       cards))
    (cons (cons "search-index.json" (json-encode (vconcat (nreverse entries))))
          (nreverse cards))))

(defun org-quickblog--replace-block (html start end replacement)
  "Replace a Quickblog block in HTML."
  (replace-regexp-in-string
   (concat (regexp-quote start) "\\(?:.\\|\n\\)*?" (regexp-quote end))
   replacement html t t))

(defun org-quickblog--mathjax-script (html)
  "Return a MathJax script tag when HTML contains LaTeX delimiters."
  (let ((case-fold-search t))
    (if (and (stringp org-quickblog-mathjax-url)
             (not (string-empty-p org-quickblog-mathjax-url))
             (or (string-search "\\(" html)
                 (string-search "\\[" html)
                 (string-search "\\begin{" html))
             (not (string-match-p "<script[^>]*mathjax[^>]*>" html)))
        (format "<script defer src=\"%s\"></script>\n"
                (org-quickblog--escape org-quickblog-mathjax-url))
      "")))

(defun org-quickblog--insert-giscus (html)
  "Insert comments after the article content and before the footer in HTML."
  (let* ((case-fold-search t)
         (footer (string-match "<footer\\(?:[[:space:]>]\\)" html))
         (limit (or footer (string-match "</body[[:space:]]*>" html)))
         (position 0)
         article-end)
    (while (and (string-match "</article[[:space:]]*>" html position)
                (or (null limit) (< (match-beginning 0) limit)))
      (setq article-end (match-beginning 0)
            position (match-end 0)))
    (let ((insertion (or article-end limit)))
      (unless insertion
        (error "Impossible de trouver la fin de l'article pour giscus"))
      (concat (substring html 0 insertion) (org-quickblog--giscus-html)
              (substring html insertion)))))

(defun org-quickblog--enrich-page (relative source)
  "Add site features and metadata to RELATIVE output generated from SOURCE."
  (let ((file (expand-file-name relative org-quickblog-publish-directory)))
    (when (and (file-regular-p file) (not (file-symlink-p file)))
      (let* ((original (with-temp-buffer (insert-file-contents file) (buffer-string)))
             (html (org-quickblog--replace-block
                    original "<!-- qb-head-start -->" "<!-- qb-head-end -->\n" ""))
             (root (file-relative-name org-quickblog-publish-directory
                                       (file-name-directory file)))
             (root (if (equal root "./") "" (file-name-as-directory root)))
             (html (org-quickblog--replace-block
                    html "<!-- qb-giscus-start -->" "<!-- qb-giscus-end -->\n" ""))
             (post (and source (org-quickblog--parse-post source)))
             (title (or (plist-get post :title) org-quickblog-title))
             (description (or (plist-get post :description) org-quickblog-description))
             (base (concat (string-remove-suffix "/" org-quickblog-url) "/"))
             (url (concat base (mapconcat #'url-hexify-string (split-string relative "/") "/")))
             (card (and source (file-in-directory-p source (org-quickblog--posts-directory))
                        (org-quickblog--output-name (org-quickblog--card-name source))))
             (head (concat "<!-- qb-head-start -->\n"
                           (org-quickblog--mathjax-script html)
                           "<link rel=\"stylesheet\" href=\"" root "css/quickblog-features.css\">\n"
                           "<script defer src=\"" root "js/quickblog-features.js\"></script>\n"
                           "<link rel=\"canonical\" href=\"" (org-quickblog--escape url) "\">\n"
                           "<meta name=\"description\" content=\"" (org-quickblog--escape description) "\">\n"
                           "<meta property=\"og:title\" content=\"" (org-quickblog--escape title) "\">\n"
                           "<meta property=\"og:description\" content=\"" (org-quickblog--escape description) "\">\n"
                           "<meta property=\"og:url\" content=\"" (org-quickblog--escape url) "\">\n"
                           (if card (concat "<meta property=\"og:image\" content=\""
                                            (org-quickblog--escape (concat base card)) "\">\n") "")
                           "<!-- qb-head-end -->\n")))
        (when (and org-quickblog-giscus source
                   (file-in-directory-p source (org-quickblog--posts-directory))
                   (not (equal (plist-get post :giscus) "no")))
          (setq html (org-quickblog--insert-giscus html)))
        (when (string-match-p "</head>" html)
          (setq html (replace-regexp-in-string "</head>" (concat head "</head>") html t t)))
        (unless (equal html original)
          (let ((coding-system-for-write 'utf-8-unix))
            (with-temp-file file (insert html))))))))

(defun org-quickblog--enrich-pages (outputs)
  "Enrich the published HTML OUTPUTS, matching them to Org sources."
  (let (sources)
    (dolist (name '("org-quickblog-posts" "org-quickblog-index" "org-quickblog-pages"))
      (let* ((project (assoc name org-publish-project-alist))
             (base (org-publish-property :base-directory project))
             (dest (org-publish-property :publishing-directory project)))
        (dolist (file (org-publish-get-base-files project))
          (let ((output (expand-file-name
                         (concat (file-name-sans-extension (file-relative-name file base)) ".html")
                         dest)))
            (push (cons (file-relative-name output org-quickblog-publish-directory) file) sources)))))
    (dolist (relative outputs)
      (when (string-suffix-p ".html" relative)
        (org-quickblog--enrich-page relative (cdr (assoc relative sources)))))))

(defun org-quickblog--write-build-version ()
  "Update the live-reload version when published files change."
  (let* ((root org-quickblog-publish-directory)
         (files (cl-remove-if
                 (lambda (file)
                   (member (file-relative-name file root)
                           (list (org-quickblog--output-name "build-version.txt")
                                 ".quickblog-manifest.json")))
                 (sort (directory-files-recursively root ".") #'string<)))
         (fingerprints
          (mapcar (lambda (file)
                    (cons (file-relative-name file root)
                          (with-temp-buffer
                            (set-buffer-multibyte nil)
                            (insert-file-contents-literally file)
                            (secure-hash 'sha256 (current-buffer)))))
                  files))
         (hash (secure-hash 'sha256 (prin1-to-string fingerprints)))
         (file (expand-file-name (org-quickblog--output-name "build-version.txt") root)))
    (unless (and (file-regular-p file)
                 (equal hash (with-temp-buffer (insert-file-contents file) (buffer-string))))
      (with-temp-file file (insert hash)))))

(defun org-quickblog--lint-page (file)
  "Return accessibility and local-link warnings for FILE."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((case-fold-search t) (position 0) (h1 0) (previous 0)
          (html (buffer-string)) warnings)
      (while (string-match "<h\\([1-6]\\)\\(?:[ >]\\)" html position)
        (let ((level (string-to-number (match-string 1 html))))
          (setq position (match-end 0))
          (when (= level 1) (cl-incf h1))
          (when (> level (1+ previous))
            (push (format "Titre h%d après h%d" level previous) warnings))
          (setq previous level)))
      (unless (= h1 1) (push (format "%d titres h1" h1) warnings))
      (setq position 0)
      (while (string-match "<img\\b[^>]*>" html position)
        (let ((tag (match-string 0 html)))
          (setq position (match-end 0))
          (unless (string-match-p "[[:space:]]alt[[:space:]]*=" tag)
            (push "Image sans attribut alt" warnings))))
      (setq position 0)
      (while (string-match "[[:space:]]\\(?:href\\|src\\)=[\"']\\([^\"']+\\)[\"']"
                           html position)
        (let ((url (match-string 1 html)))
          (setq position (match-end 0))
          (unless (or (string-match-p "^[[:alpha:]][[:alnum:]+.-]*:" url)
                      (string-prefix-p "//" url) (string-prefix-p "#" url))
            (let* ((path (car (split-string url "[?#]")))
                   (target (if (string-prefix-p "/" path)
                               (expand-file-name (substring path 1) org-quickblog-publish-directory)
                             (expand-file-name (url-unhex-string path) (file-name-directory file)))))
              (unless (file-exists-p target)
                (push (format "Lien introuvable : %s" url) warnings))))))
      (nreverse warnings))))

;;;###autoload
(defun org-quickblog-lint ()
  "Check published HTML for common accessibility and local-link issues."
  (interactive)
  (unless (file-directory-p org-quickblog-publish-directory)
    (user-error "Publiez le blog avant de lancer la vérification"))
  (let ((root org-quickblog-publish-directory) results)
    (dolist (file (directory-files-recursively root "\\.html\\'"))
      (dolist (warning (org-quickblog--lint-page file))
        (push (format "%s : %s\n" (file-relative-name file root) warning) results)))
    (with-current-buffer (get-buffer-create "*Quickblog Lint*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (if results (apply #'concat (nreverse results)) "Aucun problème détecté.\n"))
        (special-mode))
      (pop-to-buffer (current-buffer)))))

(provide 'org-quickblog-features)
;;; org-quickblog-features.el ends here
