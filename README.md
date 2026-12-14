# Snow Taxi

Jeu semi-horreur en 3D low poly (Godot 4.3). Vous êtes chauffeur de taxi dans une ville où il fait toujours nuit et où la neige ne s'arrête jamais. Cinq courses par nuit. Certains clients ne sont pas tout à fait... des clients.

## Lancer
1. Installer **Godot 4.3** (ou plus récent, version standard).
2. Ouvrir Godot → *Importer* → choisir `project.godot`.
3. F5 pour jouer.

## Contrôles
| Action | Clavier | Manette |
|---|---|---|
| Accélérer | Z (AZERTY) / W (QWERTY) / ↑ | Gâchette droite |
| Freiner / reculer | S / ↓ | Gâchette gauche |
| Freinage à fond (dérapage) | Espace | Gâchette gauche **enfoncée à fond** |
| Tourner | Q-D (AZERTY) / A-D / ← → | Stick gauche |
| Regarder (rétroviseur, banquette) | Souris | Stick droit |
| Répondre au client | 1 / 2 | LB / RB (ou croix ←/→) |
| Libérer la souris | Échap | |

La voiture tient la route. Elle ne glisse que si on freine à fond au-dessus d'environ 30 km/h.

## Structure
- `scripts/main.gd` : assemble la nuit (ville, taxi, courses, interface, son).
- `scripts/city.gd` : ville procédurale, adresses, lampadaires.
- `scripts/car.gd` + `car_physics.gd` : conduite et habitacle (vue intérieure, rétroviseur réel).
- `scripts/ride_manager.gd` : déroulement des courses (machine à états).
- `scripts/passengers.gd` : **les clients et leurs dialogues**. C'est ici qu'on ajoute des histoires.
- `scripts/atmosphere.gd` : nuit, brouillard volumétrique, neige.
- `scripts/hud.gd`, `scripts/audio.gd` : interface et sons générés (vent, moteur, radio).

## Tests
```
godot --headless --path . -s tests/run_tests.gd
```
