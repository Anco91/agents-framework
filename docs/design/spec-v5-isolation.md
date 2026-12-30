# M5 — Isolation optionnelle des sessions

## Contexte

Les clones de la factory isolent le contenu Git mais pas les processus. Le worker ne doit
pas disposer des holdouts, journaux de contrôle ni des identifiants de publication sur l'hôte.
Réutiliser Docker, sans développer de sandbox maison.

## Critères d'acceptation

- Un wrapper optionnel exécute un adaptateur CLI dans une image préparée et approuvée par
  l'opérateur. Aucun changement de comportement des commandes existantes.
- Monter uniquement le clone courant en lecture/écriture ; pas de home hôte, socket Docker,
  dossier de contrôle ou clés Git. Ne pas monter un dépôt lié à un autre gitdir.
- Image locale (pas de pull automatique), UID/GID non-root, rootfs en lecture seule,
  tmpfs pour HOME, sans capabilities et avec no-new-privileges. Limites de ressources explicites.
- Réseau désactivé par défaut ; réseau Docker dédié ou bridge explicite pour l'inférence.
  Ne pas autoriser host/container networking. Pas de filtrage fin d'egress promis.
- Transmettre seulement les métadonnées du rôle et les secrets explicitement sélectionnés
  par l'opérateur (variables d'API) ; refuser les identifiants GitHub et variables sensibles.
- Préserver stdin et le code de sortie. Aucun eval, aucun escalade de permission automatique.

## Vérification

Stub Docker : vérifier arguments, limites, montage, absence de secrets hérités, refus
des configurations dangereuses et propagation de statut. Le vrai runtime Docker, la
construction de l'image avec dépendances natives et les tests d'isolation adversariaux
sont des validations à effectuer sur l'hôte cible. Docker n'est pas une garantie absolue
contre les évasions ou les secrets volontairement transmis.
