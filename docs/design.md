# Snow Taxi — design (prototype)

## Intention
Jeu semi-horreur 3D low poly (Godot 4). On est chauffeur de taxi dans une ville où il fait toujours nuit et où il neige sans arrêt. L'horreur vient des passagers étranges.

## Validé avec le joueur
- Passagers étranges = source de l'horreur.
- Vue **première personne uniquement**, dans l'habitacle (rétroviseur pour voir le passager).
- Conduite arcade, adhérente : la voiture ne glisse **que** lors d'un freinage très fort (gâchette enfoncée à fond / frein maintenu à pleine puissance).
- Ville de nuit, neige constante, brouillard, lampadaires à lumière orange, phares courte portée.
- Boucle : radio annonce une course → aller chercher le passager → le déposer → ~5 courses par nuit → retour au dépôt.
- Dialogues en bulles de texte, choix ponctuels.

## Non-objectifs (prototype)
Pas d'assets externes (formes simples Godot), pas de vue 3e personne, pas de gore.

## Approche
Projet Godot 4 écrit à la main (GDScript + scènes construites en code pour limiter les .tscn fragiles). Ville générée procéduralement en grille de blocs. Voiture : CharacterBody3D avec modèle de conduite arcade maison (contrôle total sur l'adhérence) plutôt que VehicleBody3D (physique difficile à régler pour « ne pas glisser »).

## Premier livrable
Ville + neige + lampadaires + taxi conduisible en vue intérieure + une nuit de courses dont au moins un passager « bizarre » (absent du rétroviseur, adresse inexistante…). Clavier + manette.

## Laissé au constructeur
Taille de ville, textes des passagers, réglages fins.
