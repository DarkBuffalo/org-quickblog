;;; org-quickblog.el --- Un générateur de blog statique avec org-publish et org-thtml -*- lexical-binding: t; -*-

;; Author: DarkBuffalo
;; Version: 0.3.0
;; Package-Requires: ((emacs "27.1") (org "9.3"))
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
(require 'org-thtml)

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

(defcustom org-quickblog-publish-directory "~/blog-public/"
  "Répertoire de publication."
  :type 'directory
  :group 'org-quickblog)

(defcustom org-quickblog-title "Mon Blog"
  "Titre du blog."
  :type 'string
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
  "Auteur du blog."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-mastodon-url nil
  "Auteur du blog."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-url "https://monblog.com"
  "URL du blog."
  :type 'string
  :group 'org-quickblog)

(defcustom org-quickblog-author "Votre Nom"
  "Auteur par défaut."
  :type 'string
  :group 'org-quickblog)

(defvar templated-html-site-url org-quickblog-url)

;; ========================================
;; Templates HTML
;; ========================================

(defun org-quickblog-create-template-header ()
  "Crée le footer."
  "<footer class=\"site-footer\">
        <div class=\"container\">
            <p>&copy; {{format-time-string \"%Y\" date}} {{author}} - Généré avec <a href=\"https://www.gnu.org/software/emacs/\">Emacs</a> et <a href=\"https://orgmode.org/\">Org-mode</a></p>
            <p>Dernière mise à jour: {{format-time-string \"%d/%m/%Y\" date}}</p>
        </div>
    </footer>")

(defun org-quickblog-create-template-footer ()
  "Crée le footer."
  "<footer class=\"site-footer\">
        <div class=\"container\">
            <p>&copy; {{format-time-string \"%Y\" date}} {{author}} - Généré avec <a href=\"https://www.gnu.org/software/emacs/\">Emacs</a> et <a href=\"https://orgmode.org/\">Org-mode</a></p>
            <p>Dernière mise à jour: {{format-time-string \"%d/%m/%Y\" date}}</p>
        </div>
    </footer>")

(defun org-quickblog-create-template-base ()
  "Crée le template HTML de base."
  "<!DOCTYPE html>
<html lang=\"fr\">
<head>
    <meta charset=\"utf-8\">
    <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">
    <meta name=\"generator\" content=\"Emacs Org-mode with org-thtml\">
    <title>{{title}} - {{blog-title}}</title>
    <link rel=\"stylesheet\" type=\"text/css\" href=\"/css/style.css\">
    <link rel=\"alternate\" type=\"application/rss+xml\" title=\"RSS\" href=\"/rss.xml\">
    {{head}}
</head>
<body>
    <header class=\"site-header\">
        <nav class=\"navbar\">
            <div class=\"container\">
                <a href=\"/\" class=\"site-title\">{{blog-title}}</a>
                <button class=\"menu-toggle\" aria-label=\"Menu\">☰</button>
                <ul class=\"nav-menu\">
                    <li><a href=\"/\">Accueil</a></li>
                    <li><a href=\"/archive.html\">Archives</a></li>
                    <li><a href=\"/tags.html\">Tags</a></li>
                    <li><a href=\"/about.html\">À propos</a></li>
                    <li><a href=\"/rss.xml\">RSS</a></li>
                </ul>
            </div>
        </nav>
    </header>

    <main class=\"container\">
        {{content}}
    </main>

    {{:include footer.html}}
    {{scripts}}
</body>
</html>")

(defun org-quickblog-create-template-post ()
  "Crée le template pour les posts."
  "<!DOCTYPE html>
<html lang=\"fr\">
<head>
    <meta charset=\"utf-8\">
    <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">
    <meta name=\"generator\" content=\"Emacs Org-mode with org-thtml\">
    <meta name=\"author\" content=\"{{author}}\">
    <meta name=\"description\" content=\"{{description}}\">
    <title>{{title}} - {{blog-title}}</title>
    <link rel=\"stylesheet\" type=\"text/css\" href=\"/css/style.css\">
    <link rel=\"stylesheet\" type=\"text/css\" href=\"/css/code.css\">
    <link rel=\"alternate\" type=\"application/rss+xml\" title=\"RSS\" href=\"/rss.xml\">
</head>
<body>
    <header class=\"site-header\">
        <nav class=\"navbar\">
            <div class=\"container\">
                <a href=\"/\" class=\"site-title\">{{blog-title}}</a>
                <button class=\"menu-toggle\" aria-label=\"Menu\">☰</button>
                <ul class=\"nav-menu\">
                    <li><a href=\"/\">Accueil</a></li>
                    <li><a href=\"/archive.html\">Archives</a></li>
                    <li><a href=\"/tags.html\">Tags</a></li>
                    <li><a href=\"/about.html\">À propos</a></li>
                    <li><a href=\"/rss.xml\">RSS</a></li>
                </ul>
            </div>
        </nav>
    </header>

    <main class=\"container\">
        <article class=\"post\">
            <header class=\"post-header\">
                <h1 class=\"post-title\">{{title}}</h1>
                <div class=\"post-meta\">
                    <time datetime=\"{{date}}\">{{date-formatted}}</time>
                    <span class=\"author\">par {{author}}</span>
                    {{tags-html}}
                </div>
            </header>

            <div class=\"post-content\">
                {{content}}
            </div>

            <footer class=\"post-footer\">
                <div class=\"post-nav\">
                    {{prev-post}}
                    {{next-post}}
                </div>

                <div class=\"share\">
                    <h3>Partager</h3>
                    <a href=\"https://twitter.com/intent/tweet?url={{post-url}}&text={{title}}\" target=\"_blank\">Twitter</a>
                    <a href=\"https://www.linkedin.com/sharing/share-offsite/?url={{post-url}}\" target=\"_blank\">LinkedIn</a>
                </div>
            </footer>
        </article>

        {{comments}}
    </main>

    {{:include footer.html}}
</body>
</html>")

(defun org-quickblog-create-template-index ()
  "Crée le template pour la page d'accueil."
  "<!DOCTYPE html>
<html lang=\"fr\">
<head>
    <meta charset=\"utf-8\">
    <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">
    <meta name=\"description\" content=\"{{blog-description}}\">
    <title>{{blog-title}}</title>
    <link rel=\"stylesheet\" type=\"text/css\" href=\"/css/style.css\">
    <link rel=\"alternate\" type=\"application/rss+xml\" title=\"RSS\" href=\"/rss.xml\">
</head>
<body>
    <header class=\"site-header hero\">
        <nav class=\"navbar\">
            <div class=\"container\">
                <a href=\"/\" class=\"site-title\">{{blog-title}}</a>
                <button class=\"menu-toggle\" aria-label=\"Menu\">☰</button>
                <ul class=\"nav-menu\">
                    <li><a href=\"/\">Accueil</a></li>
                    <li><a href=\"/archive.html\">Archives</a></li>
                    <li><a href=\"/tags.html\">Tags</a></li>
                    <li><a href=\"/about.html\">À propos</a></li>
                    <li><a href=\"/rss.xml\">RSS</a></li>
                </ul>
            </div>
        </nav>
        <div class=\"hero-content\">
            <h1>{{blog-title}}</h1>
            <p>{{blog-description}}</p>
        </div>
    </header>

    <main class=\"container\">
        <section class=\"recent-posts\">
            <h2>Articles récents</h2>
            {{recent-posts}}
            <p class=\"more\"><a href=\"/archive.html\">Voir tous les articles →</a></p>
        </section>

        {{content}}
    </main>

    <footer class=\"site-footer\">
        <div class=\"container\">
            <p>&copy; {{year}} {{author}}</p>
        </div>
    </footer>
</body>
</html>")

;; ========================================
;; Configuration org-publish avec org-thtml
;; ========================================

(defun org-quickblog-setup-project ()
  "Configure le projet org-publish avec org-thtml."
  (setq org-publish-project-alist
        `(("blog-posts"
           :base-directory ,(expand-file-name "posts" org-quickblog-base-directory)
           :root-directory ,org-quickblog-base-directory
           :recursive t
           :base-extension "org"
           :publishing-directory ,(expand-file-name "posts" org-quickblog-publish-directory)
           :exclude "^sitemap\\.inc"
           ;; Options org-thtml
           :html-template ,(templated-html-load-template
                           (expand-file-name "templates/post.html"
                                           org-quickblog-base-directory))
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

          ("blog-index"
           :base-directory ,org-quickblog-base-directory
           :root-directory ,org-quickblog-base-directory
           :recursive nil
           :base-extension "org"
           :include ("index.org")
           :publishing-directory ,org-quickblog-publish-directory
           ;; Options org-thtml
           :html-template ,(templated-html-load-template
                           (expand-file-name "templates/index.html"
                                             org-quickblog-base-directory))
           :publishing-function org-quickblog-publish-to-html)

          ("blog-pages"
           :base-directory ,(expand-file-name "pages" org-quickblog-base-directory)
           :recursive nil
           :base-extension "org"
           :exclude "\\(posts\\|drafts\\)/.*"
           :publishing-directory ,org-quickblog-publish-directory

           ;; Options org-thtml
           :html-template ,(templated-html-load-template
                           (expand-file-name "templates/page.html"
                                           org-quickblog-base-directory))
           :publishing-function org-quickblog-publish-to-html

           ;; Options d'export
           :section-numbers nil
           :with-toc nil
           :with-date nil)

          ("blog-static"
           :base-directory ,org-quickblog-base-directory
           :publishing-directory ,org-quickblog-publish-directory
           :recursive t
           :exclude "\\(posts\\|drafts\\|templates\\|public\\).*"
           :base-extension "css\\|js\\|png\\|jpg\\|gif\\|pdf\\|ico\\|woff2\\|ttf"
           :publishing-function org-publish-attachment)

          ,(org-simple-rss-alist
            "blog-rss"
            :base-directory (expand-file-name "posts" org-quickblog-base-directory)
            :root-directory org-quickblog-base-directory
            :recursive t
            :base-extension "org"
            :publishing-directory org-quickblog-publish-directory
            :exclude "^index\\.org"
            :rss-filename (concat org-quickblog-publish-directory "rss.xml")
            :rss-title org-quickblog-title
            :rss-description org-quickblog-description
            :rss-root org-quickblog-url
            :section-numbers nil
            :with-toc nil)


          ("blog" :components ( "blog-posts" "blog-index" "blog-pages" "blog-static" "blog-rss")))))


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
(defun org-quickblog-publish-to-html (plist filename pub-dir)
  "Fonction de publication qui évite le bug deleted buffer."
  (let ((visiting (find-buffer-visiting filename)))
    (with-temp-buffer
      ;; Insérer le contenu du fichier
      (insert-file-contents filename)

      ;; Définir le mode org
      (org-mode)

      ;; Exporter vers HTML
      (let* ((org-inhibit-startup t)
             (org-export-babel-evaluate nil) ; Ne pas évaluer le code
             (content (org-export-as 'html nil nil t nil)))

        ;; Appliquer le template
        (let ((template (plist-get plist :html-template)))
          (if template
              (let* ((info (org-combine-plists
                            `(:title ,(org-get-title)
                                     :date ,(org-publish-find-date filename plist)
                                     :author ,(or (org-publish-find-property filename :author plist)
                                                  org-quickblog-author)
                                     :content ,content
                                     :input-file ,filename)
                            plist))
                     (html (funcall template content info)))

                ;; Écrire le fichier HTML
                (let ((output-file (expand-file-name
                                   (concat (file-name-sans-extension
                                           (file-name-nondirectory filename))
                                          ".html")
                                   pub-dir)))
                  (with-temp-file output-file
                    (insert html))
                  (message "Wrote %s" output-file)))

            ;; Sans template, utiliser la méthode standard
            (org-publish-org-to 'html filename ".html" plist pub-dir)))))))


;;;###autoload
(defun org-quickblog-create-templates ()
  "Crée les fichiers templates HTML."
  (interactive)
  (let ((template-dir (expand-file-name "templates" org-quickblog-base-directory)))
    ;; Template de footer
    (with-temp-file (expand-file-name "header.html" template-dir)
      (insert (org-quickblog-create-template-header)))

    ;; Template de footer
    (with-temp-file (expand-file-name "footer.html" template-dir)
      (insert (org-quickblog-create-template-footer)))

    ;; Template de base/page
    (with-temp-file (expand-file-name "page.html" template-dir)
      (insert (org-quickblog-create-template-base)))

    ;; Template pour les posts
    (with-temp-file (expand-file-name "post.html" template-dir)
      (insert (org-quickblog-create-template-post)))

    ;; Template pour l'index
    (with-temp-file (expand-file-name "index.html" template-dir)
      (insert (org-quickblog-create-template-index)))

    (message "Templates créés dans %s" template-dir)))

;;;###autoload
(defun org-quickblog-create-css ()
  "Crée les fichiers CSS de base."
  (interactive)
  (let ((css-dir (expand-file-name "css" org-quickblog-base-directory)))
    ;; CSS principal
    (with-temp-file (expand-file-name "style.css" css-dir)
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
    (with-temp-file (expand-file-name "code.css" css-dir)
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
(defun org-quickblog-create-sample-content ()
  "Crée du contenu d'exemple."
  (interactive)
  ;; Page d'accueil
  (with-temp-file (expand-file-name "index.org" org-quickblog-base-directory)
    (insert (format "#+TITLE: %s
#+DESCRIPTION: %s

* Bienvenue !

Bienvenue sur mon blog créé avec Emacs, Org-mode et org-thtml.

** Derniers articles

#+INCLUDE: \"sitemap.inc\"

" org-quickblog-title org-quickblog-description)))

  ;; Page À propos
  (with-temp-file (expand-file-name "pages/about.org" org-quickblog-base-directory)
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
    (with-temp-file post-file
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
- [[https://github.com/juanjosegarciaripoll/org-thtml][org-thtml]]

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
  (let* ((date (format-time-string "%Y-%m-%d"))
         (slug (downcase (replace-regexp-in-string "[^a-z0-9]+" "-" title)))
         (filename (format "%s-%s.org" date slug))
         (filepath (expand-file-name filename
                                     (expand-file-name "posts"
                                                      org-quickblog-base-directory))))
    (find-file filepath)
    (insert (format "#+TITLE: %s
#+DATE: %s
#+AUTHOR: %s
#+DESCRIPTION:
#+KEYWORDS:

* Introduction

" title date org-quickblog-author))
    (goto-char (point-max))))

;;;###autoload
(defun org-quickblog-publish ()
  "Publie le blog entier."
  (interactive)
  (org-quickblog-setup-project)
  (org-publish "blog" t)
  (message "Blog publié dans %s" org-quickblog-publish-directory))

;;;###autoload
(defun org-quickblog-init ()
  "Initialise le blog avec tous les fichiers nécessaires."
  (interactive)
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



;; Configuration au chargement
(org-quickblog-setup-project)

(provide 'org-quickblog)

;;; org-quickblog.el ends here
