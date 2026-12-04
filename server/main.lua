-- ash_vipdaily — serveur
-- Règle d'or : ne jamais faire confiance au client. Tout est vérifié ici :
-- statut VIP, jour, série, contenu de la récompense et montants.

-- Le joueur, l'argent et les items passent par Bridge (bridge/server.lua) : QBCore, Qbox et ESX.
local dernierAppel = {}
local derniereOuverture = {}
local derniereResume = {}
local verrou = {}        -- empêche deux récupérations simultanées pour un même joueur
local cacheVip = {}      -- [source] = { vip = bool, expire = os.time() }

local TOKEN_BOT = GetConvar('ash_vipdaily_bot_token', '')
local WEBHOOK = GetConvar('ash_vipdaily_webhook', '')

local function debug(...)
    if Config.Debug then print('[ash_vipdaily]', ...) end
end

local function avertir(message)
    print(('^3[ash_vipdaily] %s^0'):format(message))
end

--- Le client affiche avec ash_notify (ou ox_lib en secours) : voir Config.Notifications
local function notifier(source, message, typeNotif)
    TriggerClientEvent('ash_vipdaily:client:notifier', source, message, typeNotif or 'inform')
end

local function estStaff(source)
    return IsPlayerAceAllowed(source, Config.AcePermission)
end

--- Vérifie les permissions (et prévient le joueur si refus)
local function autorise(source)
    if Config.StaffSeulement and not estStaff(source) then
        notifier(source, _L('pas_permission'), 'error')
        debug(('refus permission pour %s'):format(source))
        return false
    end
    return true
end

--- Anti-spam : une action par joueur toutes les `delai` ms
local function pasTropRapide(source, historique, delai, prevenir)
    local maintenant = GetGameTimer()
    local precedent = historique[source]
    if precedent and maintenant - precedent < delai then
        if prevenir then notifier(source, _L('trop_rapide'), 'warning') end
        return false
    end
    historique[source] = maintenant
    return true
end

local function logDiscord(titre, description, couleur)
    if WEBHOOK == '' then return end
    PerformHttpRequest(WEBHOOK, function(code)
        if code < 200 or code >= 300 then
            avertir(('webhook Discord : envoi du log refusé (HTTP %s), vérifiez la convar ash_vipdaily_webhook'):format(code))
        end
    end, 'POST', json.encode({
        username = 'ASH City — VIP',
        embeds = { {
            title = titre,
            description = description,
            color = couleur or 10185983,
            footer = { text = 'ash_vipdaily' },
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        } },
    }), { ['Content-Type'] = 'application/json' })
end

--- Demande que l'interface normale ne peut pas envoyer (client modifié) : console + log Discord.
--- Pas d'expulsion automatique : le staff décide à partir du log.
--- Un seul signalement par joueur et par motif toutes les 60 s : un client qui insiste ne sature pas le webhook
--- (Discord bloquerait alors aussi les vrais logs de coffres).
local dernierSignal = {}   -- [source] = { [motif] = os.time() }
local function signalerTentative(source, raison, motif)
    motif = motif or 'divers'
    local signaux = dernierSignal[source] or {}
    dernierSignal[source] = signaux
    local maintenant = os.time()
    if signaux[motif] and maintenant - signaux[motif] < 60 then return end
    signaux[motif] = maintenant

    local nom = GetPlayerName(source) or '?'
    local licence = GetPlayerIdentifierByType(source, 'license') or 'licence inconnue'
    print(('^1[ash_vipdaily] demande suspecte de %s (id %s, %s) : %s^0'):format(nom, source, licence, raison))
    logDiscord(_L('log_suspect'), ('**%s** (id %s, %s)\n%s'):format(nom, source, licence, raison), 15548997)
end

-- Vérification de la config (une fois au démarrage) ---------------------------------

local function verifierConfig()
    local recompenses = Config.Recompenses
    if type(recompenses) ~= 'table' or #recompenses == 0 then
        print('^1[ash_vipdaily] Config.Recompenses est vide : aucune récompense ne peut être donnée.^0')
        return false
    end
    for i, r in ipairs(recompenses) do
        if r.argent then
            local montant = tonumber(r.argent.montant)
            if not montant or montant <= 0 then
                avertir(('jour %d : montant invalide (%s)'):format(i, tostring(r.argent.montant)))
            elseif montant > Config.MontantMax then
                avertir(('jour %d : %d $ dépasse Config.MontantMax (%d $), l\'argent ne sera pas versé'):format(i, montant, Config.MontantMax))
            end
            if r.argent.compte ~= 'cash' and r.argent.compte ~= 'bank' then
                avertir(('jour %d : compte « %s » inconnu, « bank » sera utilisé'):format(i, tostring(r.argent.compte)))
            end
        end
        for _, item in ipairs(r.items or {}) do
            if type(item.nom) ~= 'string' or item.nom == '' then
                avertir(('jour %d : item sans nom, il sera ignoré'):format(i))
            elseif (tonumber(item.quantite) or 0) < 1 then
                avertir(('jour %d : quantité invalide pour %s, item ignoré'):format(i, item.nom))
            end
        end
        if not r.argent and not r.items then
            avertir(('jour %d : ni argent ni item'):format(i))
        end
    end

    local precedent = 0
    for i, rang in ipairs(Config.Rangs or {}) do
        if (tonumber(rang.min) or 0) <= precedent or (tonumber(rang.mult) or 0) <= 0 then
            avertir(('Config.Rangs[%d] (%s) : min doit augmenter d\'un rang à l\'autre et mult être positif'):format(i, tostring(rang.nom)))
        end
        precedent = tonumber(rang.min) or precedent
    end
    for i, b in ipairs(Config.Bonus or {}) do
        if (tonumber(b.mult) or 0) <= 0 or (tonumber(b.chance) or -1) < 0 then
            avertir(('Config.Bonus[%d] : mult et chance doivent être positifs'):format(i))
        end
    end
    local legendaire = Config.CoffreLegendaire
    if legendaire and legendaire.argent and (tonumber(legendaire.argent.montant) or 0) > Config.MontantMax then
        avertir('Config.CoffreLegendaire : montant au-dessus de Config.MontantMax, l\'argent ne sera pas versé')
    end
    return true
end

local configValide = verifierConfig()

-- Identifiant du compte -------------------------------------------------------------
-- Le VIP vaut pour tout le compte : la récompense est liée à la licence Rockstar,
-- jamais au personnage (sinon un VIP à plusieurs personnages la toucherait plusieurs fois).

local function cleCompte(source)
    return GetPlayerIdentifierByType(source, 'license') or GetPlayerIdentifierByType(source, 'license2')
end

-- Statut VIP ----------------------------------------------------------------------
-- Chaque méthode renvoie vip (true / false) et, si la vérification a échoué, un message d'erreur.

local function idDiscord(source)
    local id = GetPlayerIdentifierByType(source, 'discord')
    return id and id:gsub('^discord:', '') or nil
end

--- Interroge l'API Discord : le membre a-t-il un des rôles VIP ?
local function roleDiscordVip(source)
    local conf = Config.Vip.Discord
    if not conf or not conf.Actif then return false end
    if TOKEN_BOT == '' then
        debug('convar ash_vipdaily_bot_token absente : détection Discord ignorée')
        return false
    end

    local discord = idDiscord(source)
    if not discord or not discord:match('^%d+$') then return false end

    local p = promise.new()
    local fini = false
    local function terminer(vip, erreur)
        if fini then return end
        fini = true
        p:resolve({ vip, erreur })
    end

    -- Sans réponse de Discord, on n'attend pas indéfiniment (le verrou du joueur resterait pris)
    SetTimeout(10000, function() terminer(false, 'Discord ne répond pas') end)

    PerformHttpRequest(
        ('https://discord.com/api/v10/guilds/%s/members/%s'):format(conf.ServeurId, discord),
        function(code, corps)
            if code == 404 then return terminer(false) end -- pas membre du serveur Discord
            if code ~= 200 or not corps then
                return terminer(false, code == 429 and 'limite de requêtes Discord atteinte (429)' or ('HTTP %s'):format(code))
            end
            local ok, membre = pcall(json.decode, corps)
            if not ok or type(membre) ~= 'table' then return terminer(false, 'réponse Discord illisible') end
            for _, role in ipairs(membre.roles or {}) do
                for _, vip in ipairs(conf.Roles) do
                    if role == vip then return terminer(true) end
                end
            end
            terminer(false)
        end,
        'GET', '', { Authorization = 'Bot ' .. TOKEN_BOT }
    )
    local resultat = Citizen.Await(p)
    return resultat[1], resultat[2]
end

--- ASH City : statut VIP fourni par ash_newplayers (rôle Discord lu et mis en cache par lui).
--- Renvoie true / false (+ erreur), ou nil si la ressource n'est pas utilisable (on passe alors aux autres méthodes).
--- forcer = true (au moment de récupérer) : relecture immédiate du rôle Discord.
local avertiRessourceVip = false
local function vipParRessource(source, forcer)
    local ressource = Config.Vip.Ressource
    if not ressource or ressource == '' or GetResourceState(ressource) ~= 'started' then return nil end

    local ok, statut, erreur = pcall(function()
        if forcer then
            local vip = exports[ressource]:RefreshVip(source)
            if vip ~= nil then return vip end
            -- RefreshVip ne donne pas la cause d'un refus : GetVipStatus la donne
            -- (sans nouvel appel à Discord si le joueur n'est simplement pas VIP, réponse en cache)
        end
        return exports[ressource]:GetVipStatus(source)
    end)
    if not ok then
        if not avertiRessourceVip then
            avertiRessourceVip = true
            avertir(('%s : lecture du statut VIP impossible (%s), autres méthodes utilisées'):format(ressource, tostring(statut)))
        end
        return nil
    end
    if statut == nil and erreur and erreur ~= 'Discord non lié' then
        return false, erreur
    end
    return statut ~= nil
end

local function estVip(source, forcer)
    if Config.Vip.Ace and IsPlayerAceAllowed(source, Config.Vip.Ace) then
        return true
    end

    -- ash_newplayers a son propre cache : pas de double mise en cache ici
    local parRessource, erreurRessource = vipParRessource(source, forcer)
    if parRessource ~= nil then
        return parRessource, erreurRessource
    end

    local cache = cacheVip[source]
    if not forcer and cache and cache.expire > os.time() then
        return cache.vip
    end

    local vip, erreur = false, nil
    if type(Config.Vip.Personnalisee) == 'function' then
        local ok, resultat = pcall(Config.Vip.Personnalisee, source)
        if ok then
            vip = resultat == true
        else
            avertir(('Config.Vip.Personnalisee a échoué : %s'):format(tostring(resultat)))
        end
    end
    if not vip then vip, erreur = roleDiscordVip(source) end

    -- Une erreur Discord n'est pas mise en cache : on réessaiera à la prochaine ouverture
    if not erreur then
        cacheVip[source] = { vip = vip, expire = os.time() + (Config.Vip.CacheMinutes or 10) * 60 }
    end
    return vip, erreur
end


-- Jours et semaines ------------------------------------------------------------------

local DECALAGE = (Config.HeureReinitialisation or 0) * 3600

--- Jour « logique » : il change à Config.HeureReinitialisation, pas à minuit
--- Les jours précédents sont comptés au calendrier (midi du jour voulu), pas en retirant 24 h :
--- au changement d'heure, « hier » tombait sur l'avant-veille pendant une heure et cassait les séries.
local function dateLogique(joursAvant)
    local t = os.date('*t', os.time() - DECALAGE)
    return os.date('%Y-%m-%d', os.time({ year = t.year, month = t.month, day = t.day - (joursAvant or 0), hour = 12 }))
end

local function jour(decalageJours)
    return dateLogique(decalageJours)
end

--- Semaine des défis : date du lundi (logique) de la semaine en cours
local function semaineCourante()
    local depuisLundi = (os.date('*t', os.time() - DECALAGE).wday + 5) % 7
    return dateLogique(depuisLundi)
end

--- Secondes avant la prochaine récompense
local function secondesAvantReinit()
    local t = os.date('*t', os.time() - DECALAGE)
    local finJour = os.time({ year = t.year, month = t.month, day = t.day + 1, hour = 0, min = 0, sec = 0 })
    return math.max(0, finJour - (os.time() - DECALAGE))
end

local function indexRecompense(serie)
    return ((serie - 1) % #Config.Recompenses) + 1
end

--- Version affichable des récompenses (labels et montants uniquement, jamais les noms d'items)
--- Calculée une seule fois : la config ne change pas en cours de partie
local function itemsAffichables(items)
    local liste = {}
    for _, item in ipairs(items or {}) do
        liste[#liste + 1] = { label = item.label or item.nom, quantite = math.floor(item.quantite or 0) }
    end
    return liste
end

local cacheListe
local function listeRecompenses()
    if cacheListe then return cacheListe end
    cacheListe = {}
    for i, r in ipairs(Config.Recompenses) do
        cacheListe[i] = {
            argent = r.argent and {
                compte = r.argent.compte == 'cash' and 'cash' or 'bank',
                montant = math.floor(r.argent.montant or 0),
            } or nil,
            items = itemsAffichables(r.items),
            gros = r.gros == true,
        }
    end
    return cacheListe
end

-- Rangs et bonus ----------------------------------------------------------------------

local function rangPour(serie)
    local rangs = Config.Rangs or {}
    local trouve, index = rangs[1] or { nom = '—', min = 1, mult = 1 }, 1
    for i, r in ipairs(rangs) do
        if math.max(1, serie) >= r.min then trouve, index = r, i end
    end
    return trouve, index
end

--- Bonus surprise du coffre, tiré ici (jamais par le client)
local function tirerBonus()
    local total = 0
    for _, b in ipairs(Config.Bonus or {}) do total = total + b.chance end
    if total <= 0 then return 1 end
    local tirage = math.random() * total
    for _, b in ipairs(Config.Bonus) do
        if tirage < b.chance then return b.mult end
        tirage = tirage - b.chance
    end
    return 1
end

local function bonusMax()
    local max = 1
    for _, b in ipairs(Config.Bonus or {}) do max = math.max(max, b.mult) end
    return max
end

--- Argent du coffre : base × rang × bonus, arrondi à la centaine, jamais au-delà de Config.MontantMax
local function montantCoffre(base, multRang, bonus)
    -- + 1e-6 : un produit comme 3299,9999999 (imprécision des décimaux) ne perd pas 100 $
    return math.min(math.floor(base * multRang * bonus / 100 + 1e-6) * 100, Config.MontantMax)
end

-- Base de données -----------------------------------------------------------------

-- Colonnes ajoutées en v2.0.0 : créées automatiquement sur une table existante (aucun SQL à importer)
local COLONNES_V2 = {
    { nom = 'meilleure_serie', sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `meilleure_serie` INT NOT NULL DEFAULT 0' },
    { nom = 'boucliers',       sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `boucliers` INT NOT NULL DEFAULT 0' },
    { nom = 'cles',            sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `cles` INT NOT NULL DEFAULT 0' },
    { nom = 'semaine',         sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `semaine` VARCHAR(10) NULL' },
    { nom = 'coffres_semaine', sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `coffres_semaine` INT NOT NULL DEFAULT 0' },
    { nom = 'temps_semaine',   sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `temps_semaine` INT NOT NULL DEFAULT 0' },
    { nom = 'palier_semaine',  sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `palier_semaine` INT NOT NULL DEFAULT 0' },
    { nom = 'defis_semaine',   sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `defis_semaine` INT NOT NULL DEFAULT 0' },
    -- v2.2.0 : Discord du compte, pour qu'un même rôle VIP n'ouvre qu'un coffre par jour
    { nom = 'discord',         sql = 'ALTER TABLE `ash_vipdaily_joueurs` ADD COLUMN `discord` VARCHAR(32) NULL' },
}

local basePrete = false

local function preparerBase()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `ash_vipdaily_joueurs` (
            `identifiant`     VARCHAR(64) NOT NULL,
            `dernier_jour`    VARCHAR(10) NULL,
            `serie`           INT NOT NULL DEFAULT 0,
            `total`           INT NOT NULL DEFAULT 0,
            `meilleure_serie` INT NOT NULL DEFAULT 0,
            `boucliers`       INT NOT NULL DEFAULT 0,
            `cles`            INT NOT NULL DEFAULT 0,
            `semaine`         VARCHAR(10) NULL,
            `coffres_semaine` INT NOT NULL DEFAULT 0,
            `temps_semaine`   INT NOT NULL DEFAULT 0,
            `palier_semaine`  INT NOT NULL DEFAULT 0,
            `defis_semaine`   INT NOT NULL DEFAULT 0,
            `discord`         VARCHAR(32) NULL,
            `maj_le`          TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifiant`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    local presentes = {}
    for _, c in ipairs(MySQL.query.await(
        "SELECT COLUMN_NAME AS nom FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ash_vipdaily_joueurs'") or {}) do
        presentes[c.nom] = true
    end
    for _, colonne in ipairs(COLONNES_V2) do
        if not presentes[colonne.nom] then
            local ok, err = pcall(MySQL.query.await, colonne.sql)
            if ok then
                print(('[ash_vipdaily] colonne %s ajoutée à la table'):format(colonne.nom))
                -- Les comptes d'avant la v2 reçoivent eux aussi les boucliers de départ
                local depart = (Config.Boucliers and Config.Boucliers.Depart) or 0
                if colonne.nom == 'boucliers' and depart > 0 then
                    MySQL.update.await('UPDATE `ash_vipdaily_joueurs` SET boucliers = ?', { depart })
                end
            else
                print(('^1[ash_vipdaily] impossible d\'ajouter la colonne %s : %s^0'):format(colonne.nom, tostring(err)))
            end
        end
    end

    -- Index : celui du Discord (un coffre par Discord et par jour) est ajouté, celui de l'ancien classement retiré
    local index = {}
    for _, i in ipairs(MySQL.query.await(
        "SELECT DISTINCT INDEX_NAME AS nom FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ash_vipdaily_joueurs'") or {}) do
        index[i.nom] = true
    end
    if not index.idx_discord then
        local ok, err = pcall(MySQL.query.await, 'ALTER TABLE `ash_vipdaily_joueurs` ADD INDEX `idx_discord` (`discord`, `dernier_jour`)')
        if not ok then print(('^3[ash_vipdaily] index idx_discord non créé : %s^0'):format(tostring(err))) end
    end
    if index.idx_classement then
        local ok, err = pcall(MySQL.query.await, 'ALTER TABLE `ash_vipdaily_joueurs` DROP INDEX `idx_classement`')
        if not ok then print(('^3[ash_vipdaily] ancien index idx_classement non retiré : %s^0'):format(tostring(err))) end
    end

    -- Une seule fois (v2.0.5) : les comptes créés avant la v2 n'avaient reçu aucun bouclier de départ.
    -- Le marqueur est gardé par le serveur (KVP de la ressource), aucun SQL à importer.
    local depart = (Config.Boucliers and Config.Boucliers.Depart) or 0
    if depart > 0 and GetResourceKvpInt('boucliers_depart_donnes') ~= 1 then
        local ok, resultat = pcall(MySQL.update.await, 'UPDATE `ash_vipdaily_joueurs` SET boucliers = ? WHERE boucliers = 0', { depart })
        if ok then
            SetResourceKvpInt('boucliers_depart_donnes', 1)
            print(('[ash_vipdaily] bouclier de départ donné à %s compte(s) qui n\'en avaient aucun'):format(tostring(resultat)))
        else
            print(('^1[ash_vipdaily] boucliers de départ non donnés : %s^0'):format(tostring(resultat)))
        end
    end
end

CreateThread(function()
    -- Une étape en échec (droits sur information_schema, par exemple) ne doit pas bloquer toute la ressource
    local ok, err = pcall(preparerBase)
    if not ok then
        print(('^1[ash_vipdaily] préparation de la base incomplète : %s^0'):format(tostring(err)))
    end
    basePrete = true
end)

--- Les callbacks attendent la mise à jour de la table au démarrage (quelques secondes au plus)
local function attendreBase()
    local essais = 0
    while not basePrete and essais < 100 do
        Wait(100)
        essais = essais + 1
    end
    return basePrete
end

local REQUETE_LIGNE = [[
    SELECT dernier_jour, serie, total, meilleure_serie, boucliers, cles, semaine,
           coffres_semaine, temps_semaine, palier_semaine, defis_semaine
    FROM `ash_vipdaily_joueurs` WHERE identifiant = ?
]]

local function ligneVide()
    return {
        dernier_jour = nil, serie = 0, total = 0, meilleure_serie = 0,
        boucliers = (Config.Boucliers and Config.Boucliers.Depart) or 0, cles = 0,
        semaine = nil, coffres_semaine = 0, temps_semaine = 0, palier_semaine = 0, defis_semaine = 0,
        nouvelle = true,
    }
end

--- Identifiants de tous les personnages du compte (lignes enregistrées avant la v1.3.1)
local function personnagesDuCompte(source, personnageActuel)
    local liste, vus = {}, {}
    local function ajouter(id)
        if id and id ~= '' and not vus[id] then
            vus[id] = true
            liste[#liste + 1] = id
        end
    end
    ajouter(personnageActuel)

    -- Les deux licences (license et license2) : une seule si le joueur n'en a qu'une
    local licence1 = GetPlayerIdentifierByType(source, 'license')
    local licence2 = GetPlayerIdentifierByType(source, 'license2') or licence1
    licence1 = licence1 or licence2
    if not licence1 then return liste end

    local ok, lignes = pcall(function()
        if Bridge.Framework == 'esx' then
            -- ESX : identifier = empreinte de la licence, ou charN:empreinte en multipersonnage
            local empreinte1 = licence1:gsub('^license%d?:', '')
            local empreinte2 = licence2:gsub('^license%d?:', '')
            return MySQL.query.await(
                'SELECT identifier AS id FROM `users` WHERE identifier = ? OR identifier LIKE ? OR identifier = ? OR identifier LIKE ?',
                { empreinte1, '%:' .. empreinte1, empreinte2, '%:' .. empreinte2 })
        end
        return MySQL.query.await('SELECT citizenid AS id FROM `players` WHERE license = ? OR license = ?', { licence1, licence2 })
    end)
    if not ok then
        avertir(('reprise des anciennes séries : personnages introuvables (%s), seul le personnage connecté est repris'):format(tostring(lignes)))
        return liste
    end
    for _, l in ipairs(lignes or {}) do ajouter(l.id) end
    return liste
end

--- Ligne du compte. Avant la v1.3.1 les lignes étaient enregistrées par personnage :
--- la première fois, les lignes de tous les personnages du compte sont fusionnées
--- (dernière récupération et série du plus récent, totaux additionnés), ce qui empêche
--- de récupérer une deuxième fois le jour de la mise à jour avec un autre personnage.
local fusionFaite = {}   -- [licence] = true : fusion déjà tentée depuis le démarrage, pas de nouvelle recherche

local function ligneBrute(source, cle, personnageActuel)
    local ligne = MySQL.single.await(REQUETE_LIGNE, { cle })
    if ligne or fusionFaite[cle] then return ligne end

    local anciens = personnagesDuCompte(source, personnageActuel)
    if #anciens > 0 then
        -- Une requête par personnage (quelques-uns au plus, une seule fois par compte)
        local lignes = {}
        for _, id in ipairs(anciens) do
            local l = MySQL.single.await(REQUETE_LIGNE, { id })
            if l then lignes[#lignes + 1] = l end
        end
        if #lignes > 0 then
            local recente, total = nil, 0
            for _, l in ipairs(lignes) do
                total = total + (l.total or 0)
                if not recente or (l.dernier_jour or '') > (recente.dernier_jour or '') then recente = l end
            end
            MySQL.insert.await(
                'INSERT IGNORE INTO `ash_vipdaily_joueurs` (identifiant, dernier_jour, serie, total, meilleure_serie, boucliers) VALUES (?, ?, ?, ?, ?, ?)',
                { cle, recente.dernier_jour, recente.serie or 0, total, recente.serie or 0, (Config.Boucliers and Config.Boucliers.Depart) or 0 })
            for _, id in ipairs(anciens) do
                MySQL.update.await('DELETE FROM `ash_vipdaily_joueurs` WHERE identifiant = ?', { id })
            end
            debug(('%d ligne(s) de personnage fusionnée(s) pour le compte %s'):format(#lignes, cle))
            ligne = MySQL.single.await(REQUETE_LIGNE, { cle })
        end
    end
    fusionFaite[cle] = true
    return ligne
end

local suivis = {}   -- [source] = true : le compte a une ligne, son temps de jeu est enregistré

--- Ligne du compte, compteurs de la semaine remis à zéro si une nouvelle semaine a commencé
local function ligneJoueur(source, cle, personnageActuel)
    local ligne = ligneBrute(source, cle, personnageActuel)
    if not ligne then
        local vide = ligneVide()
        vide.semaine = semaineCourante()
        return vide
    end
    suivis[source] = true
    local semaine = semaineCourante()
    if ligne.semaine ~= semaine then
        MySQL.update.await([[
            UPDATE `ash_vipdaily_joueurs`
            SET coffres_semaine = 0, temps_semaine = 0, palier_semaine = 0, defis_semaine = 0, semaine = ?
            WHERE identifiant = ? AND (semaine IS NULL OR semaine <> ?)
        ]], { semaine, cle, semaine })
        ligne.semaine, ligne.coffres_semaine, ligne.temps_semaine, ligne.palier_semaine, ligne.defis_semaine = semaine, 0, 0, 0, 0
    end
    return ligne
end

-- Temps de jeu (défi « Jouer 3 h ») ------------------------------------------------------

local debutSession = {}   -- [source] = os.time() du début de la partie non encore enregistrée

-- Le temps compte à partir du personnage chargé (plus l'écran de connexion ni le choix du personnage).
-- Envoyé par le client, donc revérifié : il faut un personnage réellement chargé, et une seule fois par session.
RegisterNetEvent('ash_vipdaily:server:personnageCharge', function()
    local src = source
    if debutSession[src] or not Bridge.GetPlayer(src) then return end
    debutSession[src] = os.time()
end)

local function tempsSession(source)
    -- Secours si le signal du client n'est pas arrivé : le compteur part de la première lecture
    if not debutSession[source] and Bridge.GetPlayer(source) then debutSession[source] = os.time() end
    local debut = debutSession[source]
    return debut and math.max(0, os.time() - debut) or 0
end

--- Ajoute le temps de jeu non enregistré à la semaine du compte. Seuls les comptes qui ont une ligne
--- sont suivis : pour les autres, aucune requête (leur temps reste compté depuis la connexion).
--- Une seule requête, sans lecture : les compteurs d'une semaine passée sont remis à zéro dans le même UPDATE.
--- forcer = true (déconnexion, arrêt de la ressource) : enregistre même un compte pas encore reconnu,
--- sinon un VIP qui n'a ouvert ni le panneau ni le menu pause perdrait tout son temps de jeu.
local function enregistrerTemps(source, forcer)
    if (not suivis[source] and not forcer) or not basePrete then return end
    local ecoule = tempsSession(source)
    local cle = cleCompte(source)
    if ecoule <= 0 or not cle then return end
    debutSession[source] = os.time()
    local semaine = semaineCourante()
    MySQL.update([[
        UPDATE `ash_vipdaily_joueurs` SET
            temps_semaine   = IF(semaine = ?, temps_semaine + ?, ?),
            coffres_semaine = IF(semaine = ?, coffres_semaine, 0),
            palier_semaine  = IF(semaine = ?, palier_semaine, 0),
            defis_semaine   = IF(semaine = ?, defis_semaine, 0),
            semaine = ?
        WHERE identifiant = ?
    ]], { semaine, ecoule, ecoule, semaine, semaine, semaine, semaine, cle })
end

-- Enregistrement régulier (une requête par joueur toutes les 10 minutes, rien entre deux)
CreateThread(function()
    while true do
        Wait(10 * 60 * 1000)
        for _, id in ipairs(GetPlayers()) do enregistrerTemps(tonumber(id)) end
    end
end)

-- Série et défis ---------------------------------------------------------------------------

--- Série en cours affichée (0 si elle est cassée)
local function serieActive(ligne)
    local d = ligne.dernier_jour
    if not Config.SerieStricte or d == jour(0) or d == jour(1) then return ligne.serie or 0 end
    if d == jour(2) and (ligne.boucliers or 0) > 0 then return ligne.serie or 0 end
    return 0
end

--- Série qu'aura le joueur s'il récupère aujourd'hui, et si un bouclier est utilisé pour la garder
local function serieSuivante(ligne)
    if not Config.SerieStricte or ligne.dernier_jour == jour(1) then return (ligne.serie or 0) + 1, false end
    if ligne.dernier_jour == jour(2) and (ligne.boucliers or 0) > 0 then return (ligne.serie or 0) + 1, true end
    return 1, false
end

local function progressionDefi(defi, ligne, source)
    if defi.id == 'coffres' then return ligne.coffres_semaine or 0 end
    if defi.id == 'temps' then return (ligne.temps_semaine or 0) + tempsSession(source) end
    if defi.id == 'palier' then return ligne.palier_semaine or 0 end
    return 0
end

--- Valide les défis terminés (une fois par semaine) et donne leurs clés / boucliers.
--- Renvoie les labels des défis tout juste réussis.
local function validerDefis(source, cle, ligne)
    if ligne.nouvelle then return {} end
    local masque, cles, boucliers, gagnes = ligne.defis_semaine or 0, 0, 0, {}
    for i, defi in ipairs(Config.Defis or {}) do
        local bit = 1 << (i - 1)
        if masque & bit == 0 and progressionDefi(defi, ligne, source) >= defi.objectif then
            masque = masque | bit
            cles = cles + (defi.cles or 0)
            boucliers = boucliers + (defi.boucliers or 0)
            gagnes[#gagnes + 1] = defi.label
        end
    end
    if #gagnes == 0 then return gagnes end

    local max = (Config.Boucliers and Config.Boucliers.Max) or 0
    -- Condition sur l'ancien masque : deux appels simultanés ne donnent pas deux fois le gain
    local modifie = MySQL.update.await([[
        UPDATE `ash_vipdaily_joueurs` SET defis_semaine = ?, cles = cles + ?, boucliers = LEAST(boucliers + ?, ?)
        WHERE identifiant = ? AND semaine = ? AND defis_semaine = ?
    ]], { masque, cles, boucliers, max, cle, ligne.semaine, ligne.defis_semaine or 0 })
    if modifie ~= 1 then return {} end

    ligne.defis_semaine = masque
    ligne.cles = (ligne.cles or 0) + cles
    ligne.boucliers = math.min((ligne.boucliers or 0) + boucliers, max)
    for _, label in ipairs(gagnes) do
        notifier(source, _L('defi_reussi', label), 'success')
    end
    return gagnes
end

-- État envoyé à l'interface ---------------------------------------------------------------

--- connu (optionnel) : { vip, ligne } déjà vérifiés ou écrits par l'appelant : rien n'est relu
local function etat(source, joueur, cle, connu)
    local vip = connu and connu.vip or (estVip(source) == true)
    local ligne = connu and connu.ligne or ligneJoueur(source, cle, joueur.identifiant)
    if vip then validerDefis(source, cle, ligne) end

    local dejaRecupere = ligne.dernier_jour == jour(0)
    local disponible = vip and not dejaRecupere

    -- Coffre mis en avant : celui à ouvrir aujourd'hui, sinon celui de demain
    local prochaineSerie, bouclierPrevu
    if dejaRecupere then
        prochaineSerie, bouclierPrevu = (ligne.serie or 0) + 1, false
    else
        prochaineSerie, bouclierPrevu = serieSuivante(ligne)
    end
    local jourCycle = indexRecompense(prochaineSerie)
    -- Rang affiché : celui du coffre du jour. Coffre déjà ouvert : le rang d'aujourd'hui, pas déjà celui de demain.
    local serieAffichee = dejaRecupere and (ligne.serie or 0) or prochaineSerie
    local rang, indexRang = rangPour(serieAffichee)
    local rangSuivant = (Config.Rangs or {})[indexRang + 1]
    local recompenses = listeRecompenses()

    -- Demain : le coffre suivant celui d'aujourd'hui
    -- (coffre du jour déjà ouvert : le coffre mis en avant EST celui de demain)
    local serieDemain = dejaRecupere and prochaineSerie or prochaineSerie + 1
    local jourDemain = indexRecompense(serieDemain)
    local rangDemain = rangPour(serieDemain)
    local lotDemain = recompenses[jourDemain]

    local defis = {}
    for i, defi in ipairs(Config.Defis or {}) do
        local bit = 1 << (i - 1)
        defis[i] = {
            id = defi.id,
            label = defi.label,
            progression = math.min(progressionDefi(defi, ligne, source), defi.objectif),
            objectif = defi.objectif,
            fait = (ligne.defis_semaine or 0) & bit ~= 0,
            cles = defi.cles or 0,
            boucliers = defi.boucliers or 0,
        }
    end

    local legendaire = Config.CoffreLegendaire or {}

    return {
        vip = vip,
        disponible = disponible,
        dejaRecupere = dejaRecupere,
        serie = serieActive(ligne),
        jourCycle = jourCycle,
        -- La liste des jours ne part qu'à l'ouverture du panneau : après une action, l'interface garde la sienne
        recompenses = not connu and recompenses or nil,
        rang = { nom = rang.nom, mult = rang.mult },
        rangs = Config.Rangs or {},
        rangSuivant = rangSuivant and { nom = rangSuivant.nom, mult = rangSuivant.mult, dans = rangSuivant.min - serieAffichee } or nil,
        bonusMax = bonusMax(),
        bouclierPrevu = bouclierPrevu,
        boucliers = ligne.boucliers or 0,
        boucliersMax = (Config.Boucliers and Config.Boucliers.Max) or 0,
        cles = ligne.cles or 0,
        clesRequises = legendaire.Cles or 3,
        legendaire = {
            montant = legendaire.argent and math.floor(legendaire.argent.montant or 0) or 0,
            items = itemsAffichables(legendaire.items),
        },
        defis = defis,
        demain = {
            jour = jourDemain,
            gros = lotDemain and lotDemain.gros or false,
            max = lotDemain and lotDemain.argent and montantCoffre(lotDemain.argent.montant, rangDemain.mult, bonusMax()) or 0,
        },
    }
end

-- Distribution --------------------------------------------------------------------

--- Renvoie false + raison si rien n'a été remis (le jour est alors rendu au joueur)
--- Une erreur de l'inventaire ou du framework (joueur parti pendant l'ouverture, export en panne) vaut un refus :
--- elle ne doit pas interrompre la remise, sinon le jour resterait consommé sans rien donner.
local function essayer(quoi, fonction, ...)
    local ok, resultat = pcall(fonction, ...)
    if ok then return resultat == true end
    avertir(('%s en erreur : %s'):format(quoi, tostring(resultat)))
    return false
end

local function donnerRecompense(source, recompense, raison)
    local donnes, manques = {}, {}
    local premierItem = true

    -- Items d'abord : si le premier échoue (inventaire plein), rien n'a été donné
    for _, item in ipairs(recompense.items or {}) do
        local quantite = math.floor(tonumber(item.quantite) or 0)
        local nomValide = type(item.nom) == 'string' and item.nom ~= ''
        if nomValide and quantite > 0 then
            if essayer('remise de ' .. item.nom, Bridge.AddItem, source, item.nom, quantite) then
                donnes[#donnes + 1] = ('%dx %s'):format(quantite, item.label or item.nom)
            else
                if premierItem then return false, 'inventaire' end
                manques[#manques + 1] = item.label or item.nom
            end
            premierItem = false
        end
        -- Item mal configuré : déjà signalé dans la console au démarrage
    end

    local argent = recompense.argent
    if argent then
        local montant = math.floor(tonumber(argent.montant) or 0)
        local compte = argent.compte == 'cash' and 'cash' or 'bank'
        local texteArgent = ('$%d (%s)'):format(montant, compte == 'cash' and _L('liquide') or _L('banque'))
        if montant > 0 and montant <= Config.MontantMax then
            if essayer('versement', Bridge.AddMoney, source, compte, montant, raison or 'ash_vipdaily : récompense quotidienne') then
                donnes[#donnes + 1] = texteArgent
            else
                avertir(('versement de %s refusé par le framework pour le joueur %s'):format(texteArgent, source))
                manques[#manques + 1] = texteArgent
            end
        else
            avertir(('montant refusé (%s) : vérifiez Config.Recompenses / Config.MontantMax'):format(montant))
            manques[#manques + 1] = texteArgent
        end
    end

    if #donnes == 0 then return false, 'rien' end
    return true, donnes, manques
end

-- PNJ -------------------------------------------------------------------------------

--- La récompense ne se récupère qu'auprès du PNJ : position lue par le serveur, jamais envoyée par le client
local MARGE_PNJ = 2.0   -- tolérance (décalage de synchronisation de la position)
local function presDuPnj(source)
    local pnj = Config.Pnj
    if not pnj or not pnj.Actif then return true end
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end
    local c = pnj.Coords
    local distance = #(GetEntityCoords(ped) - vec3(c.x, c.y, c.z))
    return distance <= (pnj.Distance or 2.5) + MARGE_PNJ, distance
end

-- Actions ---------------------------------------------------------------------------

--- Coffre du jour : série (avec bouclier), rang, bonus tiré au sort, puis remise
local function ouvrirCoffreDuJour(source, joueur, cle)
    local aujourdhui = jour(0)
    local ligne = ligneJoueur(source, cle, joueur.identifiant)
    if ligne.dernier_jour == aujourdhui then
        notifier(source, _L('deja_recupere'), 'warning')
        return false
    end

    -- Un même Discord (donc un même rôle VIP) n'ouvre qu'un coffre par jour, même avec un autre compte Rockstar
    local discord = idDiscord(source)
    if discord and not discord:match('^%d+$') then discord = nil end
    if discord then
        local autre = MySQL.single.await(
            'SELECT identifiant FROM `ash_vipdaily_joueurs` WHERE discord = ? AND dernier_jour = ? AND identifiant <> ? LIMIT 1',
            { discord, aujourdhui, cle })
        if autre then
            notifier(source, _L('deja_recupere_discord'), 'warning')
            signalerTentative(source, ('coffre du jour déjà ouvert avec ce Discord (%s) sur un autre compte (%s)'):format(discord, autre.identifiant), 'discord')
            return false
        end
    end

    local serie, bouclierUtilise = serieSuivante(ligne)
    local indexJour = indexRecompense(serie)
    local recompense = Config.Recompenses[indexJour]
    local rang = rangPour(serie)
    local bonus = tirerBonus()
    local base = recompense.argent and math.floor(tonumber(recompense.argent.montant) or 0) or 0
    local montant = base > 0 and base <= Config.MontantMax and montantCoffre(base, rang.mult, bonus) or base
    local palier = recompense.gros == true and 1 or 0
    local semaine = semaineCourante()
    local boucliersDepart = ligne.nouvelle and ((Config.Boucliers and Config.Boucliers.Depart) or 0) or (ligne.boucliers or 0)
    local boucliersApres = boucliersDepart - (bouclierUtilise and 1 or 0)

    -- Réservation atomique du jour : même avec deux personnages / deux requêtes, une seule passe.
    -- Les compteurs de la semaine sont remis à zéro dans la même requête si la semaine a changé.
    MySQL.insert.await('INSERT IGNORE INTO `ash_vipdaily_joueurs` (identifiant, boucliers) VALUES (?, ?)', { cle, boucliersDepart })
    local modifie = MySQL.update.await([[
        UPDATE `ash_vipdaily_joueurs` SET
            dernier_jour = ?, serie = ?, total = total + 1, discord = ?,
            meilleure_serie = GREATEST(meilleure_serie, ?), boucliers = ?,
            coffres_semaine = IF(semaine = ?, coffres_semaine + 1, 1),
            palier_semaine  = IF(semaine = ?, palier_semaine + ?, ?),
            temps_semaine   = IF(semaine = ?, temps_semaine, 0),
            defis_semaine   = IF(semaine = ?, defis_semaine, 0),
            semaine = ?
        WHERE identifiant = ? AND (dernier_jour IS NULL OR dernier_jour <> ?)
    ]], { aujourdhui, serie, discord, serie, boucliersApres,
          semaine, semaine, palier, palier, semaine, semaine, semaine, cle, aujourdhui })

    if modifie ~= 1 then
        notifier(source, _L('deja_recupere'), 'warning')
        return false
    end

    -- Rend le jour au joueur (série, bouclier et compteurs de la semaine) quand rien n'a été donné
    local function rendreJour()
        MySQL.update.await([[
            UPDATE `ash_vipdaily_joueurs` SET dernier_jour = ?, serie = ?, total = total - 1, boucliers = ?,
                meilleure_serie = ?,
                coffres_semaine = GREATEST(coffres_semaine - 1, 0), palier_semaine = GREATEST(palier_semaine - ?, 0)
            WHERE identifiant = ?
        ]], { ligne.dernier_jour, ligne.serie or 0, boucliersDepart, ligne.meilleure_serie or 0, palier, cle })
    end

    -- Second contrôle du Discord, après la réservation : deux comptes qui ouvrent au même instant ont tous
    -- les deux passé le premier contrôle. Un seul garde son jour (le plus petit identifiant), l'autre est rendu.
    if discord then
        local autre = MySQL.single.await(
            'SELECT identifiant FROM `ash_vipdaily_joueurs` WHERE discord = ? AND dernier_jour = ? AND identifiant < ? LIMIT 1',
            { discord, aujourdhui, cle })
        if autre then
            rendreJour()
            notifier(source, _L('deja_recupere_discord'), 'warning')
            signalerTentative(source, ('coffre du jour ouvert au même instant avec ce Discord (%s) sur un autre compte (%s)'):format(discord, autre.identifiant), 'discord')
            return false
        end
    end

    local lot = { items = recompense.items, argent = recompense.argent and { compte = recompense.argent.compte, montant = montant } or nil }
    local ok, donnes, manques = donnerRecompense(source, lot, 'ash_vipdaily : coffre du jour')
    if not ok then
        rendreJour()
        notifier(source, donnes == 'inventaire' and _L('inventaire_plein') or _L('remise_impossible'), 'error')
        return false
    end

    -- La récompense est remise : une erreur dans la suite (messages, log, affichage) ne doit plus
    -- faire croire au joueur que l'ouverture a échoué.
    local okSuite, nouvelEtat = pcall(function()
        if bouclierUtilise then notifier(source, _L('bouclier_utilise', serie), 'inform') end
        notifier(source, _L('recupere', indexJour, table.concat(donnes, ', ')), 'success')
        if #manques > 0 then
            notifier(source, _L('items_manques', table.concat(manques, ', ')), 'warning')
        end

        logDiscord(_L('log_titre'), ('**%s** (%s, %s) — jour %d, série %d, rang %s ×%s, bonus ×%s\n%s%s'):format(
            (joueur.prenom or '') .. ' ' .. (joueur.nom or ''), tostring(joueur.identifiant), cle, indexJour, serie, rang.nom, rang.mult, bonus,
            table.concat(donnes, ', '),
            #manques > 0 and ('\n⚠ Non remis : ' .. table.concat(manques, ', ')) or ''
        ), #manques > 0 and 16753920 or 4054148)
        debug(('%s a ouvert le coffre du jour %d (bonus ×%s)'):format(cle, indexJour, bonus))

        -- Ligne telle qu'écrite ci-dessus (la semaine a été normalisée par ligneJoueur) : inutile de la relire
        suivis[source] = true
        local memeSemaine = ligne.semaine == semaine
        return etat(source, joueur, cle, {
            vip = true,
            ligne = {
                dernier_jour = aujourdhui, serie = serie, total = (ligne.total or 0) + 1,
                meilleure_serie = math.max(ligne.meilleure_serie or 0, serie), boucliers = boucliersApres, cles = ligne.cles or 0,
                semaine = semaine,
                coffres_semaine = memeSemaine and (ligne.coffres_semaine or 0) + 1 or 1,
                palier_semaine = memeSemaine and (ligne.palier_semaine or 0) + palier or palier,
                temps_semaine = memeSemaine and (ligne.temps_semaine or 0) or 0,
                defis_semaine = memeSemaine and (ligne.defis_semaine or 0) or 0,
            },
        })
    end)
    if not okSuite then
        avertir(('coffre du jour remis à %s, mais la suite a échoué : %s'):format(cle, tostring(nouvelEtat)))
        return false
    end
    nouvelEtat.revelation = {
        jour = indexJour,
        base = base,
        rang = { nom = rang.nom, mult = rang.mult },
        bonus = bonus,
        montant = montant,
        -- Gain ramené à Config.MontantMax : l'interface le dit au lieu d'afficher un calcul qui ne tombe pas juste
        plafonne = base > 0 and montant < math.floor(base * rang.mult * bonus / 100 + 1e-6) * 100,
        items = itemsAffichables(recompense.items),
        bouclierUtilise = bouclierUtilise,
    }
    return nouvelEtat
end

--- Coffre légendaire : consomme les clés, rendues si rien n'a pu être remis
local function ouvrirCoffreLegendaire(source, joueur, cle)
    local conf = Config.CoffreLegendaire
    if not conf then return false end
    local requises = math.max(1, math.floor(conf.Cles or 3))
    local modifie = MySQL.update.await(
        'UPDATE `ash_vipdaily_joueurs` SET cles = cles - ? WHERE identifiant = ? AND cles >= ?', { requises, cle, requises })
    if modifie ~= 1 then
        notifier(source, _L('cles_manquantes', requises), 'error')
        return false
    end

    local ok, donnes, manques = donnerRecompense(source, conf, 'ash_vipdaily : coffre légendaire')
    if not ok then
        MySQL.update.await('UPDATE `ash_vipdaily_joueurs` SET cles = cles + ? WHERE identifiant = ?', { requises, cle })
        notifier(source, donnes == 'inventaire' and _L('inventaire_plein') or _L('remise_impossible'), 'error')
        return false
    end

    -- Même protection que le coffre du jour : la récompense est remise, la suite ne doit plus annoncer un échec
    local okSuite, nouvelEtat = pcall(function()
        notifier(source, _L('legendaire_ouvert', table.concat(donnes, ', ')), 'success')
        if #manques > 0 then
            notifier(source, _L('items_manques', table.concat(manques, ', ')), 'warning')
        end
        logDiscord(_L('log_legendaire'), ('**%s** (%s)\n%s'):format((joueur.prenom or '') .. ' ' .. (joueur.nom or ''), cle, table.concat(donnes, ', ')), 16766720)
        return etat(source, joueur, cle, { vip = true })
    end)
    if not okSuite then
        avertir(('coffre légendaire remis à %s, mais la suite a échoué : %s'):format(cle, tostring(nouvelEtat)))
        return false
    end
    nouvelEtat.revelationLegendaire = {
        montant = conf.argent and math.floor(conf.argent.montant or 0) or 0,
        items = itemsAffichables(conf.items),
    }
    return nouvelEtat
end

-- Callbacks -------------------------------------------------------------------------

lib.callback.register('ash_vipdaily:server:ouvrir', function(source)
    if not autorise(source) then return false end
    if not pasTropRapide(source, derniereOuverture, Config.DelaiOuverture or 1000, true) then return false end
    local joueur = Bridge.GetPlayer(source)
    local cle = cleCompte(source)
    if not joueur or not cle then
        notifier(source, _L('personnage_non_charge'), 'error')
        return false
    end
    if not attendreBase() then
        notifier(source, _L('action_erreur'), 'error')
        return false
    end
    return etat(source, joueur, cle)
end)

lib.callback.register('ash_vipdaily:server:rappel', function(source)
    if not Config.RappelConnexion then return false end
    if not pasTropRapide(source, derniereOuverture, Config.DelaiOuverture or 1000, false) then return false end
    local joueur = Bridge.GetPlayer(source)
    local cle = cleCompte(source)
    if not joueur or not cle or not attendreBase() or estVip(source) ~= true then return false end
    return ligneJoueur(source, cle, joueur.identifiant).dernier_jour ~= jour(0)
end)

--- Résumé léger pour le menu pause (ash_pausemenu) : une seule lecture, sans défis ni notification.
--- Délai séparé du panneau : ouvrir le menu pause ne bloque pas le PNJ juste après.
lib.callback.register('ash_vipdaily:server:resume', function(source)
    if Config.StaffSeulement and not estStaff(source) then return false end
    if not pasTropRapide(source, derniereResume, 2000, false) then return false end
    local joueur = Bridge.GetPlayer(source)
    local cle = cleCompte(source)
    if not joueur or not cle or not attendreBase() then return false end
    local vip = estVip(source) == true
    -- Non VIP : rien à lire en base (le menu pause affiche seulement que le coffre est réservé aux VIP)
    if not vip then
        return { vip = false, disponible = false, dejaRecupere = false, serie = 0, secondes = secondesAvantReinit() }
    end
    local ligne = ligneJoueur(source, cle, joueur.identifiant)
    local dejaRecupere = ligne.dernier_jour == jour(0)
    return {
        vip = vip,
        disponible = vip and not dejaRecupere,
        dejaRecupere = dejaRecupere,
        serie = serieActive(ligne),
        secondes = secondesAvantReinit(),
    }
end)

local ACTIONS = { recuperer = ouvrirCoffreDuJour, legendaire = ouvrirCoffreLegendaire }

lib.callback.register('ash_vipdaily:server:action', function(source, data)
    if not autorise(source) then return false end
    if not pasTropRapide(source, dernierAppel, Config.DelaiActions, true) then return false end

    -- Actions acceptées ; le contenu des coffres est décidé ici, jamais par le client
    local action = type(data) == 'table' and ACTIONS[data.type]
    if not action then
        signalerTentative(source, 'action inconnue envoyée au serveur', 'action')
        return false
    end
    if not configValide or not attendreBase() then
        notifier(source, _L('action_erreur'), 'error')
        return false
    end
    local proche, distance = presDuPnj(source)
    if not proche then
        notifier(source, _L('trop_loin'), 'error')
        -- Sans commande, le panneau ne s'ouvre qu'au PNJ et se ferme en s'éloignant : une demande de loin est anormale
        if not Config.Commande or Config.Commande == '' then
            signalerTentative(source, ('ouverture de coffre demandée à %s m du PNJ'):format(distance and math.floor(distance) or '?'), 'distance')
        end
        return false
    end
    if verrou[source] then return false end
    verrou[source] = true

    -- Tout ce qui suit est protégé : une erreur (framework, Discord, base) ne laisse jamais le verrou pris
    local ok, resultat = pcall(function()
        local joueur = Bridge.GetPlayer(source)
        local cle = cleCompte(source)
        if not joueur or not cle then
            notifier(source, _L('personnage_non_charge'), 'error')
            return false
        end

        -- Statut VIP revérifié au moment d'ouvrir (pas de cache)
        local vip, erreurVip = estVip(source, true)
        if not vip then
            if erreurVip then
                avertir(('statut VIP de %s illisible : %s'):format(cle, erreurVip))
                notifier(source, _L('discord_indisponible'), 'error')
            else
                notifier(source, _L('pas_vip'), 'error')
            end
            return false
        end

        return action(source, joueur, cle)
    end)
    verrou[source] = nil
    if not ok then
        avertir(('action %s du joueur %s en erreur : %s'):format(data.type, source, tostring(resultat)))
        notifier(source, _L('action_erreur'), 'error')
        return false
    end
    return resultat
end)

-- Nettoyage ---------------------------------------------------------------------------

-- Redémarrage de la ressource : le temps de jeu en cours est enregistré avant de repartir de zéro
AddEventHandler('onResourceStop', function(ressource)
    if ressource ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do enregistrerTemps(tonumber(id), true) end
end)

AddEventHandler('playerDropped', function()
    enregistrerTemps(source, true)
    debutSession[source] = nil
    suivis[source] = nil
    derniereResume[source] = nil
    dernierAppel[source] = nil
    derniereOuverture[source] = nil
    verrou[source] = nil
    cacheVip[source] = nil
    dernierSignal[source] = nil
end)
