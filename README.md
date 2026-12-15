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
| Autoradio (Radio Nocturne → Fréquence perdue → arrêt) | T | Croix ↑ |
| Chauffage / désembuage (0 → 1 → 2 → 3 → 0) | H | Croix ↓ |
| Descendre / monter dans le taxi (à l'arrêt) | F | B |
| Marcher (à pied) | Z-Q-S-D (AZERTY) / W-A-S-D / flèches | Stick gauche |
| Courir (à pied) | Maj | L3 (clic du stick gauche) |
| Libérer la souris | Échap | |

La voiture tient la route. Elle ne glisse que si on freine à fond au-dessus d'environ 30 km/h.

## Neige et vent
- Le vent alterne accalmies et rafales : pendant les rafales, la neige tombe en biais.
- La neige se dépose sur le pare-brise, les vitres latérales, la lunette arrière (visible dans le rétroviseur) et le capot. La vitre exposée au vent se couvre plus vite.
- Garé moteur coupé, tout se recouvre peu à peu (environ 40 s pour tout boucher). Moteur coupé, les phares sont éteints.
- Moteur allumé, le capot chaud fait fondre la neige. Au-dessus de ~30 km/h, le vent de la course dégage le capot et les vitres latérales.
- Les essuie-glaces (moteur allumé uniquement) nettoient la zone qu'ils balaient ; la neige reste dans les coins.
- Réglages : `scripts/snow_cover.gd` (vitesses d'accumulation), `scripts/weather.gd` (vent).

## À pied
- À l'arrêt (moins de ~4 km/h), **F / B** fait descendre : on tourne la tête, la main gauche gantée tire la poignée intérieure, la portière s'ouvre (le plafonnier s'allume), on sort en se baissant, puis la main droite claque la portière.
- À pied, la vue reste à la première personne : en baissant les yeux, on voit ses jambes et ses bottes ; elles bougent quand on marche, avec des pas qui crissent dans la neige.
- Pour remonter, se placer devant la portière conducteur (le message « F / B : monter dans le taxi » apparaît) : la main droite saisit la poignée extérieure, on ouvre, on s'assoit, la main gauche referme par la tirette.
- Taxi abandonné : frein à main serré, moteur et radio qui continuent (étouffés). Les clients ne montent et ne descendent que si le chauffeur est au volant.
- Impossible de descendre si un mur, une haie ou une voiture bloque la portière.
- Les quatre portières s'ouvrent : à pied, devant la poignée d'une autre portière, **F / B** l'ouvre ou la ferme (« F / B : ouvrir la portière »). Elles se referment d'elles-mêmes dès que le taxi roule.
- Le client monte et descend par la portière arrière droite : on la voit s'ouvrir, on l'entend claquer.

## Habitacle, radio et chauffage
- Tableau de bord rétroéclairé (s'éteint moteur coupé) : compteur 0-180 km/h et compte-tours 0-8 chiffrés, zone rouge, jauge d'essence, voyants nommés ; inscriptions lisibles sur l'autoradio et le chauffage (vitesse de ventilation allumée). Compteur, jauge d'essence, voyants (huile, batterie, phares, chauffage), volant 3 branches qui tourne, levier de vitesses, frein à main, sièges, banquette arrière, contre-portes avec manivelles, pare-soleil, plafonnier, désodorisant sapin.
- Autoradio (moteur allumé seulement) : **94.7 Radio Nocturne** (musique calme) et **107.3 Fréquence perdue** (parasites, balayages, bips). L'écran se brouille quand il se passe quelque chose d'étrange.
- Radio CB du central (« CANAL 14 ») séparée de l'autoradio : son voyant clignote à chaque appel.
- Buée : les vitres s'embuent peu à peu (deux fois plus vite avec un passager). Le chauffage (3 vitesses, voyants et bruit de soufflerie) l'enlève et dégivre aussi le pare-brise.
- Taximètre : prise en charge 3,10 €, 1,25 €/km, 0,60 €/min à l'arrêt ; affiche LIBRE / OCCUPÉ.
- Boussole GPS sur le tableau de bord qui pointe vers la destination.
- Réglages : `scripts/car_cabin.gd` (modèle), `scripts/climate.gd`, `scripts/car_radio.gd`, `scripts/taximeter.gd`.

## Le taxi (modèle Blender)
- Carrosserie de berline années 80 modélisée dans Blender par script : `tools/blender/build_taxi.py` → `models/taxi.glb` (~26 000 triangles). Caisse « loftée » puis lissée, pavillon avec ouvertures de vitres arrondies, roues et enjoliveurs tournés, pare-chocs chromés enveloppants, calandre, doubles phares ronds, feux arrière, damier, lanterne TAXI, plaques « TX 042 ».
- Nœuds utilisés par le jeu : `DriverDoor`, `DoorFR`, `DoorRL`, `DoorRR` (origine à la charnière ; chacune emporte sa tôle, le cadre de sa vitre, sa vitre, sa poignée et son damier), `Wheel_FL/FR/RL/RR` (tournent avec la vitesse, les roues avant braquent).
- Le pare-brise et la vitre de la portière restent ceux du jeu (neige, buée, essuie-glaces). L'habitacle reste construit dans `car_cabin.gd`.
- Régénérer (Blender 4, `python3-numpy` pour l'export glTF) :
```
blender -b -P tools/blender/build_taxi.py -- models/taxi.glb [dossier_apercus]
```
  puis rouvrir le projet dans Godot pour réimporter.

## Structure
- `scripts/main.gd` : assemble la nuit (ville, taxi, courses, interface, son).
- `scripts/city.gd` : quartier pavillonnaire procédural (pavillons, jardins, sapins), adresses, lampadaires.
- `scripts/car.gd` + `car_physics.gd` : conduite, phares, rétroviseur réel, neige sur la voiture.
- `scripts/car_cabin.gd` : habitacle, intégration du modèle Blender (portière conducteur mobile), animations du tableau de bord.
- `scripts/player.gd` + `door_rules.gd` : le chauffeur à pied (jambes, mains, séquences pour monter / descendre).
- `scripts/ride_manager.gd` : déroulement des courses (machine à états).
- `scripts/passengers.gd` : **les clients et leurs dialogues**. C'est ici qu'on ajoute des histoires.
- `scripts/atmosphere.gd` : nuit, brouillard volumétrique, neige.
- `scripts/hud.gd`, `scripts/audio.gd` : interface et sons générés (vent, moteur, radio).

## Tests
```
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/play_walk.gd     # descendre, marcher, remonter, en temps réel
xvfb-run godot --path . -s tests/screenshot_taxi.gd -- <dossier>   # le taxi vu de dehors
```
