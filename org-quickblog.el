;;; org-quickblog.el --- Un générateur de blog statique avec org-publish et org-thtml -*- lexical-binding: t; -*-
;; Author: DarkBuffalo
;; Version: 0.3.0
;; Package-Requires: ((emacs "29") (org "9.6"))
;; Keywords: org, blog, publishing, static-site, org-thtml

;;; Commentary:
;; Un système de blog statique utilisant org-publish et org-thtml
;;
;; Installation:
;; 1. Clonez org-thtml:
;;    git clone https://github.com/juanjosegarciaripoll/org-thtml ~/.emacs.d/org-thtml
;;
;; 2. Ajoutez à votre init.el:
;;    (add-to-list 'load-path "~/.emacs.d/org-thtml")
;;    (require 'org-thtml)
;;    (load "~/path/to/org-quickblog.el")
;;
;; 3. Initialisez le blog:
;;    M-x org-quickblog-init

;;; Code:

(require 'org)
(require 'ox-publish)
(require 'ox-html)
(require 'cl-lib)
(require 'subr-x)
(require 'seq)
(require 'json)
(require 'rx)
(require 'org-quickblog-templates)
(require 'org-quickblog-indexes)
(require 'org-quickblog-features)



;; ========================================
;; Configuration
;; ========================================

(defgroup org-quickblog nil
  "Configuration pour le blog statique avec org-thtml."
  :group 'org-export
  :prefix "org-quickblog")

(defcustom org-quickblog-base-directory "~/blog/"
  "Répertoire racine du blog."
  :type 'directory
  :group 'org-quickblog)

(defcustom org-quickblog-publish-directory (expand-file-name "www" org-quickblog-base-directory)
  "Répertoire de publication."
  :type 'directory
  :group 'org-quickblog)

(defcustom org-quickblog-title "Mon Blog"
  "Titre du blog."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-show-menu t
  "Show the Transient menu when opening the Quickblog dashboard."
  :type 'boolean
  :group 'org-quickblog)

(defcustom org-quickblog-generate-indexes t
  "Generate archives, tag pages and an RSS feed during publication."
  :type 'boolean
  :group 'org-quickblog)

(defcustom org-quickblog-recent-posts-limit 10
  "Maximum number of recent posts on the home page.
Nil displays all posts.  Zero hides the recent posts section in PaperMod."
  :type '(choice (const :tag "Tous" nil) natnum)
  :group 'org-quickblog)

(defcustom org-quickblog-mathjax-url
  "https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-chtml.js"
  "URL du script MathJax pour les formules LaTeX.
Nil désactive son ajout automatique.  Une URL locale est également possible."
  :type '(choice (const :tag "Désactivé" nil) string)
  :group 'org-quickblog)

(defcustom org-quickblog-navigation
  '(("Accueil" . "index.html") ("Articles" . "archives.html") ("RSS" . "feed.xml"))
  "Navigation links as (LABEL . URL) pairs for the current blog."
  :type '(repeat (cons string string))
  :group 'org-quickblog)

(defcustom org-quickblog-theme 'denden
  "Website theme.  Use denden, classic, or a theme directory name as a symbol."
  :type '(choice (const :tag "Denden / Modus Vivendi" denden)
                 (const :tag "Quickblog classique" classic)
                 (symbol :tag "Thème personnalisé"))
  :group 'org-quickblog)

(defcustom org-quickblog-themes-directory nil
  "Directory containing shared themes, or nil for the blog's themes directory."
  :type '(choice (const :tag "Dans le blog" nil) directory)
  :group 'org-quickblog)

(defcustom org-quickblog-menu-style 'transient
  "Menu style used when opening Quickblog.
The value `ask' prompts for a style each time.  When
`org-quickblog-show-menu' is nil, only the dashboard is shown."
  :type '(choice (const :tag "Menu Transient" transient)
                 (const :tag "Tableau de bord classique" dashboard)
                 (const :tag "Demander à chaque ouverture" ask))
  :group 'org-quickblog)

(defcustom org-quickblog-description "Un blog créé avec Emacs et org-thtml"
  "Description du blog."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-author "DarkBuffalo"
  "Auteur du blog."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-github-url "https://github.com/DarkBuffalo"
  "URL du profil GitHub de l'auteur."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-edit-url nil
  "URL de base pour modifier les sources du blog, par exemple
https://github.com/user/repo/edit/main/.  Nil masque le lien."
  :type '(choice (const :tag "Masqué" nil) string)
  :group 'org-quickblog)

(defcustom org-quickblog-mastodon-url nil
  "Auteur du blog."
  :type '(choice (const :tag "Non configuré" nil) string)
  :group 'org-quickblog)

(defcustom org-quickblog-email nil
  "Adresse e-mail de contact affichée dans les templates."
  :type '(choice (const :tag "Non configuré" nil) string)
  :group 'org-quickblog)

(defcustom org-quickblog-url "https://monblog.com"
  "URL du blog."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-bloglist nil
  "Named blog configurations.
Each entry has the form (NAME (SETTING . VALUE) ...).
Supported settings are listed in `org-quickblog--blog-settings'."
  :group 'org-quickblog
  :type '(repeat (cons :tag "Blog" string
                       (alist :key-type symbol
                              :value-type (choice string (const nil) sexp)))))

(defconst org-quickblog--blog-settings
  '((base-directory . org-quickblog-base-directory)
    (publish-directory . org-quickblog-publish-directory)
    (title . org-quickblog-title)
    (description . org-quickblog-description)
    (author . org-quickblog-author)
    (email . org-quickblog-email)
    (url . org-quickblog-url)
    (github-url . org-quickblog-github-url)
    (edit-url . org-quickblog-edit-url)
    (mastodon-url . org-quickblog-mastodon-url)
    (navigation . org-quickblog-navigation)
    (recent-posts-limit . org-quickblog-recent-posts-limit)
    (theme . org-quickblog-theme)
    (themes-directory . org-quickblog-themes-directory))
  "Map blog configuration keys to their variables.")

(defvar org-quickblog--default-blog-settings nil)
(defvar org-quickblog--current-blog nil
  "Name of the selected blog, or nil for the default configuration.")
(defvar org-quickblog--blog-selection-initialized nil
  "Non-nil after selecting a blog or explicitly restoring the default.")

(defun org-quickblog--capture-blog-settings ()
  "Return the current blog settings as an alist."
  (mapcar (lambda (setting) (cons (car setting) (symbol-value (cdr setting))))
          org-quickblog--blog-settings))

(defun org-quickblog--apply-blog-settings (name settings)
  "Apply validated SETTINGS for NAME without opening the dashboard."
  (dolist (setting org-quickblog--blog-settings)
    (set (cdr setting) (alist-get (car setting) settings)))
  (setq org-quickblog--current-blog name
        org-quickblog--blog-selection-initialized t
        org-quickblog--ui-state nil))

(defun org-quickblog--ensure-blog ()
  "Select the first configured blog on first use."
  (when (and org-quickblog-bloglist (not org-quickblog--blog-selection-initialized))
    (unless org-quickblog--default-blog-settings
      (setq org-quickblog--default-blog-settings (org-quickblog--capture-blog-settings)))
    (let ((name (caar org-quickblog-bloglist)))
      (unless (and (stringp name) (not (string-empty-p name)))
        (user-error "Le premier blog doit avoir un nom"))
      (org-quickblog--apply-blog-settings name (org-quickblog--resolve-blog name)))))

(defun org-quickblog--resolve-blog (name)
  "Return settings for NAME, validating the configuration first."
  (let ((settings (copy-tree org-quickblog--default-blog-settings)))
    (when name
      (let ((entry (assoc name org-quickblog-bloglist)))
        (unless entry (user-error "Blog inconnu : %s" name))
        (dolist (setting (cdr entry))
          (unless (and (consp setting) (assq (car setting) org-quickblog--blog-settings)
                       (or (and (eq (car setting) 'theme) (symbolp (cdr setting))
                                (cdr setting)
                                (string-match-p "\\`[[:alnum:]_-]+\\'" (symbol-name (cdr setting))))
                           (and (eq (car setting) 'navigation)
                                (listp (cdr setting))
                                (cl-every (lambda (item)
                                            (and (consp item) (stringp (car item))
                                                 (stringp (cdr item))))
                                          (cdr setting)))
                           (and (eq (car setting) 'recent-posts-limit)
                                (or (null (cdr setting))
                                    (and (integerp (cdr setting)) (>= (cdr setting) 0))))
                           (and (not (memq (car setting) '(navigation theme recent-posts-limit))) (stringp (cdr setting)))
                           (and (eq (car setting) 'themes-directory) (null (cdr setting)))
                           (and (null (cdr setting))
                                (memq (car setting) '(email github-url mastodon-url)))))
            (user-error "Paramètre de blog invalide : %S" setting))
          (setf (alist-get (car setting) settings) (cdr setting)))
        (unless (assq 'base-directory (cdr entry))
          (user-error "Le blog %s doit définir base-directory" name))
        (dolist (key '(base-directory publish-directory))
          (when (string-empty-p (alist-get key settings))
            (user-error "Répertoire vide pour %s" key)))
        (let ((base (expand-file-name (alist-get 'base-directory settings))))
          (setf (alist-get 'base-directory settings) base
                (alist-get 'publish-directory settings)
                (if (assq 'publish-directory (cdr entry))
                    (expand-file-name (alist-get 'publish-directory settings) base)
                  (expand-file-name "www" base))))))
    settings))

;;;###autoload
(defun org-quickblog-select-blog (name)
  "Switch to blog NAME.  An empty NAME restores the initial configuration."
  (interactive
   (list (completing-read "Blog (vide pour la configuration initiale) : "
                          (mapcar #'car org-quickblog-bloglist) nil t)))
  (when (equal name "") (setq name nil))
  (unless org-quickblog--default-blog-settings
    (setq org-quickblog--default-blog-settings (org-quickblog--capture-blog-settings)))
  (let ((settings (org-quickblog--resolve-blog name)))
    (when (or org-quickblog--preview-process org-quickblog--preview-timer)
      (org-quickblog-preview-stop))
    (org-quickblog--apply-blog-settings name settings)
    (org-quickblog t)
    (message "Blog actif : %s" (or name "configuration initiale"))))

(defvar templated-html-site-url org-quickblog-url)

(defvar org-quickblog--log-buffer "*Org-Quickblog Log*")

;;; CONSTANTES

(defconst org-quickblog-version "0.3.0"
  "Version of org-quickblog.")

;;; MACRO

(defmacro org-quickblog-with-env (&rest body)
  "Execute BODY with blog environment."
  `(let ((default-directory ,org-quickblog-base-directory))
     ,@body))

(defun org-quickblog--posts-directory ()
  "Return the absolute directory containing blog posts."
  (expand-file-name "posts" org-quickblog-base-directory))

(defun org-quickblog--require-org-thtml ()
  "Load org-thtml, with a useful error when it is unavailable."
  (unless (require 'org-thtml nil t)
    (user-error "Org-Quickblog requires org-thtml; add it to load-path first")))

;;; Core Functions

(defun org-quickblog-version ()
  "Display org-quickblog version."
  (interactive)
  (message "org-quickblog version %s" org-quickblog-version))

(defun org-quickblog--validate-config ()
  "Validate Org-Quickblog configuration.
Signals a user error if something is misconfigured."
  (unless (and org-quickblog-base-directory
               (file-directory-p org-quickblog-base-directory))
    (user-error "Org-Quickblog: base directory is invalid"))

  (unless (file-directory-p (org-quickblog--posts-directory))
    (user-error "Org-Quickblog: posts directory is invalid"))

  (unless (file-regular-p (expand-file-name "index.org" org-quickblog-base-directory))
    (user-error "Quickblog : index.org absent. Lancez M-x org-quickblog-create-index"))

  (unless (and org-quickblog-publish-directory
               (file-directory-p org-quickblog-publish-directory))
    (user-error "Org-Quickblog: public directory is not set")))


(defun org-quickblog-initialize ()
  "Initialize org-quickblog configuration."
  (org-quickblog--ensure-blog)
  (org-quickblog-create-directories)
  (org-quickblog--install-feature-assets)
  (org-quickblog-setup-project))

;; ========================================
;; Templates HTML
;; ========================================

(defun org-quickblog-create-template-header ()
  "Create the shared header template."
  "<header class=\"site-header\"><a class=\"site-title\" href=\"{{root}}index.html\">{{org-quickblog-title}}</a>{{:include \"navigation.html\"}}</header>")

(defun org-quickblog-create-template-footer ()
  "Create the shared footer template."
  "<footer class=\"site-footer\"><div class=\"container\">© {{format-time-string \"%Y\"}} {{site-url}}</div></footer>")

(defun org-quickblog-create-template-base ()
  "Create the page template."
  "<!doctype html><html lang=\"fr\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>{{title}}</title><link rel=\"stylesheet\" href=\"{{root}}css/style.css\"><link rel=\"stylesheet\" href=\"{{root}}css/code.css\"></head><body>{{:include \"header.html\"}}<main class=\"container\"><article class=\"page\">{{contents}}</article></main>{{:include \"footer.html\"}}</body></html>")

(defun org-quickblog-create-template-post ()
  "Create the post template."
  "<!doctype html><html lang=\"fr\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>{{title}}</title><link rel=\"stylesheet\" href=\"{{root}}css/style.css\"><link rel=\"stylesheet\" href=\"{{root}}css/code.css\"></head><body>{{:include \"header.html\"}}<main class=\"container\"><article class=\"post\"><header class=\"post-header\"><h1 class=\"post-title\">{{title}}</h1>{{:if date}}<p class=\"post-meta\">Publié le {{format-time-string \"%d/%m/%Y\" date}}</p>{{:endif}}</header><div class=\"post-content\">{{contents}}</div></article></main>{{:include \"footer.html\"}}</body></html>")

(defun org-quickblog-create-template-index ()
  "Create the index template."
  "<!doctype html><html lang=\"fr\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>{{title}}</title><link rel=\"stylesheet\" href=\"css/style.css\"><link rel=\"stylesheet\" href=\"css/code.css\"></head><body>{{:include \"header.html\"}}<main class=\"container\"><article class=\"page\">{{contents}}</article></main>{{:include \"footer.html\"}}</body></html>")

(defun org-quickblog-create-template-navigation ()
  "Return the default website navigation template."
  "<nav class=\"quickblog-navigation\" aria-label=\"Navigation principale\" data-qb-index=\"{{(org-quickblog--output-name \"search-index.json\")}}\" data-qb-version=\"{{(org-quickblog--output-name \"build-version.txt\")}}\">{{:each (org-quickblog-template-navigation root)}}{{:include \"navigation-link.html\"}}{{:endeach}} <button type=\"button\" data-qb-search>Recherche</button> <label>Thème <select data-qb-theme><option value=\"system\">Système</option><option value=\"light\">Clair</option><option value=\"dark\">Sombre</option></select></label></nav>")

(defun org-quickblog-create-template-navigation-link ()
  "Return the default navigation link template."
  "<a href=\"{{(plist-get item :url)}}\">{{(plist-get item :title)}}</a>")

(defun org-quickblog-create-template-index-list ()
  "Return the default template for generated lists."
  "<!doctype html><html lang=\"fr\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>{{title}}</title><link rel=\"stylesheet\" href=\"{{root}}css/style.css\"><link rel=\"stylesheet\" href=\"{{root}}css/code.css\"></head><body>{{:include \"header.html\"}}<main class=\"container\"><article class=\"page\"><h1>{{title}}</h1>{{contents}}</article></main>{{:include \"footer.html\"}}</body></html>")

(defun org-quickblog--template-with-color-scheme (template)
  "Add color-scheme metadata and Denden's microformat classes to TEMPLATE."
  (let ((result (replace-regexp-in-string
                 "</head>" "<meta name=\"color-scheme\" content=\"light dark\"></head>"
                 template t t)))
    (when (org-quickblog--builtin-denden-p)
      (dolist (pair '(("class=\"page\"" . "class=\"page h-entry\"")
                      ("class=\"post\"" . "class=\"post h-entry\"")
                      ("class=\"post-title\"" . "class=\"post-title p-name\"")
                      ("class=\"post-content\"" . "class=\"post-content e-content\"")))
        (setq result (string-replace (car pair) (cdr pair) result))))
    result))

;; ========================================
;; Configuration org-publish avec org-thtml
;; ========================================

(defun org-quickblog--publish-theme-attachment (plist filename pub-dir)
  "Publish a theme asset unless the blog supplies its own copy."
  (let* ((theme (org-quickblog--theme-directory))
         (relative (file-relative-name filename theme))
         (local (expand-file-name relative org-quickblog-base-directory)))
    (unless (file-exists-p local)
      (org-publish-attachment plist filename pub-dir))))

(defun org-quickblog--static-exclude ()
  "Exclude source directories from the blog's static publication."
  (let* ((theme (org-quickblog--theme-directory))
         (theme-parent (and theme (file-name-directory theme)))
         (base (file-name-as-directory (expand-file-name org-quickblog-base-directory)))
         (relative (and theme-parent (file-in-directory-p theme-parent base)
                        (file-relative-name theme-parent base))))
    (concat "\\(?:posts\\|drafts\\|templates\\|themes\\|www"
            (if (and relative (not (equal relative "./")))
                (concat "\\|" (regexp-quote (directory-file-name relative))) "")
            "\\)/")))

(defun org-quickblog-setup-project ()
  "Configure le projet org-publish avec org-thtml."
  (org-quickblog--require-org-thtml)
  (when-let ((theme (org-quickblog--theme-directory)))
    (unless (file-directory-p (expand-file-name "templates" theme))
      (user-error "Quickblog theme templates directory not found: %s" theme)))
  (setq templated-html-site-url org-quickblog-url)
  (let ((projects
         `(("org-quickblog-posts"
           :base-directory ,(expand-file-name "posts" org-quickblog-base-directory)
           :root-directory ,org-quickblog-base-directory
           :recursive t
           :base-extension "org"
           :publishing-directory ,(expand-file-name "posts" org-quickblog-publish-directory)
           :exclude "^sitemap\\.inc"
           ;; Options org-thtml
           :html-template ,(templated-html--byte-compile
                             (org-quickblog--load-template "post.html"))
           ;;:publishing-function org-html-publish-to-templated-html
           :publishing-function org-quickblog-publish-to-html

           ;; Options d'export
           :section-numbers nil
           :with-toc nil
           :with-date t
           ;;:with-author t

           ;; Sitemap pour archives
           ;;:auto-sitemap t ;; BUG selecting deleted buffer - debuger en auto-sitemap nil
           :sitemap-folders ignore
           :sitemap-style list
           :sitemap-title ,org-quickblog-title
           :sitemap-filename "sitemap.inc"
           :sitemap-sort-files anti-chronologically
           :sitemap-format-entry org-quickblog-format-sitemap-entry)

          ("org-quickblog-index"
           :base-directory ,org-quickblog-base-directory
           :root-directory ,org-quickblog-base-directory
           :recursive nil
           :base-extension "org"
           :exclude ".*"
           :include ("index.org")
           :publishing-directory ,org-quickblog-publish-directory
           :section-numbers nil
           :with-toc nil
           ;; Options org-thtml
           :html-template ,(templated-html--byte-compile
                             (org-quickblog--load-template "index.html"))
           :publishing-function org-quickblog-publish-to-html)

          ("org-quickblog-pages"
           :base-directory ,(expand-file-name "pages" org-quickblog-base-directory)
           :recursive nil
           :base-extension "org"
           :exclude "\\(posts\\|drafts\\)/.*"
           :publishing-directory ,org-quickblog-publish-directory

           ;; Options org-thtml
           :html-template ,(templated-html--byte-compile
                             (org-quickblog--load-template "page.html"))
           :publishing-function org-quickblog-publish-to-html

           ;; Options d'export
           :section-numbers nil
           :with-toc nil
           :with-date nil)

          ,@(when (org-quickblog--theme-directory)
              `(("org-quickblog-theme-static"
                 :base-directory ,(org-quickblog--theme-directory)
                 :publishing-directory ,org-quickblog-publish-directory
                 :recursive t
                 :exclude "^templates/"
                 :base-extension "css\\|js\\|png\\|jpg\\|jpeg\\|gif\\|svg\\|webp\\|pdf\\|ico\\|woff2\\|ttf"
                 :publishing-function org-quickblog--publish-theme-attachment)))
          ("org-quickblog-static"
           :base-directory ,org-quickblog-base-directory
           :publishing-directory ,org-quickblog-publish-directory
           :recursive t
           :exclude ,(org-quickblog--static-exclude)
           :base-extension "css\\|js\\|png\\|jpg\\|jpeg\\|gif\\|svg\\|webp\\|pdf\\|ico\\|woff2\\|ttf"
           :publishing-function org-publish-attachment)

          ("org-quickblog" :components ("org-quickblog-posts" "org-quickblog-index" "org-quickblog-pages"
                                        ,@(when (org-quickblog--theme-directory) '("org-quickblog-theme-static"))
                                        "org-quickblog-static")))))
    ;; Do not discard unrelated org-publish projects owned by the user.
    (setq org-publish-project-alist
          (append projects
                  (cl-remove-if (lambda (project)
                                  (member (car project)
                                          '("org-quickblog-posts" "org-quickblog-index"
                                            "org-quickblog-pages" "org-quickblog-static" "org-quickblog-theme-static"
                                            "org-quickblog")))
                                org-publish-project-alist)))))


;; ========================================
;; Fonctions de support
;; ========================================
;;;###autoload
(defun org-quickblog-format-sitemap-entry (entry style project)
  "Format personnalisé pour les entrées du sitemap."
  (let* ((title (org-publish-find-title entry project))
         (date (format-time-string "%Y-%m-%d" (org-publish-find-date entry project)))
         (link (file-name-nondirectory entry)))
    (format "- [[file:%s][%s]] (%s)" link title date)))

;;;###autoload
(defun org-quickblog-create-directories ()
  "Crée la structure de répertoires du blog."
  (interactive)
  (let ((dirs (list org-quickblog-base-directory
                    (expand-file-name "posts" org-quickblog-base-directory)
                    (expand-file-name "pages" org-quickblog-base-directory)
                    (expand-file-name "drafts" org-quickblog-base-directory)
                    (expand-file-name "templates" org-quickblog-base-directory)
                    (expand-file-name "css" org-quickblog-base-directory)
                    (expand-file-name "js" org-quickblog-base-directory)
                    (expand-file-name "images" org-quickblog-base-directory)
                    org-quickblog-publish-directory)))
    (dolist (dir dirs)
      (unless (file-exists-p dir)
        (make-directory dir t)
        (message "Créé: %s" dir)))))



;; Fonction de publication personnalisée qui évite le bug "deleted buffer"
(defun org-quickblog-recent-posts ()
  "Return published posts newest first, respecting the home page limit."
  (unless (or (null org-quickblog-recent-posts-limit)
              (and (integerp org-quickblog-recent-posts-limit)
                   (>= org-quickblog-recent-posts-limit 0)))
    (user-error "La limite des articles récents doit être un entier positif ou nul, ou nil"))
  (let* ((project (assoc "org-quickblog-posts" org-publish-project-alist))
         (posts (cl-remove-if
                 (lambda (post) (plist-get post :draft))
                 (mapcar #'org-quickblog--parse-post (org-publish-get-base-files project))))
         (dated (mapcar (lambda (post)
                          (plist-put post :published (org-quickblog--index-date post)))
                        posts)))
    (setq dated (sort dated (lambda (a b)
                              (time-less-p (plist-get b :published) (plist-get a :published)))))
    (if org-quickblog-recent-posts-limit
        (seq-take dated org-quickblog-recent-posts-limit)
      dated)))

(defun org-quickblog-post-breadcrumbs (root)
  "Return the article breadcrumb HTML for a page with relative ROOT."
  (concat
   (format (concat "<nav class=\"post-breadcrumbs\" aria-label=\"Fil d'Ariane\">"
                   "<a href=\"%sindex.html\">Accueil</a><span aria-hidden=\"true\">›</span>")
           root)
   (when org-quickblog-generate-indexes
     (format "<a href=\"%s%s\">Articles</a><span aria-hidden=\"true\">›</span>"
             root (or (and (boundp 'org-quickblog--archive-output)
                           org-quickblog--archive-output) "archives.html")))
   "</nav>"))

(defun org-quickblog-post-metadata (file date)
  "Return PaperMod-style metadata for Org source FILE and time DATE."
  (when (and file (file-regular-p file))
    (let ((author org-quickblog-author)
          (words 0)
          (months ["janvier" "février" "mars" "avril" "mai" "juin"
                   "juillet" "août" "septembre" "octobre" "novembre" "décembre"]))
      (with-temp-buffer
        (insert-file-contents file)
        (goto-char (point-min))
        (let ((case-fold-search t))
          (when (re-search-forward "^#\\+author:[ \t]*\\(.+\\)$" nil t)
            (setq author (string-trim (match-string 1))))
          (goto-char (point-min))
          (while (re-search-forward "^#\\+.*$" nil t)
            (replace-match ""))
          (goto-char (point-min))
          (while (re-search-forward "\\b\\w+\\b" nil t)
            (cl-incf words))))
      (let* ((minutes (max 1 (ceiling words 200.0)))
             (month (and date (1- (string-to-number (format-time-string "%m" date)))))
             (edit (and (stringp org-quickblog-edit-url)
                        (string-match-p "\\`https?://" org-quickblog-edit-url)
                        (concat (file-name-as-directory org-quickblog-edit-url)
                                (mapconcat #'url-hexify-string
                                           (split-string (file-relative-name file org-quickblog-base-directory) "/")
                                           "/")))))
        (concat
         (when date
           (format "<time datetime=\"%s\">%d %s %s</time> · "
                   (format-time-string "%Y-%m-%d" date)
                   (string-to-number (format-time-string "%d" date))
                   (aref months month) (format-time-string "%Y" date)))
         (format "%d min" minutes)
         (when (and (stringp author) (not (string-empty-p author)))
           (concat " · " (org-quickblog--escape author)))
         (when edit
           (format " | <a class=\"post-edit\" href=\"%s\">Suggérer une modification</a>"
                   (org-quickblog--escape edit))))))))

(defun org-quickblog-publish-to-html (plist filename pub-dir)
  "Fonction de publication qui évite le bug deleted buffer."
  (unless (and (file-in-directory-p filename (org-quickblog--posts-directory))
               (plist-get (org-quickblog--parse-post filename) :draft))
    (let ((org-export-use-babel nil))
      (org-publish-org-to 'templated-html filename ".html" plist pub-dir))))


(defmacro org-quickblog--with-new-file (file &rest body)
  "Write BODY to FILE only if FILE does not already exist."
  (declare (indent 1) (debug (form body)))
  (let ((target (make-symbol "target")))
    `(let ((,target ,file))
       (unless (or (file-exists-p ,target) (file-symlink-p ,target)
                   (org-quickblog--theme-has-file-p ,target))
         (with-temp-buffer
           ,@body
           (write-region (point-min) (point-max) ,target nil 'silent nil 'excl))))))

;;;###autoload
(defun org-quickblog-create-templates ()
  "Crée les fichiers templates HTML."
  (interactive)
  (let ((template-dir (expand-file-name "templates" org-quickblog-base-directory)))
    ;; Template de footer
    (org-quickblog--with-new-file (expand-file-name "header.html" template-dir)
      (insert (org-quickblog-create-template-header)))

    ;; Template de footer
    (org-quickblog--with-new-file (expand-file-name "footer.html" template-dir)
      (insert (org-quickblog-create-template-footer)))

    ;; Template de base/page
    (org-quickblog--with-new-file (expand-file-name "page.html" template-dir)
      (insert (org-quickblog--template-with-color-scheme (org-quickblog-create-template-base))))

    ;; Template pour les posts
    (org-quickblog--with-new-file (expand-file-name "post.html" template-dir)
      (insert (org-quickblog--template-with-color-scheme (org-quickblog-create-template-post))))

    ;; Template pour l'index
    (org-quickblog--with-new-file (expand-file-name "index.html" template-dir)
      (insert (org-quickblog--template-with-color-scheme (org-quickblog-create-template-index))))

    ;; Generated navigation and list pages use separate, editable templates.
    (org-quickblog--with-new-file (expand-file-name "navigation.html" template-dir)
      (insert (org-quickblog-create-template-navigation)))
    (org-quickblog--with-new-file (expand-file-name "navigation-link.html" template-dir)
      (insert (org-quickblog-create-template-navigation-link)))
    (dolist (name '("archives.html" "tag.html" "tags.html"))
      (org-quickblog--with-new-file (expand-file-name name template-dir)
        (insert (org-quickblog--template-with-color-scheme
                 (org-quickblog-create-template-index-list)))))

    (message "Templates créés dans %s" template-dir)))

;;;###autoload
(defun org-quickblog-create-css ()
  "Crée les fichiers CSS de base."
  (interactive)
  (let ((css-dir (expand-file-name "css" org-quickblog-base-directory)))
    ;; CSS principal
    (org-quickblog--with-new-file (expand-file-name "style.css" css-dir)
      (insert "/* CSS Principal du Blog */
:root {
  --primary-color: #2c3e50;
  --secondary-color: #3498db;
  --text-color: #333;
  --bg-color: #f5f5f5;
  --white: #ffffff;
  --gray-light: #e0e0e0;
  --gray: #666;
  --max-width: 800px;
  --font-sans: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;
  --font-mono: 'Fira Code', 'Monaco', 'Courier New', monospace;
}

* {
  margin: 0;
  padding: 0;
  box-sizing: border-box;
}

body {
  font-family: var(--font-sans);
  line-height: 1.6;
  color: var(--text-color);
  background: var(--bg-color);
}

.container {
  max-width: var(--max-width);
  margin: 0 auto;
  padding: 0 20px;
}

/* Header & Navigation */
.site-header {
  background: var(--white);
  box-shadow: 0 2px 4px rgba(0,0,0,0.1);
  position: sticky;
  top: 0;
  z-index: 100;
}

.navbar {
  padding: 1rem 0;
}

.navbar .container {
  display: flex;
  justify-content: space-between;
  align-items: center;
}

.site-title {
  font-size: 1.5rem;
  font-weight: bold;
  color: var(--primary-color);
  text-decoration: none;
}

.menu-toggle {
  display: none;
  background: none;
  border: none;
  font-size: 1.5rem;
  cursor: pointer;
}

.nav-menu {
  display: flex;
  list-style: none;
  gap: 2rem;
}

.nav-menu a {
  color: var(--text-color);
  text-decoration: none;
  transition: color 0.3s;
}

.nav-menu a:hover {
  color: var(--secondary-color);
}

/* Hero Section */
.hero {
  background: linear-gradient(135deg, var(--primary-color), var(--secondary-color));
  color: var(--white);
}

.hero-content {
  padding: 3rem 0;
  text-align: center;
}

.hero-content h1 {
  font-size: 2.5rem;
  margin-bottom: 1rem;
}

/* Main Content */
main {
  min-height: 60vh;
  padding: 2rem 0;
}

/* Posts */
.post, .page {
  background: var(--white);
  border-radius: 8px;
  padding: 2rem;
  margin-bottom: 2rem;
  box-shadow: 0 2px 4px rgba(0,0,0,0.1);
}

.post-header {
  margin-bottom: 2rem;
  padding-bottom: 1rem;
  border-bottom: 2px solid var(--gray-light);
}

.post-title {
  color: var(--primary-color);
  margin-bottom: 0.5rem;
}

.post-meta {
  color: var(--gray);
  font-size: 0.9rem;
}

.post-meta time {
  font-weight: 500;
}

.post-content {
  margin: 2rem 0;
}

.post-content h2 {
  margin-top: 2rem;
  margin-bottom: 1rem;
  color: var(--primary-color);
}

.post-content h3 {
  margin-top: 1.5rem;
  margin-bottom: 0.75rem;
}

.post-content p {
  margin-bottom: 1rem;
}

.post-content ul, .post-content ol {
  margin-left: 2rem;
  margin-bottom: 1rem;
}

.post-content blockquote {
  border-left: 4px solid var(--secondary-color);
  padding-left: 1rem;
  margin: 1rem 0;
  font-style: italic;
  color: var(--gray);
}

/* Tags */
.tags {
  display: inline-flex;
  gap: 0.5rem;
  margin-left: 1rem;
}

.tag {
  background: var(--gray-light);
  padding: 0.2rem 0.6rem;
  border-radius: 20px;
  font-size: 0.85rem;
  text-decoration: none;
  color: var(--text-color);
  transition: background 0.3s;
}

.tag:hover {
  background: var(--secondary-color);
  color: var(--white);
}

/* Footer */
.site-footer {
  background: var(--primary-color);
  color: var(--white);
  text-align: center;
  padding: 2rem 0;
  margin-top: 3rem;
}

.site-footer a {
  color: var(--white);
  text-decoration: underline;
}

/* Responsive */
@media (max-width: 768px) {
  .menu-toggle {
    display: block;
  }

  .nav-menu {
    display: none;
    position: absolute;
    top: 100%;
    left: 0;
    right: 0;
    background: var(--white);
    flex-direction: column;
    padding: 1rem;
    box-shadow: 0 2px 4px rgba(0,0,0,0.1);
  }

  .nav-menu.active {
    display: flex;
  }

  .hero-content h1 {
    font-size: 2rem;
  }
}
"))

    ;; CSS pour le code
    (org-quickblog--with-new-file (expand-file-name "code.css" css-dir)
      (insert "/* Styles pour les blocs de code */
pre.src {
  background: #2d2d2d;
  color: #f8f8f2;
  padding: 1rem;
  border-radius: 6px;
  overflow-x: auto;
  margin: 1rem 0;
}

code {
  background: #f0f0f0;
  padding: 0.2rem 0.4rem;
  border-radius: 3px;
  font-family: var(--font-mono);
  font-size: 0.9em;
}

pre.src code {
  background: none;
  padding: 0;
}

/* Syntax highlighting */
.org-keyword { color: #ff79c6; font-weight: bold; }
.org-string { color: #f1fa8c; }
.org-comment { color: #6272a4; font-style: italic; }
.org-function-name { color: #50fa7b; }
.org-variable-name { color: #8be9fd; }
.org-type { color: #bd93f9; }
.org-constant { color: #ff5555; }
"))
    (message "CSS créés dans %s" css-dir)))

;;;###autoload
(defun org-quickblog-create-index ()
  "Create the blog's index.org if it is missing."
  (interactive)
  (org-quickblog--ensure-blog)
  (make-directory org-quickblog-base-directory t)
  (let ((file (expand-file-name "index.org" org-quickblog-base-directory)))
    (when (file-exists-p file)
      (user-error "Le fichier existe déjà : %s" file))
    (let ((coding-system-for-write 'utf-8-unix))
      (with-temp-buffer
        (insert (format "#+TITLE: %s\n#+DESCRIPTION: %s\n\n* Bienvenue\n"
                        org-quickblog-title org-quickblog-description))
        (write-region (point-min) (point-max) file nil 'silent nil 'excl)))
    (message "Page d’accueil créée dans %s" file)))

;;;###autoload
(defun org-quickblog-open-index ()
  "Open the current blog's index.org for editing, creating it if needed."
  (interactive)
  (org-quickblog--ensure-blog)
  (let ((file (expand-file-name "index.org" org-quickblog-base-directory)))
    (unless (file-exists-p file)
      (org-quickblog-create-index))
    (find-file file)))

;;;###autoload
(defun org-quickblog-insert-image (image)
  "Copy IMAGE into the blog's images directory and insert an Org file link.
Existing files are preserved.  Images already in that directory are reused."
  (interactive (list (read-file-name "Image à insérer : " nil nil t)))
  (org-quickblog--ensure-blog)
  (unless (and buffer-file-name (derived-mode-p 'org-mode)
               (file-in-directory-p buffer-file-name org-quickblog-base-directory))
    (user-error "Ouvrez un fichier Org du blog avant d’insérer une image"))
  (unless (and (file-regular-p image)
               (member (downcase (or (file-name-extension image) ""))
                       '("png" "jpg" "jpeg" "gif" "svg" "webp" "ico")))
    (user-error "Format d’image non pris en charge"))
  (let* ((directory (expand-file-name "images" org-quickblog-base-directory))
         (target (expand-file-name (file-name-nondirectory image) directory))
         (stem (file-name-base image))
         (extension (file-name-extension image))
         (number 1))
    (make-directory directory t)
    (unless (file-equal-p image target)
      (while (file-exists-p target)
        (setq target (expand-file-name (format "%s-%d.%s" stem number extension) directory)
              number (1+ number)))
      (copy-file image target nil))
    (insert (org-link-make-string
             (concat "file:" (file-relative-name target (file-name-directory buffer-file-name)))))))

;;;###autoload
(defun org-quickblog-create-sample-content ()
  "Crée du contenu d'exemple."
  (interactive)
  ;; Page d'accueil
  (org-quickblog--with-new-file (expand-file-name "index.org" org-quickblog-base-directory)
    (insert (format "#+TITLE: %s
#+DESCRIPTION: %s

* Bienvenue !

Bienvenue sur mon blog créé avec Emacs, Org-mode et org-thtml.

** Derniers articles

Les articles publiés apparaîtront dans le dossier =posts/=.

" org-quickblog-title org-quickblog-description)))

  ;; Page À propos
  (org-quickblog--with-new-file (expand-file-name "pages/about.org" org-quickblog-base-directory)
    (insert (format "#+TITLE: À propos

* Qui suis-je ?

Présentez-vous ici.

* Contact

- Email: contact@example.com
- GitHub: [[%s][Mon GitHub]]
" org-quickblog-github-url)))

  ;; Premier post d'exemple
  (let ((post-file (expand-file-name
                    (format "posts/%s-bienvenue.org"
                           (format-time-string "%Y-%m-%d"))
                    org-quickblog-base-directory)))
    (org-quickblog--with-new-file post-file
      (insert (format "#+TITLE: Bienvenue sur mon nouveau blog !
#+DATE: %s
#+AUTHOR: %s
#+DESCRIPTION: Premier article de mon blog
#+KEYWORDS: blog, emacs, org-mode

* Introduction

Ceci est mon premier article sur ce nouveau blog créé avec Emacs et org-thtml.

* Pourquoi ce blog ?

J'ai décidé de créer ce blog pour partager mes expériences et découvertes.

** Technologies utilisées

- [[https://www.gnu.org/software/emacs/][Emacs]]
- [[https://orgmode.org/][Org-mode]]


* Code d'exemple

Voici un exemple de code :

#+BEGIN_SRC emacs-lisp
(defun hello-world ()
  \"Affiche Hello World\"
  (message \"Hello, World!\"))
#+END_SRC

* Conclusion

N'hésitez pas à me contacter si vous avez des questions !
"
                      (format-time-string "%Y-%m-%d")
                      org-quickblog-author))))
  (message "Contenu d'exemple créé"))

;;;###autoload
(defun org-quickblog-new-post (title)
  "Crée un nouveau post avec TITLE."
  (interactive "sTitre du post: ")
  (org-quickblog--ensure-blog)
  (let* ((date (format-time-string "%Y-%m-%d"))
         (slug (downcase (replace-regexp-in-string "[^[:alnum:]]+" "-" title)))
         (slug (replace-regexp-in-string "\\`-+\\|-+\\'" "" slug))
         (slug (if (string-empty-p slug) "post" slug))
         (filename (format "%s-%s.org" date slug))
         (filepath (expand-file-name filename
                                     (expand-file-name "posts"
                                                      org-quickblog-base-directory))))
    (when (or (file-exists-p filepath) (file-symlink-p filepath))
      (user-error "Un article existe déjà : %s" filepath))
    (find-file filepath)
    (insert (format "#+title: %s
#+date: %s
#+author: %s
#+description:
#+keywords:

* Introduction

" title date org-quickblog-author))
    (goto-char (point-max))))


(defun org-quickblog--parse-post (file)
  "Parse an Org blog post FILE and return a plist describing it."
  (with-temp-buffer
    (insert-file-contents file)
    (delay-mode-hooks (org-mode))
    (let ((title (org-collect-keywords '("TITLE")))
          (date  (org-collect-keywords '("DATE")))
          (description (org-collect-keywords '("DESCRIPTION")))
          (draft (org-collect-keywords '("DRAFT")))
          (tags  (org-collect-keywords '("TAGS")))
          (keywords (org-collect-keywords '("KEYWORDS"))))
      (list
       :file file
       :title (cadr (assoc "TITLE" title))
       :date  (cadr (assoc "DATE" date))
       :description (cadr (assoc "DESCRIPTION" description))
       :draft (string= (downcase (or (cadr (assoc "DRAFT" draft)) "")) "t")
       :tags  (if-let* ((tval (cadr (assoc "TAGS" tags))))
                  (split-string tval "[: ,\t]+" t)
                (when-let* ((value (cadr (assoc "KEYWORDS" keywords))))
                  (mapcar #'string-trim (split-string value "," t))))))))

(defun org-quickblog--posts ()
  "Return a list of parsed blog posts."
  (mapcar #'org-quickblog--parse-post
          (directory-files (org-quickblog--posts-directory) t "\\.org$")))


(defun org-quickblog--html-outputs ()
  "Return relative HTML output names for the current publishing projects."
  (let (outputs)
    (dolist (name '("org-quickblog-posts" "org-quickblog-index" "org-quickblog-pages"))
      (let* ((project (assoc name org-publish-project-alist))
             (base (org-publish-property :base-directory project))
             (destination (org-publish-property :publishing-directory project)))
        (dolist (file (org-publish-get-base-files project))
          (unless (and (equal name "org-quickblog-posts")
                       (plist-get (org-quickblog--parse-post file) :draft))
            (let* ((relative (file-relative-name file base))
                   (output (expand-file-name
                            (concat (file-name-sans-extension relative) ".html")
                            destination)))
              (push (file-relative-name output org-quickblog-publish-directory) outputs))))))
    (sort (delete-dups outputs) #'string<)))

(defun org-quickblog--directory-signature (directory)
  "Return content hashes for files under DIRECTORY."
  (when (and directory (file-directory-p directory))
    (mapcar (lambda (file)
              (cons (file-relative-name file directory)
                    (with-temp-buffer
                      (set-buffer-multibyte nil)
                      (insert-file-contents-literally file)
                      (secure-hash 'sha256 (current-buffer)))))
            (sort (directory-files-recursively directory ".") #'string<))))

(defun org-quickblog--build-signature ()
  "Hash settings and templates that require a full rebuild when changed."
  (let ((templates (expand-file-name "templates" org-quickblog-base-directory)))
    (secure-hash
     'sha256
     (prin1-to-string
      (list org-quickblog-version org-quickblog-url org-quickblog-title
            org-quickblog-description org-quickblog-author org-quickblog-email
            org-quickblog-github-url org-quickblog-mastodon-url org-quickblog-edit-url
            org-quickblog-theme org-quickblog-navigation org-quickblog-recent-posts-limit
            (org-quickblog--directory-signature templates)
            (org-quickblog--directory-signature (org-quickblog--theme-directory)))))))

(defun org-quickblog--read-manifest (file)
  "Read FILE, returning nil if it is absent or invalid."
  (when (file-regular-p file)
    (condition-case nil
        (with-temp-buffer
          (insert-file-contents file)
          (let ((json-object-type 'alist) (json-array-type 'list))
            (json-read)))
      (error nil))))

(defun org-quickblog--remove-obsolete (previous current)
  "Remove previously managed pages and feed absent from CURRENT."
  (dolist (relative previous)
    (when (and (stringp relative) (not (file-name-absolute-p relative))
               (or (string-suffix-p ".html" relative)
                   (string-match-p
                    (rx string-start (optional "quickblog-")
                        (or "feed" "search-index" "build-version")
                        (optional "-" (+ digit)) (or ".xml" ".json" ".txt") string-end)
                    relative)
                   (string-match-p
                    (rx string-start "cards/" (optional "quickblog-") (+ (in "0-9a-f"))
                        (optional "-" (+ digit)) ".svg" string-end)
                    relative))
               (not (member relative current)))
      (let ((file (expand-file-name relative org-quickblog-publish-directory)))
        (when (and (file-regular-p file) (not (file-symlink-p file))
                   (file-in-directory-p file org-quickblog-publish-directory))
          (delete-file file))))))

(defun org-quickblog--write-manifest (file signature outputs)
  "Atomically save SIGNATURE and OUTPUTS to FILE."
  (let ((temporary (make-temp-file
                    (expand-file-name ".quickblog-manifest-" org-quickblog-publish-directory))))
    (unwind-protect
        (progn
          (with-temp-file temporary
            (insert (json-encode `((signature . ,signature)
                                   (outputs . ,(vconcat outputs))))))
          (rename-file temporary file t))
      (when (file-exists-p temporary) (delete-file temporary)))))

(defun org-quickblog--same-output-p (name content)
  "Return non-nil if published NAME already contains CONTENT."
  (let ((file (expand-file-name name org-quickblog-publish-directory)))
    (and content (file-regular-p file) (not (file-symlink-p file))
         (equal content (with-temp-buffer
                          (insert-file-contents file)
                          (buffer-string))))))

(defun org-quickblog--resolve-named-index (indexes preferred alternate html-outputs manifest)
  "Rename PREFERRED in INDEXES to ALTERNATE when it would overwrite an unmanaged file.
Return the chosen name."
  (let* ((entry (assoc preferred indexes))
         (managed (alist-get 'outputs manifest))
         (occupied
          (and entry
               (or (member preferred html-outputs)
                   (and (file-exists-p (expand-file-name preferred org-quickblog-publish-directory))
                        (not (member preferred managed))
                        (not (org-quickblog--same-output-p preferred (cdr entry))))))))
    (if (and entry (or occupied (member alternate managed)))
        (progn (setcar entry alternate) alternate)
      preferred)))

(defun org-quickblog--resolve-archive-index (indexes html-outputs manifest)
  "Choose an archive path without overwriting an unrelated existing file."
  (setq org-quickblog--archive-output
        (org-quickblog--resolve-named-index
         indexes "archives.html" "quickblog-archives.html" html-outputs manifest))
  indexes)

(defun org-quickblog--alternate-output (name number)
  "Return a fallback name for NAME, with optional NUMBER."
  (concat (or (file-name-directory name) "")
          "quickblog-" (file-name-sans-extension (file-name-nondirectory name))
          (if (> number 1) (format "-%d" number) "")
          (or (file-name-extension name t) "")))

(defun org-quickblog--resolve-generated-outputs (entries html-outputs manifest)
  "Assign safe paths to generated ENTRIES and record their aliases.
Existing unmanaged files are left untouched.  Identical outputs can be adopted."
  (let* ((managed (alist-get 'outputs manifest))
         (reserved (append html-outputs (mapcar #'car entries))))
    (dolist (entry entries)
      (let* ((name (car entry))
             (content (cdr entry))
             (number 1)
             (limit (+ 2 (length managed) (length reserved)))
             (previous
              (cl-loop for n from 1 to limit
                       for candidate = (org-quickblog--alternate-output name n)
                       when (member candidate managed) return candidate))
             (candidate (or (and (not (member name managed)) previous) name)))
        (while
            (or (member candidate html-outputs)
                (and (not (equal candidate name)) (member candidate reserved))
                (let ((file (expand-file-name candidate org-quickblog-publish-directory)))
                  (and (or (file-exists-p file) (file-symlink-p file))
                       (not (member candidate managed))
                       (not (org-quickblog--same-output-p candidate content)))))
          (setq candidate (org-quickblog--alternate-output name number)
                number (1+ number)))
        (unless (equal name candidate)
          (push (cons name candidate) org-quickblog--output-aliases)
          (setcar entry candidate)
          (push candidate reserved))))
    entries))

(defun org-quickblog--rewrite-index-links (indexes)
  "Update generated HTML links in INDEXES to their resolved paths."
  (dolist (entry indexes)
    (when (string-suffix-p ".html" (car entry))
      (dolist (alias org-quickblog--output-aliases)
        (setcdr entry
                (string-replace (format "href=\"%s\"" (car alias))
                                (format "href=\"%s\"" (cdr alias)) (cdr entry))))))
  indexes)

(defun org-quickblog-publish (&optional force)
  "Build the site incrementally.  With prefix FORCE, rebuild all files."
  (interactive "P")
  (org-quickblog-initialize)
  (org-quickblog--validate-config)
  (let* ((manifest-file (expand-file-name ".quickblog-manifest.json"
                                          org-quickblog-publish-directory))
         (manifest (org-quickblog--read-manifest manifest-file))
         (org-quickblog--archive-output "archives.html")
         (org-quickblog--feed-output "feed.xml")
         (org-quickblog--output-aliases nil)
         (signature (org-quickblog--build-signature))
         (html-outputs (org-quickblog--html-outputs))
         (indexes (when org-quickblog-generate-indexes (org-quickblog--generated-indexes)))
         (features (org-quickblog--feature-outputs))
         (_resolved (org-quickblog--resolve-generated-outputs
                     (append indexes features (list (cons "build-version.txt" nil)))
                     html-outputs manifest))
         (_links (org-quickblog--rewrite-index-links indexes))
         (_navigation (setq org-quickblog--archive-output (org-quickblog--output-name "archives.html")
                            org-quickblog--feed-output (org-quickblog--output-name "feed.xml")))
         (index-names (mapcar #'car indexes))
         (feature-names (append (mapcar #'car features)
                                (list (org-quickblog--output-name "build-version.txt"))))
         (outputs (append html-outputs index-names feature-names))
         (rebuild (or force
                      (not (equal signature (alist-get 'signature manifest)))
                      (cl-some (lambda (file)
                                 (not (file-exists-p
                                       (expand-file-name file org-quickblog-publish-directory))))
                               outputs))))
    (dolist (name (append index-names feature-names))
      (when (or (member name html-outputs)
                (and (file-exists-p (expand-file-name name org-quickblog-publish-directory))
                     (not (member name (alist-get 'outputs manifest)))
                     (not (org-quickblog--same-output-p
                           name (cdr (assoc name (append indexes features)))))))
        (error "Quickblog index would overwrite an unmanaged file: %s" name)))
    (let ((org-publish-use-timestamps-flag t))
      (org-publish-project "org-quickblog" rebuild))
    ;; The home page may depend on posts even when index.org is unchanged.
    (unless rebuild
      (let ((org-publish-use-timestamps-flag nil))
        (org-publish-file (expand-file-name "index.org" org-quickblog-base-directory)
                          (assoc "org-quickblog-index" org-publish-project-alist) t)))
    (org-quickblog--write-indexes indexes)
    (org-quickblog--write-indexes features)
    (org-quickblog--enrich-pages (append html-outputs index-names))
    (org-quickblog--write-build-version)
    ;; Never prune or replace the manifest after a failed or incomplete build.
    (unless (cl-every (lambda (file)
                        (file-regular-p (expand-file-name file org-quickblog-publish-directory)))
                      outputs)
      (error "Quickblog: some expected HTML files were not generated"))
    (org-quickblog--remove-obsolete (alist-get 'outputs manifest) outputs)
    (org-quickblog--write-manifest manifest-file signature outputs))
  (message "Blog publié dans %s" org-quickblog-publish-directory))

;;;###autoload
(defun org-quickblog-publish-site ()
  "Publish the entire Org-Quickblog site."
  (interactive)
  (org-quickblog-publish))


;;;###autoload
(defun org-quickblog-init ()
  "Initialise le blog avec tous les fichiers nécessaires."
  (interactive)
  (org-quickblog--ensure-blog)
  (org-quickblog-create-directories)
  (org-quickblog-create-templates)
  (org-quickblog-create-css)
  (org-quickblog-create-sample-content)
  (org-quickblog-setup-project)
  (message "Blog initialisé ! Utilisez M-x org-quickblog-publish pour publier"))





;; ========================================
;; Debug helper
;; ========================================
;;;###autoload
(defun org-quickblog-debug-info ()
  "Affiche les informations de debug."
  (interactive)
  (message "Base dir: %s" org-quickblog-base-directory)
  (message "Publish dir: %s" org-quickblog-publish-directory)
  (message "Templates dir: %s" (expand-file-name "templates" org-quickblog-base-directory))
  (message "org-thtml loaded: %s" (featurep 'org-thtml)))



(defun org-quickblog--log (fmt &rest args)
  (with-current-buffer (get-buffer-create org-quickblog--log-buffer)
    (goto-char (point-max))
    (insert (apply #'format (concat fmt "\n") args))))








;; load module
(require 'org-quickblog-preview)
(require 'org-quickblog-ui)


;;;###autoload
(defun org-quickblog (&optional no-menu)
  "Ouvre l'interface org-quickblog.
If NO-MENU is non-nil, do not display the Transient menu."
  (interactive)
  (org-quickblog--ensure-blog)
  ;(org-quickblog-initialize)
  (switch-to-buffer (get-buffer-create org-quickblog--buffer-name))
  (org-quickblog-mode)
  (org-quickblog-refresh)
  (when (and org-quickblog-show-menu (not no-menu))
    (org-quickblog--open-menu-style)))

(provide 'org-quickblog)

;;; org-quickblog.el ends here
