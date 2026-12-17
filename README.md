# Snow Taxi

Jeu semi-horreur en 3D low poly (Godot 4.3). Vous êtes chauffeur de taxi dans un quartier pavillonnaire où il fait toujours nuit et où la neige ne s'arrête jamais. Cinq courses par nuit. Certains clients ne sont pas tout à fait... des clients.

## Lancer
1. Installer **Godot 4.3** (ou plus récent, version standard).
2. Ouvrir Godot → *Importer* → choisir `project.godot`.
3. F5 pour jouer.

## Jouer dans le navigateur (téléphone ou ordinateur)
**En ligne : https://nyrco.github.io/Snow-Taxi/** (branche `gh-pages`).

Le jeu s'exporte pour le web (rendu Compatibilité / WebGL 2, sans threads : aucun en-tête serveur spécial requis).
```
godot --headless --path . --export-release "Web" build/web/index.html
cd build/web && python3 -m http.server 8000      # puis http://localhost:8000
```
Pour le mettre en ligne : copier le contenu de `build/web` sur n'importe quel hébergement statique
(branche `gh-pages` + GitHub Pages, ou itch.io avec le zip de `build/web` en « jeu HTML »).

Sur téléphone (tenir l'appareil à l'horizontale), des **commandes tactiles** apparaissent :
| Bouton | Action |
|---|---|
| Joystick gauche | Volant (en voiture) / marcher (à pied) |
| GAZ / FREIN (maintenus) | Accélérer / freiner, reculer |
| F | Portière : descendre, monter, ouvrir capot et coffre, prendre / poser un objet |
| E · H · R · T | Moteur · chauffage · essuie-glaces · radio |
| 1 / 2 | Réponses aux clients (quand elles s'affichent) |
| » | Courir (à pied) |
| Glisser ailleurs sur l'écran | Regarder autour |
| Coins (en haut à droite) | Plein écran, à l'horizontale |

Le jeu est aussi installable (Chrome : menu ⋮ → *Ajouter à l'écran d'accueil* / *Installer l'appli*) :
lancé depuis l'icône, il s'ouvre directement en plein écran et à l'horizontale.

Dans le navigateur, le son (même synthé que `scripts/audio.gd`) tourne dans un AudioWorklet
(`scripts/web_audio.gd`) : il ne se coupe plus quand une image prend du retard.

Version navigateur allégée : pas de brouillard volumétrique, phares sans ombres, neige moins dense, objets de la ville fusionnés
(`scripts/mesh_batcher.gd`, par cases de 16 m) et dessinés jusqu'à 55 m (le brouillard cache le reste), maisons
simplifiées au-delà de 26 m. `project.godot` désactive aussi le découpage du culling
en tâches sur le web (`threaded_cull_minimum_instances.web`) : sans threads, Godot 4.3 n'affichait plus aucun
objet 3D au-delà d'environ 1000 instances.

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
| À pied : ouvrir une portière, le capot, le coffre ; prendre / poser / ranger un objet | F | B |
| Marcher (à pied) | Z-Q-S-D (AZERTY) / W-A-S-D / flèches | Stick gauche |
| Courir (à pied) | Maj | L3 (clic du stick gauche) |
| Libérer la souris | Échap | |

La voiture tient la route. Elle ne glisse que si on freine à fond au-dessus d'environ 30 km/h.

## Neige et vent
- Le vent alterne accalmies et rafales : pendant les rafales, la neige tombe en biais.
- La neige se dépose sur le pare-brise, les vitres latérales, la lunette arrière (visible dans le rétroviseur) et le capot. La vitre exposée au vent se couvre plus vite.
- Sans essuie-glaces, le pare-brise est **entièrement recouvert en 20 s à l'arrêt** (moteur allumé ou non, même chauffage à fond), et plus vite en roulant (~10 s à 30 km/h, ~7 s à 50 km/h). Seuls les essuie-glaces le dégagent.
- Garé moteur coupé, tout se recouvre peu à peu (environ 40 s pour tout boucher). Moteur coupé, les phares sont éteints.
- Moteur allumé, le capot chaud fait fondre la neige. Au-dessus de ~30 km/h, le vent de la course dégage le capot et les vitres latérales.
- Les essuie-glaces (moteur allumé uniquement), modernes et en tandem, balaient deux grands arcs qui se chevauchent : la neige part au passage du balai et reste dans les coins (`windshield_flakes.gd`).
- Même en roulant, des flocons isolés se posent sur le pare-brise (plus vite à grande vitesse), restent blancs plusieurs secondes (5 à 9 s de vie à 50 km/h, plus d'une minute à l'arrêt), puis fondent en gouttes ; le chauffage accélère la fonte, un coup d'essuie-glace les efface d'un coup.
- De près, les flocons qui tombent ne sont plus des disques : amas duveteux, étoiles à branches inégales, plaquettes, qui tournoient ; tout contre la caméra ils deviennent flous.
- Réglages : `scripts/snow_cover.gd` (vitesses d'accumulation), `scripts/weather.gd` (vent).

## À pied
- À l'arrêt (moins de ~4 km/h), **F / B** fait descendre : on tourne la tête, la main gauche gantée tire la poignée intérieure, la portière s'ouvre (le plafonnier s'allume), on sort en se baissant, puis la main droite claque la portière.
- À pied, la vue reste à la première personne : en baissant les yeux, on voit ses jambes et ses bottes ; elles bougent quand on marche, avec des pas qui crissent dans la neige.
- Pour remonter, se placer devant la portière conducteur (le message « F / B : monter dans le taxi » apparaît) : la main droite saisit la poignée extérieure, on ouvre, on s'assoit, la main gauche referme par la tirette.
- Taxi abandonné : frein à main serré, moteur et radio qui continuent (étouffés). Les clients ne montent et ne descendent que si le chauffeur est au volant.
- Impossible de descendre si un mur, une haie ou une voiture bloque la portière.
- Les quatre portières s'ouvrent : à pied, devant la poignée d'une autre portière, **F / B** l'ouvre ou la ferme (« F / B : ouvrir la portière »). Elles se referment d'elles-mêmes dès que le taxi roule.
- Le client monte et descend par la portière arrière droite : on la voit s'ouvrir, on l'entend claquer.
- **Capot et coffre** : devant la calandre ou derrière le pare-chocs, **F / B** les ouvre ou les ferme. Sous le capot : bloc moteur, radiateur, batterie, lave-glace ; dans le coffre : tapis et roue de secours. Une lampe s'allume dedans à l'ouverture. La neige du capot se lève avec lui ; capot et coffre se referment quand le taxi roule.
- **Coffre fonctionnel** : au dépôt, une valise, un jerrican, un colis et un sac de sel attendent derrière le taxi. En les regardant, **F / B** les prend (on les porte à deux mains, devant soi). Coffre ouvert et en se tenant derrière, **F / B** range l'objet porté (4 places, à côté de la roue de secours) ; ailleurs, il le pose au sol. Les objets rangés voyagent avec le taxi et peuvent être repris coffre ouvert. Mains pleines, on ne monte pas au volant : il faut d'abord poser ou ranger.

## Habitacle, radio et chauffage
- Tableau de bord rétroéclairé (s'éteint moteur coupé) : compteur 0-180 km/h et compte-tours 0-8 chiffrés, zone rouge, jauge d'essence, voyants nommés ; inscriptions lisibles sur l'autoradio et le chauffage (vitesse de ventilation allumée). Compteur, jauge d'essence, voyants (huile, batterie, phares, chauffage), volant 3 branches qui tourne, levier de vitesses, frein à main, sièges, banquette arrière, contre-portes avec manivelles, pare-soleil, plafonnier, désodorisant sapin.
- Autoradio (moteur allumé seulement) : **94.7 Radio Nocturne** (musique calme) et **107.3 Fréquence perdue** (parasites, balayages, bips). L'écran se brouille quand il se passe quelque chose d'étrange.
- Radio CB du central (« CANAL 14 ») séparée de l'autoradio : son voyant clignote à chaque appel.
- **Départ à froid** : la nuit commence moteur coupé et **pare-brise gelé** (givre opaque ; les essuie-glaces n'y peuvent rien). Il faut démarrer (**E / Y**) puis mettre le chauffage (**H / croix ↓**). Le moteur chauffe en ~20 s (jauge de température à droite du compte-tours, bleue puis orange) : l'air soufflé, froid au début, fond le givre de plus en plus vite, d'abord en bas devant les bouches de dégivrage. Chauffage à 3 : pare-brise dégagé en ~17 s ; à 1 : ~35 s. Indication à l'écran avec le pourcentage. Moteur coupé longtemps, le moteur refroidit et le givre revient.
- Buée : les vitres s'embuent peu à peu (deux fois plus vite avec un passager). Le chauffage (3 vitesses, voyants, bouton de dégivrage, volets qui vibrent et bruit de soufflerie) l'enlève, plus vite moteur chaud (il ne suffit pas contre la neige qui tombe : il faut les essuie-glaces).
- Taximètre : prise en charge 3,10 €, 1,25 €/km, 0,60 €/min à l'arrêt ; affiche LIBRE / OCCUPÉ.
- Boussole GPS sur le tableau de bord qui pointe vers la destination.
- Réglages : `scripts/car_cabin.gd` (modèle), `scripts/climate.gd`, `scripts/car_radio.gd`, `scripts/taximeter.gd`.

## La ville (modèles Blender)
- Kit généré par script : `tools/blender/build_city_kit.py` → `models/city_kit.glb`. Quatre pavillons (plain-pied à volets,
  maison à étage avec auvent, toit raide à lucarnes, pignon sur rue) et leurs miroirs : soubassement, bardage, planches
  d'angle et de rive, toit enneigé avec bourrelet et faîtage, stalactites, gouttières, cheminée, fenêtres encadrées avec
  appui enneigé, croisillons et volets, porte et marches, lampe de porche. Chacun existe aussi en version lointaine (LOD).
  Garage, lampadaire à crosse, deux sapins à étages enneigés, arbre mort, haie, palissade, boîte aux lettres, congère du
  chasse-neige, voiture garée sous la neige, tombes.
- Monuments : **église Sainte-Claire** (nef de pierre à contreforts, clocher-porche avec horloge, rosace, beffroi et
  flèche, vitraux éclairés de l'intérieur, muret enneigé), **école Jules-Ferry** (brique et pierre, avant-corps à fronton
  et horloge, clocheton, marquise, enseigne « ÉCOLE », grille sur muret, mât) et **Halte du Nord** (petite gare de bois,
  quai enneigé sous marquise à lambrequin, lampadaires de quai, banc, panneaux, voie ferrée).
- **Dépôt Central** (hangar à deux portes sectionnelles, enseigne jaune, pompe à essence d'époque), **clinique Saint-Gall**
  (crépi blanc, auvent des urgences, croix rouge en drapeau), **pharmacie de garde** (devanture, croix verte), **Café Lumen**
  (vitrines, store rayé, terrasse sous la neige), **Motel Borealis** (chambres sous coursive, réception, enseigne au néon
  sur mât) et **bar L'Ours Blanc** (maison de bois sombre, néon « BAR », enseigne pendue). Les néons éclairent la neige
  de leur couleur. Vues : `tests/screenshot_monuments.gd`.
- Les petites pièces partagent un seul matériau à couleurs de sommets ; le jeu remplace par nom le bardage (`Wall`,
  `shaders/siding.gdshader`, 6 teintes), la neige (`Snow`), portes et volets (palettes), peinture des voitures.
- Neige et chaussée : `shaders/snow_ground.gdshader` (diffus enveloppant, reflet doux vers les lampadaires, paillettes
  qui scintillent, ornières tassées plus brillantes dessinées par le shader). La chaussée et la neige des blocs sont en
  dalles pour que chaque morceau reçoive les lampadaires proches (rendu Compatibilité : 8 lumières par objet).
- Les lampadaires sont au bord du trottoir, tête 3 m au-dessus de la chaussée, en quinconce tous les 20 à 32 m.
- Régénérer : `blender -b -P tools/blender/build_city_kit.py -- models/city_kit.glb [dossier_apercus]`
- Captures de la rue : `xvfb-run godot --path . -s tests/screenshot_street.gd -- <dossier>`

## Le chauffeur (modèle Sculta)
- Bras et jambes modélisés avec [Sculta](https://github.com/wrong-nebula/sculta) (modeleur 3D sans interface, en Rust) par script : `tools/sculta/driver.sculta` → `models/driver.glb` (~9 300 triangles, construit en 0,2 s). Vêtements noirs : pantalon à revers et couture latérale, bas du manteau boutonné (on voit son ventre en baissant les yeux), manches. Bottes d'hiver en cuir à lacets croisés, semelle crantée, neige sur la pointe ; gants en cuir aux doigts repliés en prise.
- En baissant les yeux, la tête se penche et l'on voit le bout de ses bottes ; elles avancent tour à tour en marchant.
```
npx -y sculta-3d eval --strict --scene tools/sculta/driver.sculta --out models/driver.glb
npx -y sculta-3d render --scene --view iso tools/sculta/driver.sculta -o apercu.png   # aperçu
```

## Le taxi (modèle Blender)
- Carrosserie de berline années 80 modélisée dans Blender par script : `tools/blender/build_taxi.py` → `models/taxi.glb` (~26 000 triangles). Caisse « loftée » puis lissée, pavillon avec ouvertures de vitres arrondies, roues et enjoliveurs tournés, pare-chocs chromés enveloppants, calandre, doubles phares ronds, feux arrière, damier, lanterne TAXI, plaques « TX 042 ».
- Nœuds utilisés par le jeu : `DriverDoor`, `DoorFR`, `DoorRL`, `DoorRR` (origine à la charnière ; chacune emporte sa tôle, le cadre de sa vitre, sa vitre, sa poignée et son damier), `Hood`, `Trunk` (capot et coffre : tôle qui suit la carrosserie, origine à la charnière), `Wheel_FL/FR/RL/RR` (tournent avec la vitesse, les roues avant braquent).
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
- `scripts/player.gd` + `door_rules.gd` : le chauffeur à pied (jambes, mains, séquences pour monter / descendre), portières, capot et coffre.
- `scripts/trunk_storage.gd` + `carry_item.gd` : le coffre (emplacements) et les objets qu'on porte.
- `scripts/climate.gd` + `shaders/frost.gdshader` : chauffage, température moteur, buée, givre.
- `scripts/ride_manager.gd` : déroulement des courses (machine à états).
- `scripts/passengers.gd` : **les clients et leurs dialogues**. C'est ici qu'on ajoute des histoires.
- `scripts/atmosphere.gd` : nuit, brouillard volumétrique, neige.
- `scripts/hud.gd`, `scripts/audio.gd` : interface et sons générés (vent, moteur, radio).
- `scripts/touch_controls.gd` : commandes tactiles (téléphone) ; `scripts/mesh_batcher.gd` : fusion des objets de la ville (web).

## Tests
```
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/play_walk.gd     # descendre, marcher, remonter, en temps réel
godot --headless --path . -s tests/play_trunk.gd    # prendre une valise, la ranger dans le coffre, rouler
xvfb-run godot --path . -s tests/screenshot_taxi.gd -- <dossier>   # le taxi vu de dehors
xvfb-run godot --path . -s tests/screenshot_trunk.gd -- <dossier>  # objets et coffre
xvfb-run godot --path . -s tests/screenshot_frost.gd -- <dossier>  # pare-brise gelé, dégivrage
xvfb-run godot --path . -s tests/screenshot_windshield_cover.gd -- <dossier>  # pare-brise recouvert en 20 s
```
