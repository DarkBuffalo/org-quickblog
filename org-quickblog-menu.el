;;; org-quickblog-menu.el --- Transient menu for Quickblog -*- lexical-binding: t; -*-

;;; Commentary:
;; A grouped command menu for the Quickblog dashboard.

;;; Code:

(require 'transient)
(require 'org-quickblog)

(defun org-quickblog--menu-header ()
  "Describe the current blog and dashboard filters."
  (let ((state org-quickblog--ui-state))
    (format "%s  %s\n%s  %s    %s  %s"
            (propertize "Blog" 'face 'transient-heading)
            (propertize org-quickblog-title 'face 'transient-value)
            (propertize "Tri" 'face 'transient-heading)
            (or (plist-get state :sort-method) org-quickblog-sort-method)
            (propertize "État" 'face 'transient-heading)
            (pcase (plist-get state :filter-draft)
              ('draft "brouillons") ('ready "prêts") (_ "tous")))))

(transient-define-prefix org-quickblog--menu ()
  "Show Quickblog commands grouped by task."
  [:description org-quickblog--menu-header
   ["Articles"
    ("n" "Nouveau" org-quickblog-new-post-ui)
    ("e" "Ouvrir" org-quickblog-open-post)
    ("d" "Supprimer" org-quickblog-delete-post)
    ("g" "Actualiser" org-quickblog-refresh :transient t)
    ("?" "Aide" org-quickblog-help)]
   ["Navigation"
    ("j" "Article suivant" org-quickblog-next-post :transient t)
    ("k" "Article précédent" org-quickblog-previous-post :transient t)
    ("/" "Rechercher" org-quickblog-search)
    ("f" "Filtrer par tag" org-quickblog-filter-by-tag)]
   ["Affichage"
    ("s" "Changer le tri" org-quickblog-sort-cycle :transient t)
    ("S" "Inverser le tri" org-quickblog-toggle-sort-order :transient t)
    ("D" "Filtrer les brouillons" org-quickblog-filter-drafts :transient t)
    ("F" "Effacer les filtres" org-quickblog-clear-filters :transient t)]
   ["Site"
    ("i" "Modifier l’accueil" org-quickblog-open-index)
    ("G" "Créer le workflow GitHub" org-quickblog-create-github-workflow)
    (";" "Choisir un blog" org-quickblog-select-blog)
    ("p" "Prévisualisation locale" org-quickblog-preview-start)
    ("P" "Publier" org-quickblog-publish-site)
    ("b" "Construire" org-quickblog-build-only)
    ("L" "Vérifier l’accessibilité" org-quickblog-lint)
    ("M" "Choisir le style" org-quickblog-select-menu-style)
    ("q" "Fermer" transient-quit-one)]])

;;;###autoload
(defun org-quickblog-menu ()
  "Open the Quickblog dashboard and show its Transient menu."
  (interactive)
  (unless (derived-mode-p 'org-quickblog-mode)
    (org-quickblog t))
  (org-quickblog--menu))

(provide 'org-quickblog-menu)
;;; org-quickblog-menu.el ends here
