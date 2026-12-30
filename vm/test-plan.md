# Plan de validation sur deux VMs

Utiliser uniquement vos propres VMs isolées de laboratoire (Kali / Ubuntu), avec snapshots. Les résultats historiques présents dans la documentation initiale ne sont pas considérés comme des mesures effectuées par cette livraison.

## Scénarios

| Contrôle | VM-A durcie (attendu) | VM-B avec écarts de politique (attendu) |
|---|---|---|
| UID 0 / fichiers sensibles | OK | Selon configuration |
| SSH | Peu ou pas de WARN | WARN si paramètres concernés activés |
| Ports wildcard | Seulement ports attendus | WARN si port supplémentaire |
| Pare-feu | OK si politique restrictive détectée | WARN si pas de politique restrictive |
| Vérification sans privilèges | Certains UNVERIFIABLE | Certains UNVERIFIABLE |

Les fixtures automatisées fournissent déjà un système propre et un système risqué fictifs pour tester les 12 contrôles sans modifier votre VM hôte. Ne pas affaiblir un système connecté pour fabriquer une démonstration.

## Protocole de démonstration

1. Enregistrer les deux machines via SSH dans le dashboard. Vérifier les identités SSH et les connexions.
2. Exécuter un audit sur chacune avec les mêmes privilèges.
3. Pour une couverture privilégiée, exécuter le CLI avec sudo dans chaque VM de confiance, puis importer les rapports sous les machines correspondantes.
4. Dans Audit history, ouvrir les rapports, examiner les preuves et recommandations. Exporter Markdown, JSON ou imprimer en PDF.
5. Dans Compare, sélectionner les deux audits. Si une VM a été durcie, enregistrer aussi un audit avant et après de cette même VM.
6. Noter la date, l'OS, la version du scanner, le niveau de privilèges, les 12 résultats et les écarts. Ne pas interpréter UNVERIFIABLE comme OK.

## Livrables à joindre après validation réelle

- Rapport de VM-A et de VM-B avec preuves (versions éventuellement anonymisées pour diffusion).
- Captures du dashboard et de la comparaison.
- Sorties des tests normal et root sur vos VMs.
- Description des écarts et recommandations justifiées.

Aucun rapport réel d'une VM inaccessible n'est fourni ou inventé.

## v0.4.0 : validation optionnelle privilégiée

Suivre docs/privileged-audit.md sur VM1 et VM2. Tester le mode root local et SSH, contrôler la provenance et les privilèges dans l'historique. Puis lancer un audit standard plus récent et constater que le dernier audit complet reste accessible. Réimporter deux fois le même rapport JSON et vérifier qu'il apparaît une seule fois pour cette machine. Tester ensuite la désinstallation du helper : le mode privilégié doit afficher une erreur claire, sans rapport fictif ; le mode Standard reste utilisable.
