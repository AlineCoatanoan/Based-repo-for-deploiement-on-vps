#!/usr/bin/env bash
set -euo pipefail

main() {

cd "$(dirname "$0")"

# Échoue si .env est absent :
if [ ! -f .env ]; then
  echo "ERREUR : fichier .env absent. Lancer : cp .env.example .env, puis remplir les valeurs."
  exit 1
fi

# Met le code à jour depuis la branche main, sans écraser de travail local :
# si un fichier du projet a été modifié sur le serveur, on s'arrête et on le montre.
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "ERREUR : des fichiers ont été modifiés directement sur le serveur :"
  git status --short --untracked-files=no
  exit 1
fi

# --ff-only : refuse la mise à jour si le serveur et GitHub ont divergé.
git checkout main
git pull --ff-only origin main

# Reconstruit et relance les containers sans arrêter les autres containers du serveur.
docker compose build

# Relance les containers de ce projet uniquement :
# les autres containers du serveur ne sont pas touchés.
docker compose up -d

# Prend en compte une modification de default.conf :
# Docker ne voit pas que ce fichier a changé, donc on recrée le container nginx.
docker compose up -d --force-recreate nginx

# Vérifie que l'application répond : on essaie 30 fois, toutes les 2 secondes,
# car l'API met un peu de temps à démarrer.
echo "Vérification de l'application..."
reponse_ok=non
for essai in $(seq 1 30); do
  if curl -fs -o /dev/null http://127.0.0.1:7700/categories; then
    reponse_ok=oui
    break
  fi
  sleep 2
done

# Si elle ne répond toujours pas : on affiche les logs utiles et on sort en erreur.
if [ "$reponse_ok" = non ]; then
  echo "ERREUR : l'application ne répond pas."
  docker compose ps
  docker compose logs --tail=50 api nginx
  exit 1
fi

# Nettoie les images orphelines (les anciennes versions devenues inutiles).
# Ne touche pas aux volumes, donc pas à la base de données.
docker image prune -f

echo "Déploiement réussi."

}

main "$@"
exit