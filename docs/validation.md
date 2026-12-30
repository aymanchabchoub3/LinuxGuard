# Bilan de validation v0.4.0

Tests réalisés dans l'environnement de construction, en tant qu'utilisateur normal :

| Vérification | Résultat |
|---|---|
| Syntaxe des scripts Bash auditeur et installation | OK |
| Tests auditeur, utilisateur normal | 63 assertions passées |
| Tests auditeur, branche de privilèges simulée (commande id mockée uniquement pour les fixtures) | 63 assertions passées |
| Tests backend Python / HTTP | 20 passés |
| Tests frontend Angular | 17 passés |
| Build Angular de production | Réussi |

Les tests Python couvrent notamment l'exécution de l'auditeur standard réel, les requêtes HTTP HEAD, l'API, la persistance SQLite, la validation des anciens rapports et la déduplication des imports. Les chemins privilégiés local et SSH sont testés au niveau des appels de processus simulés : commande fixe, absence d'archive en mode privilégié, validation de la version et des privilèges, absence de bascule silencieuse vers un audit standard. Un test vérifie que le helper refuse des arguments. Les tests frontend vérifient le mode demandé, l'absence d'entrée dupliquée et la conservation du dernier audit entièrement vérifié.

**À valider sur Kali** : l'environnement de construction n'a pas de sudo/visudo utilisable et n'accède pas aux VMs. L'installateur root et sudoers, la vraie exécution privilégiée locale et distante, le comportement de l'interface dans Firefox/Chromium et l'ensemble du parcours de bout en bout n'ont donc pas été testés sur ces VMs. Suivre docs/privileged-audit.md et vm/test-plan.md. Les résultats du dashboard ne sont pas simulés.

Les deux exemples de docs/examples sont des fixtures de test clairement étiquetées ; ils ne représentent pas de vrais audits de VMs. Les rapports, clés SSH et bases de données des utilisateurs sont exclus de l'archive.
