# LinuxGuard v0.4.0

Application d'audit de sécurité Linux en lecture seule : **Bash + Python + Angular**.

LinuxGuard inspecte les comptes, les permissions, SSH, les ports et le pare-feu ; il fournit des résultats argumentés, des recommandations, un score de politique, un historique et la comparaison de deux audits. Il n'applique aucune correction automatiquement.

## Démarrage rapide — Kali Linux

L'archive contient le frontend Angular déjà compilé. Pour utiliser l'application, Node.js n'est donc pas nécessaire. Il faut un système Linux, Bash, Python 3.10+ et les utilitaires standards. Pour les contrôles réseau et SSH, les commandes `ss` et `sshd` sont nécessaires ; un outil de pare-feu pris en charge améliore la couverture. Une commande manquante peut entraîner WARN ou UNVERIFIABLE selon le contrôle.

```bash
cd linuxguard
chmod +x start.sh auditor/linuxguard.sh
./start.sh
```

Ouvrir **http://127.0.0.1:8000** dans Firefox ou Chromium, depuis la VM Kali. Dans **Machines → Add machine**, saisir un nom, choisir **Local Linux machine**, puis cliquer sur **Standard audit**. Les résultats réels apparaissent dans Overview, Audit history et Compare.

Arrêter le serveur avec Ctrl+C. Ne jamais le démarrer avec sudo.

## Nouveautés v0.4.0

- Audit privilégié local et distant depuis le dashboard, après installation administrative facultative sur chaque cible.
- Dernier audit et dernier audit entièrement vérifié affichés séparément : un audit standard récent ne masque plus le dernier rapport complet.
- Couverture (contrôles vérifiés / 12), privilèges, dates de génération et d'enregistrement, filtre de privilèges dans l'historique.
- Réimportation des exports JSON (y compris les anciens exports v0.3.0) et détection des rapports identiques pour une même machine.
- Requêtes HTTP HEAD prises en charge.
- Base SQLite v0.3.0 réutilisable sans nouvelle migration de schéma.

Le score historique conserve la même formule. Un audit root peut encore avoir des contrôles UNVERIFIABLE ; « complet » signifie strictement zéro contrôle UNVERIFIABLE.

## Mise à jour depuis v0.3.0

1. Arrêter le serveur v0.3.0 (Ctrl+C).
2. Extraire la nouvelle archive dans un dossier séparé. Conserver l'ancien dossier comme sauvegarde.
3. Si vous souhaitez récupérer l'inventaire et les audits, copier **le dossier entier** output/backend de l'ancien projet dans output/backend du nouveau projet, serveur arrêté. Ne pas écraser une base de données déjà utilisée par la nouvelle version.
4. Lancer ./start.sh sans sudo. Ouvrir http://127.0.0.1:8000 et actualiser le navigateur (Ctrl+Shift+R).
5. Installer le helper optionnel si nécessaire, selon [l'audit privilégié](docs/privileged-audit.md).

La base existante est conservée. Les anciens rapports n'ont pas de date d'enregistrement si cette donnée n'était pas stockée. Les doublons historiques ne sont pas supprimés automatiquement.

## Architecture

```text
linuxguard/
├── auditor/                 # moteur Bash, 12 contrôles et tests
│   ├── linuxguard.sh
│   ├── lib/
│   ├── tests/
│   └── README.md
├── backend/                 # API Python standard + SQLite
│   ├── server.py
│   └── test_server.py
├── frontend/                # dashboard Angular, sources et build livré
│   ├── src/
│   └── dist/frontend/browser/
├── docs/                    # catalogue, API, décisions, exemples
├── vm/test-plan.md          # protocole de validation sur deux VMs
├── scripts/                 # tests, installation et retrait du helper privilégié
└── start.sh
```

Le navigateur appelle l'API HTTP locale. Le backend exécute réellement l'auditeur, valide ses résultats, calcule le score et enregistre les machines et les audits dans `output/backend/linuxguard.sqlite3`. Aucun résultat simulé n'est généré par le dashboard. Les données de démonstration sont uniquement des fixtures explicitement identifiées.

## Audit local en CLI

```bash
./auditor/linuxguard.sh
sudo ./auditor/linuxguard.sh
```

Chaque exécution sans option crée un dossier `output/audit_<UTC>_<suffixe>/report.json`. Pour obtenir un résultat complet, exécuter **uniquement le script d'audit** avec sudo depuis un dossier de projet de confiance. Importer ensuite son `report.json` dans la machine correspondante via le bouton **Import** du dashboard. Le backend lui-même doit toujours démarrer sans sudo.

```bash
./auditor/linuxguard.sh --output ./output/test-local
python3 -m json.tool output/test-local/report.json
```

Une option `--output` explicite conserve le comportement d'écrasement de son rapport. Utiliser un dossier privé dédié. Les rapports de CLI et les audits stockés par l'API sont deux historiques distincts : le bouton Import relie les deux.

## Audit SSH (autres VMs)

Préconditions : VM Linux autorisée, accès réseau, serveur SSH configuré pour une connexion par clé, compte non privilégié, Bash et tar distants. Depuis Kali, vérifier d'abord manuellement la connexion et l'identité de l'hôte :

```bash
ssh -p 22 utilisateur@ADRESSE_VM
```

Vérifier l'empreinte de la clé d'hôte auprès de l'administrateur ou sur la console de la VM avant de l'accepter. Ne pas désactiver la vérification. La clé doit être accessible au backend via l'agent SSH ou un fichier situé sous `~/.ssh/`. Un fichier chiffré nécessite un agent déjà chargé. Aucun mot de passe ni clé privée ne doit être collé dans l'application.

Dans **Machines → Add machine → Remote VM over SSH**, renseigner le nom, l'adresse joignable de la VM depuis Kali, l'utilisateur, le port et éventuellement le chemin Linux de la clé. Cliquer sur **Test SSH**, puis **Standard audit**. Le backend transmet les scripts Bash dans un répertoire temporaire distant, exécute le scanner sans sudo, récupère le JSON et supprime ce répertoire. Si l'audit échoue, aucun résultat artificiel n'est enregistré. Une interruption brutale peut laisser un dossier temporaire distant, à supprimer manuellement.

Pour lancer un audit privilégié directement, installer d'abord sur **chaque VM cible**, depuis une copie vérifiée de la v0.4.0 :

```bash
sudo ./scripts/install-privileged.sh kali
```

Remplacer kali par le compte local ou SSH effectivement utilisé. Ensuite, cliquer **Privileged audit** sur la machine correspondante et confirmer. Le backend exécute seulement le helper installé, sans transférer l'auditeur en mode privilégié et sans mot de passe sudo enregistré. Voir [installation, vérification et désinstallation](docs/privileged-audit.md).
Le mode Standard et l'importation manuelle restent utilisables sans installer le helper.

## Développement (VSCodium)

Modifier les sources dans `frontend/src/`, `backend/` et `auditor/`. Node.js 24 LTS avec npm est recommandé pour ce projet Angular.

```bash
cd frontend
npm ci
npm run build
cd ..
./start.sh
```

Pour le rechargement à chaud : lancer le backend (`python3 backend/server.py`) dans un terminal, puis `cd frontend && npm start` dans un autre. Ouvrir http://127.0.0.1:4200 ; le proxy Angular transmet /api au backend.

## Tests

```bash
bash auditor/tests/run_tests.sh
sudo bash auditor/tests/run_tests.sh
python3 -m unittest backend.test_server -v
cd frontend
npm ci
npm test -- --watch=false
npm run build
```

Les fixtures n'effectuent aucune modification des fichiers système réels. Les contrôles réseau et pare-feu sont simulés par des commandes contrôlées pendant les tests. Les tests backend couvrent l'API, l'exécution locale, la persistance SQLite, la validation des rapports et la construction de la commande SSH ; ils ne remplacent pas un test SSH sur deux vraies VMs.

## Résultats et limites

- 12 contrôles, quatre modules, trois états : OK, WARN, UNVERIFIABLE.
- Recommandations classées par risque dans le rapport détaillé et l'export Markdown ; export JSON réimportable et impression PDF via le navigateur.
- Les changements vers/depuis UNVERIFIABLE sont des changements de vérification, pas une preuve de durcissement.
- Les audits SSH évaluent la configuration globale, pas toutes les règles conditionnelles Match ni l'état du processus déjà démarré.
- NET-001 inspecte des liaisons wildcard ; un port détecté ne garantit pas sa joignabilité.
- Les règles pare-feu sont des heuristiques, pas une preuve de filtrage complet. La portée SUID est limitée et l'appartenance à un paquet ne garantit pas l'intégrité du fichier.
- Le score ne garantit pas la sécurité de la machine.
- L'API écoute uniquement sur loopback. Elle est destinée à un laboratoire monoposte, pas à un service multi-utilisateurs ou exposé sur Internet. Ne pas la rendre publique.
- Les données précédemment simulées par le frontend ne sont pas migrées.
- Les rapports contiennent des informations potentiellement sensibles. Ne pas publier `output/` ni les clés SSH dans Git.

## Documentation

- [Auditeur](auditor/README.md)
- [Catalogue des contrôles](docs/controls.md)
- [Audit privilégié (installation sur VM1 et VM2)](docs/privileged-audit.md)
- [API et architecture](docs/api.md)
- [Recommandations](docs/recommendations.md)
- [Validation VM](vm/test-plan.md)
- [Bilan des tests](docs/validation.md)
