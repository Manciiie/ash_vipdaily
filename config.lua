-- ash_vipdaily — réglages partagés (ce fichier est envoyé aux joueurs : aucun réglage sensible ici)
Config = {}

-- Langue des textes (fichier locales/<langue>.lua)
Config.Langue = 'fr'

-- Affiche des messages de débogage dans la console F8 / serveur
Config.Debug = false

-- Framework : 'auto' (détection), 'qbcore', 'qbox' ou 'esx'
Config.Framework = 'auto'

-- Notifications : ash_notify (exports['ash_notify']:SendAlert), ox_lib en secours
--   systeme   : 'ash_notify' ou 'ox_lib'
--   ressource : nom du dossier d'ash_notify sur le serveur (ensure ash_notify AVANT ash_vipdaily)
-- Si ash_notify n'est pas démarrée, ox_lib prend le relais (une ligne jaune l'indique en F8).
Config.Notifications = {
    systeme   = 'ash_notify',
    ressource = 'ash_notify',
    duree     = 5000,   -- ms
    son       = { success = true, error = true, warning = false, info = false },
}

-- Ouverture : la récompense se récupère auprès du PNJ (Config.Pnj).
-- Commande désactivée par défaut. Si vous en mettez une, elle ouvre le panneau pour consulter,
-- mais la récupération reste refusée loin du PNJ (vérifié par le serveur).
Config.Commande = ''
Config.Touche = ''            -- touche de la commande, '' pour aucune (ignorée sans commande)

-------------------------------------------------------------------------------------
-- PNJ des récompenses
-------------------------------------------------------------------------------------
Config.Pnj = {
    Actif = true,                                  -- false : plus de PNJ ni de contrôle de distance
    Modele = 'a_f_y_business_01',
    Coords = vec4(-546.8246, -190.9287, 38.2211, 156.5999),  -- x, y, z (hauteur du joueur debout), orientation
    Scenario = 'WORLD_HUMAN_CLIPBOARD',            -- animation du PNJ, '' pour aucune
    Distance = 2.5,                                -- distance d'interaction (m)
    DistanceApparition = 60.0,                     -- le PNJ n'existe que pour les joueurs à moins de cette distance
    -- Interaction : ox_target s'il est démarré, sinon touche E (texte à l'écran)
    Blip = {
        Actif = true,
        Sprite = 617,                              -- icône : https://docs.fivem.net/docs/game-references/blips/
        Couleur = 27,
        Taille = 0.8,
        Nom = 'Récompenses VIP',
    },
}

-- Prévenir le VIP à la connexion quand un coffre l'attend
Config.RappelConnexion = false

-- Les récompenses, le VIP, les rangs, les défis et les montants se règlent dans config_serveur.lua
