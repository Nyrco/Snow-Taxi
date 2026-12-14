# Snow Taxi Prototype Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prototype jouable : ville enneigée de nuit, taxi en vue intérieure, une nuit de 5 courses avec passagers étranges.
**Architecture:** Projet Godot 4.3 ; une scène principale minimale, tout le monde construit en GDScript (ville procédurale, voiture, HUD, gestion des courses). La logique pure (adhérence, machine à états des courses, adresses) est séparée pour être testée en headless.
**Tech Stack:** Godot 4.3, GDScript, renderer Forward+.
**Spec:** `docs/design.md`

## Global Constraints
- Vue première personne uniquement.
- Glisse uniquement si frein >= 0.95 et vitesse > 8 m/s ; sinon adhérence quasi totale.
- Nuit permanente, neige constante, brouillard, lampadaires orange.
- 5 courses par nuit puis retour au dépôt.
- Clavier + manette. Aucun asset externe.

## Review Focus
- Frein à fond à l'arrêt / en marche arrière : pas de glisse, la voiture recule normalement.
- Passager pris puis voiture qui repart avant qu'il soit monté : la prise en charge exige vitesse < 1.5 m/s.
- Choix de dialogue ignoré : un choix par défaut s'applique après un délai.
- Fin de nuit : aucune nouvelle course après la 5e, objectif = dépôt.
- Sortie de ville : murs invisibles en bordure.

---

### Task 1: Projet + tests headless
**Files:** `project.godot`, `scenes/main.tscn`, `tests/run_tests.gd`
- [ ] Créer le projet, action d'entrée déclarées dans `scripts/input_setup.gd::setup()` (accelerate, brake, steer_left, steer_right, choice_1, choice_2, look).
- [ ] Runner : `godot --headless -s tests/run_tests.gd` → affiche `ALL TESTS PASSED`.

### Task 2: Modèle d'adhérence (`scripts/car_physics.gd`)
- `static func grip_factor(brake: float, forward_speed: float) -> float` : 1.0 sauf brake>=0.95 et forward_speed>8 → 0.15.
- Tests : `grip_factor(1.0, 20)==0.15`, `grip_factor(0.9,20)==1.0`, `grip_factor(1.0,3)==1.0`, `grip_factor(1.0,-10)==1.0`.

### Task 3: Ville (`scripts/city.gd`)
- `func build(parent: Node3D) -> void`, `func get_addresses() -> Dictionary` (nom → Vector3 sur trottoir), `const DEPOT := "Dépôt Central"`.
- Grille 7×7 blocs de 40 m, rues 12 m, immeubles boîtes, lampadaires SpotLight orange tous les ~20 m, murs en bordure.
- Test : chaque adresse est sur une rue (hors des blocs), le dépôt existe, >= 10 adresses.

### Task 4: Voiture (`scripts/car.gd`)
- CharacterBody3D, caméra intérieure (regard souris/stick droit limité), habitacle, volant animé, rétroviseur (SubViewport caméra arrière), phares, siège arrière `passenger_seat: Marker3D`.
- Couche visuelle 2 = passager ; le rétroviseur la masque si `mirror_hides_passenger`.

### Task 5: Courses (`scripts/ride_manager.gd`, `scripts/passengers.gd`)
- États : `DISPATCH, TO_PICKUP, BOARDING, TO_DROPOFF, ALIGHTING, RETURN_DEPOT, NIGHT_OVER`.
- `func update_logic(car_pos: Vector3, speed: float, delta: float) -> void`, signaux `say(text, speaker)`, `choices(a, b)`, `target_changed(pos)`, `event(name)`.
- Tests : séquence complète 5 courses → RETURN_DEPOT → NIGHT_OVER ; pas de BOARDING si vitesse >= 1.5.
- Passagers (5) dont étranges : absent du rétroviseur, adresse inexistante, « ne vous arrêtez pas », disparaît à la descente.

### Task 6: Ambiance + HUD (`scripts/atmosphere.gd`, `scripts/hud.gd`, `scripts/main.gd`)
- WorldEnvironment (brouillard volumétrique, ciel noir), neige GPUParticles suivant la voiture, balise lumineuse à la cible, HUD (radio, dialogue, choix, distance, écran de fin).
- Vérif : `godot --headless --quit-after 300` sans erreur.
