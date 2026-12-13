-- TrasherWorldSafe : DONNÉES DE LA COMMUNAUTÉ
-- Ce fichier se modifie sans toucher au code.
--   TIERS    : les 4 niveaux (vocabulaire inspiré des classifications ESRB / Régie)
--   EXAMPLES : 1 ou 2 exemples par niveau (écran de choix du niveau)
--   WORDS    : mots-clés qui remontent le niveau d'une emote mal étiquetée
--              "mot"  = mot entier seulement
--              "*mot" = n'importe où dans le texte (ex. *dick attrape "Helicodick")
-- Quand les définitions ou les exemples changent beaucoup, augmente
-- CONTRACT_VERSION dans TrasherWorldSafe.lua : tout le monde devra les revoir.

local ADDON, ns = ...

ns.TIERS = {
  [0] = { name = "Vanilla", short = "Van",
    fr = "Sons et emotes du jeu seulement. Aucune emote custom.",
    en = "Game sounds and emotes only. No custom emotes." },
  [1] = { name = "Casual Vulgarity", short = "Cas",
    fr = "Emotes custom sans vraie vulgarité : taquineries, humour léger.",
    en = "Custom emotes without real vulgarity: teasing, light humor." },
  [2] = { name = "Vulgar Warrior", short = "VW",
    fr = "Jurons, insultes, humour grossier et cru, allusions pour adultes.",
    en = "Swearing, insults, crude and raw humor, mature innuendo." },
  [3] = { name = "Dung Eater", short = "DE",
    fr = "Contenu pour adultes avertis : langage explicite, humour cru sans retenue, thèmes pour adultes.",
    en = "Content for warned adults: explicit language, unrestrained raw humor, adult themes." },
}

-- EXEMPLES TEMPORAIRES : à remplacer par la communauté.
ns.EXAMPLES = {
  [0] = {},
  [1] = { "applaudit %t pour ce magnifique raté.", "traite %t de tête de kobold mouillé." },
  [2] = { "crie « merde ! » en ratant son coup.", "traite %t de sale bâtard puant." },
  [3] = { "essaie, en plein combat, de mettre un doigt dans les fesses de %t en riant hystériquement." },
}

-- QUESTIONNAIRE : emotes d'exemple à classer dans le bon registre.
-- PREMIER JET, à corriger avec la communauté. Une entrée sans texte réel
-- (ex. registre 3 pas encore écrit) est simplement ignorée.
-- %t = la cible (« le kobold »), le nom du joueur est ajouté devant.
-- Pas de Vanilla ici : Vanilla = aucune emote custom.
-- Repère : si le jeu a déjà une emote pour ça (/roter, /pet...), une custom
-- qui dit la même chose est Casual Vulgarity.
ns.QUIZ = {
  { lvl = 1, text = "fait une révérence exagérée devant %t." },
  { lvl = 1, text = "applaudit %t pour ce magnifique raté." },
  { lvl = 1, text = "danse la victoire autour de %t." },
  { lvl = 1, text = "lâche un pet en plein combat et blâme %t." },
  { lvl = 2, text = "crie « merde ! » en ratant son coup." },
  { lvl = 1, text = "rote bruyamment au visage de %t." },
  { lvl = 1, text = "traite %t de tête de kobold mouillé." },
  { lvl = 2, text = "montre ses fesses à %t avant de s'enfuir." },
  { lvl = 2, text = "traite %t de sale bâtard puant." },
  { lvl = 3, text = "essaie, en plein combat, de mettre un doigt dans les fesses de %t en riant hystériquement." },
  { lvl = 3, text = "baisse ses pantalons et commence à faire l'hélicobite en disparaissant." },
  -- Registre 3 (Dung Eater) : d'autres exemples à écrire par la communauté
}
ns.QUIZ_QUESTIONS = 6       -- nombre de questions tirées au hasard
-- Mode « exercice » : 0 = aucun score minimum. Mets un nombre (ex. 5) pour
-- exiger ce score avant de débloquer les registres au-dessus de Vanilla.
ns.QUIZ_MIN_SCORE = 0

-- EXCEPTIONS : mots qui contiennent un mot plus cru mais qui sont classés
-- plus bas (mot = registre). Ex. « dickhead » contient « dick » (Dung Eater),
-- mais reste une insulte Vulgar Warrior.
ns.WORD_EXCEPTIONS = {
  dickhead = 2, dickheads = 2,
}

-- MOTS TEMPORAIRES : liste de départ, à compléter par la communauté.
-- Niveau 1 : aucun mot (custom sans vulgarité)
-- Niveau 2 : jurons, insultes, humour grossier, allusions pour adultes
-- Niveau 3 : explicite, gore, dégueulasse
ns.WORDS = {
  [1] = {},   -- Casual Vulgarity : aucun mot cru (les jurons sont Vulgar Warrior)
  [2] = {
    "*merde", "*shit", "*fuck", "*crisse", "*tabarnak", "*câlisse", "*calisse", "*ostie", "*osti",
    "damn", "hell", "chier", "chie", "chié", "pisse", "piss", "caca", "poop",
    "bitch", "bastard", "salaud", "*asshole", "*connard", "*enculé", "*encule",
    "pants", "pantalons", "pantalon", "fesses", "butt", "boobs", "seins", "naked", "nu", "nue",
    "cul", "vomit", "vomi", "crache", "spit", "saoul", "drunk", "sang", "blood",
  },
  [3] = {
    "*dick", "*hélicobite", "*helicobite", "*cock", "*penis", "*pénis", "bite", "sex", "sexe", "orgasm", "orgasme",
    "*diarrh", "*decapit", "*décapit", "*entrailles", "*guts", "gore", "*dismember", "*démembr",
  },
}
