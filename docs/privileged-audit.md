# Audit privilégié — installation facultative (v0.4.0)

Le dashboard et Python restent non privilégiés. Un administrateur installe une copie vérifiée et non modifiable par l'utilisateur de l'auditeur sur la machine à examiner.

Le helper installé utilise un chemin fixe, un environnement nettoyé, un répertoire temporaire privé, un délai maximal et aucun argument. Il retourne le JSON sur stdout, les messages de diagnostic sur stderr. L'API n'envoie jamais de scripts à exécuter en root. Le mode Standard demeure indépendant.

## VM1 : audit local

Dans la copie v0.4.0, examiner les scripts avant d'approuver une installation root :

```bash
cd ~/linuxguard
cat scripts/install-privileged.sh scripts/privileged-audit.sh
sudo ./scripts/install-privileged.sh kali
```

Adapter le chemin si le projet est extrait ailleurs. Remplacer kali si le backend est lancé par un autre compte normal. Ne jamais exécuter l'installateur depuis une copie non fiable. Le compte administrateur doit valider cette autorisation : elle lui permet ainsi qu'aux programmes lancés sous ce compte de lire les résultats de l'audit privilégié sans saisir de mot de passe.

Vérifier **en tant que compte kali**, sans préfixer tout le terminal par sudo :

```bash
umask 077
sudo -k
sudo -n -- /opt/linuxguard-privileged-v040/run-audit > ~/linuxguard-test.json
python3 -c 'import json,pathlib; r=json.loads((pathlib.Path.home()/"linuxguard-test.json").read_text()); print(r["version"],r["privileges"],r["summary"])'
```

La version doit être 0.4.0 et les privilèges root ; les compteurs dépendent réellement de la machine.

L'installateur ne modifie ni SSH, ni les règles pare-feu. Il crée /opt/linuxguard-privileged-v040 (copie root:root) et /etc/sudoers.d/linuxguard-audit-v040 (mode 0440). Il vérifie la politique existante et le nouveau fragment avec visudo ; en cas d'erreur après création il retire les fichiers qu'il vient de créer. Si l'installation existe déjà, utiliser la désinstallation avant de réinstaller. Sous Kali standard, /etc/sudoers.d doit être inclus dans la politique sudoers ; si ce n'est pas le cas, demander à l'administrateur de vérifier sa configuration.

## VM2 : audit distant

Copier ou extraire la même archive v0.4.0 sur VM2 via le moyen déjà utilisé (dossier partagé VirtualBox, transfert autorisé ou copie de l'archive). Depuis la **console de VM2**, examiner les scripts puis exécuter la même installation pour le compte SSH kali :

```bash
cd ~/linuxguard
sudo ./scripts/install-privileged.sh kali
```

Conserver la configuration SSH par clé existante. Pas de connexion SSH root, pas de mot de passe ajouté au dashboard. Depuis VM1, tester avec la clé déjà créée :

```bash
ssh -i ~/.ssh/linuxguard_ed25519 kali@192.168.56.102 \
  'sudo -n -- /opt/linuxguard-privileged-v040/run-audit' > ~/linuxguard-vm2-test.json
python3 -c 'import json,pathlib; r=json.loads((pathlib.Path.home()/"linuxguard-vm2-test.json").read_text()); print(r["host"],r["version"],r["privileges"],r["summary"])'
```

Adapter l'adresse à la VM cible et vérifier l'identité SSH de l'hôte comme auparavant. Ne pas ignorer une erreur de clé d'hôte.

## Dashboard

1. Sur VM1, exécuter ./start.sh comme utilisateur normal.
2. Ouvrir Machines. Utiliser les machines enregistrées ou ajouter VM1 (Local) et VM2 (SSH) avec leurs paramètres vérifiés.
3. Cliquer Test local ou Test SSH, puis Privileged audit et confirmer.
4. Observer Audit history : source local/ssh, privilèges root, version 0.4.0, couverture et score.
5. Lancer ensuite Standard audit. Le dernier audit et le dernier audit complet seront affichés séparément si le rapport standard est incomplet.
6. En cas d'erreur du helper, vérifier son installation sur cette cible, le compte autorisé et le résultat du test sudo -n. Ne pas accorder NOPASSWD: ALL et ne pas lancer start.sh avec sudo.

### Vérifier la politique installée

```bash
sudo visudo -c
sudo cat /etc/sudoers.d/linuxguard-audit-v040
namei -l /opt/linuxguard-privileged-v040/run-audit
```

La règle ajoutée est limitée au compte choisi, à ce chemin exact et à zéro argument (les deux guillemets vides). NOSETENV n'autorise pas l'élargissement de l'environnement via SETENV. Les permissions existantes du compte ne sont pas retirées. Références : [sudoers(5), Debian](https://manpages.debian.org/bookworm/sudo/sudoers.5) et [visudo(8), Debian](https://manpages.debian.org/bookworm/sudo/visudo.8).

L'installation n'est pas une séparation complète des privilèges pour une application web multi-utilisateurs. Elle est destinée aux deux VMs autorisées du laboratoire, avec une confiance administrative dans l'auditeur, les exécutables et la configuration du système. Le serveur ne doit pas être exposé au réseau. Une interruption brutale peut laisser un dossier root temporaire /tmp/linuxguard-root.* à traiter par l'administrateur.

## Désinstaller

Sur chaque VM où le helper a été installé :

```bash
sudo ./scripts/uninstall-privileged.sh
```

Le fragment sudoers est retiré avant l'auditeur installé. La base, les rapports et les paramètres SSH restent inchangés. Les audits standard fonctionnent toujours. Si une installation manuelle précédente utilisait /opt/linuxguard-privileged, cette autre copie n'est pas modifiée ; vérifier les anciennes autorisations avec l'administrateur.
