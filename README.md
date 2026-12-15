# Snow Taxi

Jeu semi-horreur en 3D low poly (Godot 4.3). Vous êtes chauffeur de taxi dans un quartier pavillonnaire où il fait toujours nuit et où la neige ne s'arrête jamais. Cinq courses par nuit. Certains clients ne sont pas tout à fait... des clients.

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
| Moteur (marche / arrêt) | E | Y |
| Essuie-glaces (marche / arrêt) | R | X |
| Libérer la souris | Échap | |

La voiture tient la route. Elle ne glisse que si on freine à fond au-dessus d'environ 30 km/h.

## Neige et vent
- Le vent alterne accalmies et rafales : pendant les rafales, la neige tombe en biais.
- La neige se dépose sur le pare-brise, les vitres latérales, la lunette arrière (visible dans le rétroviseur) et le capot. La vitre exposée au vent se couvre plus vite.
- Garé moteur coupé, tout se recouvre peu à peu (environ 40 s pour tout boucher). Moteur coupé, les phares sont éteints.
- Moteur allumé, le capot chaud fait fondre la neige. Au-dessus de ~30 km/h, le vent de la course dégage le capot et les vitres latérales.
- Les essuie-glaces (moteur allumé uniquement) nettoient la zone qu'ils balaient ; la neige reste dans les coins.
- Réglages : `scripts/snow_cover.gd` (vitesses d'accumulation), `scripts/weather.gd` (vent).

## Structure
- `scripts/main.gd` : assemble la nuit (ville, taxi, courses, interface, son).
- `scripts/city.gd` : quartier pavillonnaire procédural (pavillons, jardins, sapins), adresses, lampadaires.
- `scripts/car.gd` + `car_physics.gd` : conduite et habitacle (vue intérieure, rétroviseur réel).
- `scripts/ride_manager.gd` : déroulement des courses (machine à états).
- `scripts/passengers.gd` : **les clients et leurs dialogues**. C'est ici qu'on ajoute des histoires.
- `scripts/atmosphere.gd` : nuit, brouillard volumétrique, neige.
- `scripts/hud.gd`, `scripts/audio.gd` : interface et sons générés (vent, moteur, radio).

## Tests
```
godot --headless --path . -s tests/run_tests.gd
```
