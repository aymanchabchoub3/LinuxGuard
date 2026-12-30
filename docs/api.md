# API LinuxGuard

Serveur de laboratoire : Python standard library, SQLite, HTTP JSON. L'API et le build Angular sont servis sur la même origine locale. En développement, le proxy Angular redirige les requêtes. Les requêtes POST/DELETE nécessitent `X-LinuxGuard: 1`; les corps JSON utilisent `Content-Type: application/json`. Le serveur refuse les origines non autorisées et les noms d'hôtes autres que localhost/127.0.0.1.

| Méthode | Endpoint | Action |
|---|---|---|
| GET / HEAD | /api/health | Vérification du serveur |
| GET | /api/state | Inventaire et historique |
| POST | /api/machines | Enregistrer une machine |
| DELETE | /api/machines/:id | Supprimer la machine mais conserver ses audits |
| POST | /api/machines/:id/test | Tester l'accès local / SSH |
| POST | /api/machines/:id/audit | Exécuter l'audit et stocker le résultat (mode standard ou privilégié) |
| POST | /api/machines/:id/import | Importer un rapport CLI ou un export JSON compatible ; retourne le rapport existant si identique |
| DELETE | /api/history | Supprimer les rapports de la base |
 
Exemple enregistrement local :

```bash
curl -X POST http://127.0.0.1:8000/api/machines \
  -H 'Content-Type: application/json' -H 'X-LinuxGuard: 1' \
  -d '{"name":"Kali","mode":"local"}'
```

Pour SSH, ajouter `host`, `port`, `username` et éventuellement `keyPath`.
Le serveur crée les UUID. Un rapport contient les métadonnées de la cible, sa provenance, les 12 résultats, les compteurs recalculés et le score. Le frontend reçoit des erreurs HTTP en JSON (`error`), et ne crée pas de faux résultats.

## Flux

1. Le dashboard envoie l'identifiant de la machine.
2. Le backend récupère les paramètres enregistrés, exécute un processus local ou SSH.
3. SSH vérifie l'identité de l'hôte, utilise un compte non privilégié et un script distant fixe ; aucun champ du navigateur ne devient une commande shell.
4. Le rapport doit contenir tous les contrôles uniques et des statuts valides.
5. Le backend calcule le score, enregistre la ligne SQLite, renvoie le modèle au frontend.
6. Le dashboard affiche les résultats, les exports et la comparaison.

L'API autorise deux audits simultanés au maximum et applique un délai d'exécution. La base se trouve par défaut sous output/backend, avec des permissions privées. Le modèle de sécurité est celui d'une application locale, contrôlée par son utilisateur. Les rapports importés sont validés structurellement, mais leur provenance ou leur authenticité ne sont pas attestées cryptographiquement.

## Audit privilégié et imports v0.4.0

```json
{"mode":"privileged"}
```

Envoyer ce corps JSON à POST /api/machines/:id/audit. Sans corps, le mode standard est conservé pour les clients v0.3.0. Aucun chemin de commande, argument root, mot de passe ou environnement n'est accepté dans le corps. Le mode privilégié local lance exactement sudo -n -- /opt/linuxguard-privileged-v040/run-audit ; en SSH le même appel fixe est effectué sur la cible. L'installation administrative préalable est obligatoire. Si le helper échoue, aucun audit de remplacement n'est produit.

Le serveur exige que le rapport privilégié annonce root et la version 0.4.0. Il normalise aussi les résultats. Les métadonnées auditMode et storedAt (UTC) sont ajoutées uniquement aux nouveaux enregistrements. date reste l'instant de génération. Les routes et tables SQLite sont compatibles avec les anciennes données.

Les exports JSON du dashboard v0.3.0 sont également reconnus et normalisés. Le score fourni par le fichier est ignoré et recalculé.

Un import compare les métadonnées stables et les contrôles (ordre indépendant) de la même machine et du même instant de génération. En cas d'égalité, HTTP 200 avec duplicate:true renvoie l'enregistrement existant ; sinon HTTP 201 crée un rapport. Les rapports similaires mais différents ne sont pas fusionnés. Aucun doublon déjà présent n'est supprimé automatiquement.

Les rapports importés, même lorsqu'ils indiquent root, restent des déclarations non authentifiées cryptographiquement.
