# Diagnostic Wi-Fi

Scripts en lecture seule qui cherchent ce qui ralentit le Wi-Fi, depuis un ordinateur connecté au réseau.

| Système | Commande |
|---|---|
| Windows | `powershell -ExecutionPolicy Bypass -File .\wifi-diag.ps1` |
| macOS / Linux | `bash wifi-diag.sh` |

Ce qui est vérifié :

1. **Signal, bande (2,4 / 5 GHz), norme et débit de liaison** de la connexion actuelle
2. **Encombrement du canal** : nombre de réseaux voisins sur le même canal
3. **Ping vers le routeur et vers Internet** : indique si la lenteur vient du Wi-Fi ou du fournisseur d'accès
4. **Temps de résolution DNS**
5. **Nombre d'appareils** sur le réseau
6. **Programmes** de l'ordinateur qui ouvrent le plus de connexions

Le rapport se termine par une **SYNTHÈSE** des problèmes trouvés, et il est enregistré dans `wifi-rapport.txt`.

## À vérifier dans l'interface du routeur (souvent http://192.168.1.1 ou http://192.168.0.1)

- **Canal Wi-Fi** : choisissez le canal le moins utilisé que le script a relevé (1, 6 ou 11 en 2,4 GHz).
- **Largeur de canal** : 20 MHz en 2,4 GHz, 80 MHz en 5 GHz.
- **Appareils connectés / statistiques de trafic** : repérez ce qui consomme beaucoup (streaming, sauvegardes cloud, consoles, caméras).
- **Firmware** : installez les mises à jour.
- **Mode de compatibilité** : désactivez 802.11b/g si aucun vieil appareil n'en a besoin.
- **QoS** : activez-la si plusieurs personnes font du streaming ou du jeu en même temps.
- **Redémarrage** : le routeur tourne-t-il depuis des semaines sans redémarrer ?
