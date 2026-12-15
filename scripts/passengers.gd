extends RefCounted
## Les clients de la nuit. "strange" : no_reflection, vanish, dont_stop.

static func list() -> Array:
	return [
		{
			"name": "Mme Arsène",
			"radio": "Central à 14. Une course au 4, allée des Bouleaux. Une dame âgée, elle attend devant chez elle.",
			"pickup": "4, allée des Bouleaux", "dropoff": "Clinique Saint-Gall",
			"strange": [],
			"lines": [
				{"wait": 3.0, "text": "Bonsoir. À la clinique, s'il vous plaît. Ne roulez pas trop vite."},
				{"wait": 6.0, "text": "Ça fait combien de temps qu'il neige, d'après vous ?",
					"choices": ["Depuis ce matin, je crois.", "Je ne sais plus trop."],
					"replies": ["Ce matin... Oui. C'est ce que tout le monde dit. Tous les matins.", "Moi non plus. Plus personne ne sait."]},
				{"wait": 8.0, "text": "Mon mari travaillait de nuit, lui aussi. Un jour il n'est pas rentré."},
				{"wait": 7.0, "text": "On l'a cherché partout. Sauf dans la neige."},
			],
			"end_line": "Merci, jeune homme. Faites attention à qui vous prenez, ce soir.",
		},
		{
			"name": "Homme en costume",
			"radio": "Central à 14... Café Lumen. Un client en costume. Il a demandé votre numéro. Personnellement.",
			"pickup": "Café Lumen", "dropoff": "Halte du Nord",
			"strange": ["no_reflection"],
			"lines": [
				{"wait": 3.0, "text": "La halte du Nord. Le dernier train ne m'attendra pas."},
				{"wait": 9.0, "text": "Vous regardez souvent dans votre rétroviseur ?",
					"choices": ["C'est mon métier.", "Pourquoi cette question ?"],
					"replies": ["Alors vous avez déjà remarqué. C'est bien.", "Pour rien. Regardez la route."]},
				{"wait": 8.0, "text": "Il n'y a plus de train depuis des années, vous savez.", "event": "flicker"},
				{"wait": 7.0, "text": "Mais certains d'entre nous attendent quand même."},
			],
			"end_line": "Gardez la monnaie. Elle ne vaut plus rien, de toute façon.",
		},
		{
			"name": "Petite fille",
			"radio": "Central à 14. École Jules-Ferry. Une enfant seule... à cette heure-ci ? Allez-y vite.",
			"pickup": "École Jules-Ferry", "dropoff": "Impasse des Saules",
			"strange": ["vanish"],
			"lines": [
				{"wait": 3.0, "text": "Je veux rentrer à la maison. Impasse des Saules."},
				{"wait": 8.0, "text": "Maman a laissé la lumière du porche allumée pour moi.",
					"choices": ["Elle doit t'attendre.", "Tu es sortie toute seule ?"],
					"replies": ["Oui. Depuis longtemps.", "Je suis sortie jouer dans la neige. Juste un peu."]},
				{"wait": 9.0, "text": "Vous pouvez éteindre les phares ? Ils me font mal aux yeux."},
				{"wait": 8.0, "text": "On y est presque. Je reconnais le froid.", "event": "flicker"},
			],
			"end_line": "C'est ma maison. Vous ne la voyez pas ? Elle est juste là.",
		},
		{
			"name": "M. Halden",
			"radio": "Central à 14, pharmacie de garde. Le client a l'air... pressé. Il dit que c'est urgent.",
			"pickup": "Pharmacie de garde", "dropoff": "Pont Gris",
			"strange": ["dont_stop"],
			"stop_lines": [
				"NE VOUS ARRÊTEZ PAS ! Roulez !",
				"Il est juste derrière nous, vous ne l'entendez pas ?",
				"Je vous en supplie, avancez !",
			],
			"lines": [
				{"wait": 2.0, "text": "Le Pont Gris. Et quoi qu'il arrive, ne vous arrêtez pas avant."},
				{"wait": 8.0, "text": "Vous l'avez vu, sous le lampadaire, là-bas ?",
					"choices": ["Je n'ai rien vu.", "Qui ça ?"],
					"replies": ["Tant mieux. Ne le regardez pas.", "Celui qui marche dans la neige sans laisser de traces."]},
				{"wait": 9.0, "text": "Il nous suit depuis la pharmacie.", "event": "flicker"},
				{"wait": 8.0, "text": "Après le pont, il ne peut plus passer. C'est la règle."},
			],
			"end_line": "Merci... Merci. Ne repassez pas par là ce soir.",
		},
		{
			"name": "Le dernier client",
			"radio": "C...ntral à 14... 9, rue des Tilleuls... il dit... qu'il vous connaît...",
			"pickup": "9, rue des Tilleuls", "dropoff": "Dépôt Central",
			"strange": ["no_reflection", "vanish"],
			"lines": [
				{"wait": 3.0, "text": "Au dépôt. Vous connaissez le chemin."},
				{"wait": 8.0, "text": "Vous ne me reconnaissez pas ?",
					"choices": ["Non, désolé.", "Votre voix me dit quelque chose."],
					"replies": ["C'est normal. On oublie vite, ici.", "Évidemment. C'est la vôtre, dans vingt ans."]},
				{"wait": 8.0, "text": "Je conduisais ce taxi, avant vous. Une nuit comme celle-ci.", "event": "flicker"},
				{"wait": 8.0, "text": "La neige ne s'arrête jamais. Et nous non plus."},
			],
			"end_line": "Bonne nuit, chauffeur. À demain soir. Et à tous les autres.",
		},
	]
