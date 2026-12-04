-- ash_vipdaily — client
-- Aucune boucle permanente : la ressource consomme 0.00 ms au repos
-- (le PNJ n'existe et la touche E n'est surveillée qu'à proximité).
-- Framework via Bridge (bridge/client.lua) : Bridge.OnPlayerLoaded(fonction).

local nuiOuverte = false

-- Notifications : ash_notify si démarrée, sinon ox_lib -------------------------

local TYPES_ASH = { inform = 'info', info = 'info', success = 'success', error = 'error', warning = 'warning' }
local secoursSignale = false

local function notifier(message, typeNotif, duree)
    local N = Config.Notifications or {}
    duree = duree or N.duree or 5000

    if (N.systeme or 'ash_notify') == 'ash_notify' then
        local ressource = N.ressource or 'ash_notify'
        if GetResourceState(ressource) == 'started' then
            local typeAsh = TYPES_ASH[typeNotif or 'inform'] or 'info'
            local son = N.son and N.son[typeAsh] or false
            local ok, err = pcall(function()
                exports[ressource]:SendAlert(_L('titre'), message, duree, typeAsh, son)
            end)
            if ok then return end
            print(('^1[ash_vipdaily] %s en erreur, ox_lib utilisé : %s^0'):format(ressource, tostring(err)))
        elseif not secoursSignale then
            secoursSignale = true
            print(('^3[ash_vipdaily] %s n\'est pas démarrée : notifications ox_lib utilisées^0'):format(ressource))
        end
    end
    lib.notify({ title = _L('titre'), description = message, type = typeNotif or 'inform', duration = duree })
end

-- Notifications envoyées par le serveur de cette ressource
RegisterNetEvent('ash_vipdaily:client:notifier', function(message, typeNotif)
    if type(message) ~= 'string' then return end
    notifier(message, typeNotif)
end)

local ouvertureEnCours = false   -- une seule demande au serveur à la fois (double appui sur E)

local function ouvrir()
    if nuiOuverte or ouvertureEnCours then return end
    ouvertureEnCours = true

    -- Le serveur vérifie les permissions et renvoie les données à afficher
    local ok, donnees = pcall(lib.callback.await, 'ash_vipdaily:server:ouvrir', false)
    ouvertureEnCours = false
    if not ok then
        print(('^1[ash_vipdaily] ouverture du panneau impossible : %s^0'):format(tostring(donnees)))
        return
    end
    if not donnees then return end

    nuiOuverte = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'ouvrir', titre = _L('titre'), donnees = donnees })
end

local function fermer()
    if not nuiOuverte then return end
    nuiOuverte = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'fermer' })
end

-- Callbacks NUI ---------------------------------------------------------------

RegisterNUICallback('fermer', function(_, cb)
    fermer()
    cb('ok')
end)

RegisterNUICallback('action', function(data, cb)
    -- Le serveur renvoie le nouvel état (ou false) : l'interface se met à jour sans rouvrir
    -- Protégé : sans réponse du serveur, l'interface reçoit quand même un refus (sinon le bouton reste bloqué)
    local ok, etat = pcall(lib.callback.await, 'ash_vipdaily:server:action', false, data)
    if not ok then
        print(('^1[ash_vipdaily] action sans réponse du serveur : %s^0'):format(tostring(etat)))
        etat = nil
    end
    cb({ ok = etat ~= false and etat ~= nil, etat = etat or nil })
end)

-- Commande (désactivée par défaut) ---------------------------------------------

if Config.Commande and Config.Commande ~= '' then
    RegisterCommand(Config.Commande, ouvrir, false)
    if Config.Touche ~= '' then
        RegisterKeyMapping(Config.Commande, _L('ouvrir'), 'keyboard', Config.Touche)
    end
end

-- PNJ ----------------------------------------------------------------------------

local pnj = Config.Pnj or {}
local ped, blip
local cibleOx = false
local texteAffiche = false

local dansZone = false       -- le joueur est à portée d'apparition du PNJ
local creationEnCours = false

local function supprimerPed()
    dansZone = false
    if not ped then return end
    if cibleOx then
        -- silence-ok: ox_target peut avoir été arrêté entre-temps, le PNJ doit être supprimé quand même
        pcall(function() exports.ox_target:removeLocalEntity(ped, 'ash_vipdaily_pnj') end)
        cibleOx = false
    end
    if DoesEntityExist(ped) then DeleteEntity(ped) end
    ped = nil
end

local function creerPed()
    dansZone = true
    if creationEnCours or (ped and DoesEntityExist(ped)) then return end
    creationEnCours = true
    local c = pnj.Coords
    local ok, modele = pcall(lib.requestModel, pnj.Modele, 10000)
    creationEnCours = false
    if not ok or not modele then
        print(('^3[ash_vipdaily] modèle du PNJ introuvable (%s) : vérifiez Config.Pnj.Modele^0'):format(tostring(pnj.Modele)))
        return
    end
    -- Le joueur est reparti pendant le chargement du modèle : pas de PNJ orphelin
    if not dansZone then
        SetModelAsNoLongerNeeded(modele)
        return
    end

    ped = CreatePed(4, modele, c.x, c.y, c.z - 1.0, c.w, false, false)
    SetModelAsNoLongerNeeded(modele)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    if pnj.Scenario and pnj.Scenario ~= '' then
        TaskStartScenarioInPlace(ped, pnj.Scenario, 0, true)
    end

    if GetResourceState('ox_target') == 'started' then
        exports.ox_target:addLocalEntity(ped, { {
            name = 'ash_vipdaily_pnj',
            icon = 'fa-solid fa-gift',
            label = _L('pnj_interagir'),
            distance = pnj.Distance or 2.5,
            onSelect = ouvrir,
        } })
        cibleOx = true
    end
end

local function cacherTexte()
    if texteAffiche then
        lib.hideTextUI()
        texteAffiche = false
    end
end

if pnj.Actif then
    local position = vec3(pnj.Coords.x, pnj.Coords.y, pnj.Coords.z)

    if pnj.Blip and pnj.Blip.Actif then
        blip = AddBlipForCoord(position.x, position.y, position.z)
        SetBlipSprite(blip, pnj.Blip.Sprite or 617)
        SetBlipColour(blip, pnj.Blip.Couleur or 27)
        SetBlipScale(blip, pnj.Blip.Taille or 0.8)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(pnj.Blip.Nom or _L('titre'))
        EndTextCommandSetBlipName(blip)
    end

    -- Le PNJ n'est créé que pour les joueurs proches
    lib.points.new({
        coords = position,
        distance = pnj.DistanceApparition or 60.0,
        onEnter = creerPed,
        onExit = supprimerPed,
    })

    -- Interaction : sans ox_target, touche E (surveillée seulement à quelques mètres du PNJ)
    lib.points.new({
        coords = position,
        distance = pnj.Distance or 2.5,
        nearby = function()
            -- Le joueur meurt panneau ouvert : on le ferme, sinon la souris reste captée
            if nuiOuverte and IsEntityDead(cache.ped) then fermer() end
            -- Pas d'interaction mort ou en véhicule (cache.* : valeurs tenues à jour par ox_lib, sans appel par frame)
            if cibleOx or nuiOuverte or cache.vehicle or IsEntityDead(cache.ped) then return cacherTexte() end
            if not texteAffiche then
                lib.showTextUI(_L('pnj_touche'))
                texteAffiche = true
            end
            if IsControlJustReleased(0, 38) then
                cacherTexte()
                ouvrir()
            end
        end,
        onExit = function()
            cacherTexte()
            fermer()   -- le joueur s'éloigne du PNJ : le panneau se ferme
        end,
    })
end

-- Export : place un point GPS sur le PNJ (utilisé par le bouton du menu pause ash_pausemenu)
-- Renvoie false si le PNJ est désactivé (l'appelant peut alors ouvrir le panneau autrement).
exports('GuiderVersPnj', function()
    if not pnj.Actif then return false end
    SetNewWaypoint(pnj.Coords.x, pnj.Coords.y)
    notifier(_L('gps_pnj'), 'inform')
    return true
end)

-- Sécurité : on rend la main au joueur si la ressource s'arrête NUI ouverte
AddEventHandler('onResourceStop', function(ressource)
    if ressource ~= GetCurrentResourceName() then return end
    if nuiOuverte then SetNuiFocus(false, false) end
    cacherTexte()
    supprimerPed()
    if blip then RemoveBlip(blip) end
end)

-- Rappel à la connexion (un seul appel serveur, aucune boucle) ------------------

Bridge.OnPlayerLoaded(function()
    -- Départ du compteur de temps de jeu (défi de la semaine) : le serveur revérifie le personnage
    TriggerServerEvent('ash_vipdaily:server:personnageCharge')
    if not Config.RappelConnexion then return end
    SetTimeout(15000, function()
        if lib.callback.await('ash_vipdaily:server:rappel', false) then
            notifier(_L('rappel'), 'inform', 10000)
        end
    end)
end)
