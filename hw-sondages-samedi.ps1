# hw-sondages-samedi.ps1
# Sondages de presence des Patriotes, DECLENCHES PAR UN GENERAL OU UN ADMIN (FM, 05/12/2026).
# Un general (ou admin) ecrit un ordre dans le salon prive #reglages-sondages ; au passage suivant, le bot
# "Lecteur Patriotes" publie dans #forts-et-guerre des SONDAGES NATIFS Discord (choix multiples) + bouclier.
# On attaque au creneau ou il y a le plus de monde (demande du maitre de guilde Clesch).
#
# ORDRES (16/12/2026, FM : "toutes les heures", puis "fort nuit, fort journee, fort soir", bornes dictees par FM) :
#   fort / guerre seul           -> RIEN (FM, 16/12/2026 : "ce sont 3 commandes distinctes")
#   fort nuit                    -> 0h a 7h
#   fort journee (ou jour)       -> 8h a 15h
#   fort soir                    -> 16h a 23h
#   guerre nuit soir             -> plusieurs plages, un sondage par plage
# Une plage = 8 heures + le bouclier = 9 reponses (Discord plafonne a 10).
# Derniere case : bouclier pour la GUERRE, "Pas dispo" pour les FORTS (FM 16/12/2026) ; la mention @Membre seulement dans le 1er (un seul ping).
#
# SANS ETAT : un message deja traite porte la reaction OK du bot ; un ordre de plus de $MaxAgeHours
# heures est ignore (panne longue : on ne publie pas un vieux sondage).
# Lance par GitHub Actions toutes les 5 min (workflow sondages.yml, depot public).
# Essai hors ligne, sans Discord : -Simule "fort nuit" (imprime les sondages qui partiraient).
# Secret : LECTEUR_BOT_TOKEN (variable d'environnement), sinon discord-lecteur-patriotes.json { bot_token }.
# ASCII (hors marque BOM) : accents et emojis en echappements JSON \uXXXX ou [char].

param(
    [switch]$DryRun,
    [string]$Simule,
    [string]$Publie,          # publication directe d'un ordre (FM le demande a Claude), ex. -Publie "fort nuit"
    [int]$MaxAgeHours = 6,
    [int]$DurationHours = 48
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$PollChannel = '1578386661027483708'   # #forts-et-guerre
$OrderChannel = '1578553402080886925'  # #reglages-sondages (prive generaux + admins)
$MembreRole = '1520183560634372196'    # @Membre

# Plages, dans l'ordre de publication. Changer les bornes ici seulement.
$plages = [ordered]@{
    nuit    = @{ hours = 0..7;   label = 'nuit, de 0h \u00e0 7h' }
    journee = @{ hours = 8..15;  label = 'journ\u00e9e, de 8h \u00e0 15h' }
    soir    = @{ hours = 16..23; label = 'soir, de 16h \u00e0 23h' }
}
$bouclier = '{"poll_media":{"text":"Je ne participe pas, je mets un bouclier","emoji":{"name":"\ud83d\udee1\ufe0f"}}}'
$questions = @{
    fort   = 'Attaque de Fort : \u00e0 quelle(s) heure(s) es-tu dispo ?'   # 16/12/2026 FM ; sans emoji (le mobile affichait :european_castle:)
    guerre = '\u2694\ufe0f Guerre de guilde : \u00e0 quelle(s) heure(s) es-tu dispo ?'
}

# Lit un ordre. Rend $null si ce n'est pas un ordre, sinon @{ type; plages }.
function Read-Ordre([string]$content) {
    # minuscules, accents retires (journee = journee), ponctuation en espaces
    $t = $content.Trim().ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
    $t = ($t -replace '\p{Mn}', '') -replace '[^a-z ]', ' '
    $words = @($t -split '\s+' | Where-Object { $_ -and $_ -notin 'de', 'guilde', 'et', 'la', 'le' })
    if ($words.Count -eq 0) { return $null }
    if ($words[0] -match '^forts?$') { $type = 'fort' }
    elseif ($words[0] -match '^guerres?$') { $type = 'guerre' }
    else { return $null }
    $sel = @()
    foreach ($w in ($words | Select-Object -Skip 1)) {
        switch -regex ($w) {
            '^nuits?$'             { $k = 'nuit' }
            '^(journees?|jours?)$' { $k = 'journee' }
            '^soirs?$'             { $k = 'soir' }
            default                { return $null }   # mot inconnu : pas un ordre, on ne publie rien
        }
        if ($sel -notcontains $k) { $sel += $k }
    }
    if ($sel.Count -eq 0) { return $null }   # 16/12/2026 FM : 3 commandes distinctes, "fort" seul ne publie rien
    # toujours dans l'ordre nuit, journee, soir
    $sel = @($plages.Keys | Where-Object { $sel -contains $_ })
    return @{ type = $type; plages = $sel }
}

function Build-Bodies($ordre) {
    $bodies = @()
    for ($i = 0; $i -lt $ordre.plages.Count; $i++) {
        $p = $plages[$ordre.plages[$i]]
        $ans = (($p.hours | ForEach-Object { '{"poll_media":{"text":"' + $_ + 'h"}}' }) -join ',')
        if ($ordre.type -eq 'guerre') { $ans += ',' + $bouclier }   # 16/12/2026 FM : le bouclier n'a pas de sens pour les forts
        else { $ans += ',{"poll_media":{"text":"Pas dispo"}}' }   # 16/12/2026 FM : case pas dispo pour les forts
        if ($i -eq 0) {
            $head = '"content":"<@&' + $MembreRole + '>","allowed_mentions":{"roles":["' + $MembreRole + '"]},'
        } else {
            $head = '"allowed_mentions":{"parse":[]},'
        }
        $q = $questions[$ordre.type] + ' (' + $p.label + ')'
        $bodies += '{' + $head + '"poll":{"question":{"text":"' + $q + '"},"answers":[' + $ans + '],' +
            '"duration":' + $DurationHours + ',"allow_multiselect":true,"layout_type":1}}'
    }
    return $bodies
}

if ($Simule) {
    $o = Read-Ordre $Simule
    if (-not $o) { Write-Output "Pas un ordre : '$Simule'"; return }
    foreach ($b in (Build-Bodies $o)) {
        $p = ($b | ConvertFrom-Json).poll
        Write-Output ("{0} | {1} reponses | {2}" -f $p.question.text, $p.answers.Count, (($p.answers | ForEach-Object { $_.poll_media.text }) -join ' / '))
    }
    return
}

$token = $env:LECTEUR_BOT_TOKEN
if (-not $token) {
    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
    $f = Join-Path $homeDir '.claude\secrets\discord-lecteur-patriotes.json'
    $j = Get-Content $f -Raw | ConvertFrom-Json
    $token = ($j.PSObject.Properties | Where-Object { $_.Name -match 'token' } | Select-Object -First 1).Value
}
if (-not $token) { throw 'Jeton du bot introuvable' }
$h = @{ Authorization = "Bot $token"; 'User-Agent' = 'DiscordBot (x, 1)' }
$base = 'https://discord.com/api/v10/channels'
$ok = '%E2%9C%85'   # emoji de reaction "traite"

if ($Publie) {
    $o = Read-Ordre $Publie
    if (-not $o) { throw "Pas un ordre : '$Publie'" }
    foreach ($body in (Build-Bodies $o)) {
        $r = Invoke-RestMethod "$base/$PollChannel/messages" -Method Post -Headers $h -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body))
        Write-Output "Sondage publie (message $($r.id)) : $Publie"
        Start-Sleep -Seconds 1
    }
    return
}

# 05/12/2026 : Invoke-RestMethod rend le tableau JSON comme UN seul objet ; @(...) ne le deplie pas.
# Avec 2 ordres ("Fort" puis "Guerre"), le script lisait "fort guerre" et ne trouvait rien.
# Le passage par le pipeline (ForEach-Object) deplie un message par element.
$raw = Invoke-RestMethod "$base/$OrderChannel/messages?limit=20" -Headers $h
$msgs = @($raw | ForEach-Object { $_ })
[array]::Reverse($msgs)
$limit = (Get-Date).ToUniversalTime().AddHours(-$MaxAgeHours)
$done = 0
foreach ($m in $msgs) {
    if ($m.author.bot) { continue }
    $ordre = Read-Ordre ([string]$m.content)
    if (-not $ordre) { continue }
    if ($m.timestamp -is [datetime]) { $ts = $m.timestamp.ToUniversalTime() }
    else { $ts = [DateTimeOffset]::Parse([string]$m.timestamp).UtcDateTime }
    if ($ts -lt $limit) { continue }
    $deja = @($m.reactions | Where-Object { $_.me -and $_.emoji.name -eq [string][char]0x2705 }).Count -gt 0
    if ($deja) { continue }
    foreach ($body in (Build-Bodies $ordre)) {
        if ($DryRun) { Write-Output "[DryRun] ordre '$($m.content)' de $($m.author.username) -> $body"; continue }
        $r = Invoke-RestMethod "$base/$PollChannel/messages" -Method Post -Headers $h -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body))
        Write-Output "Sondage '$($ordre.type)' publie (message $($r.id)), ordre de $($m.author.username)"
        Start-Sleep -Seconds 1
    }
    if (-not $DryRun) { Invoke-RestMethod "$base/$OrderChannel/messages/$($m.id)/reactions/$ok/@me" -Method Put -Headers $h | Out-Null }
    $done++
}
if ($done -eq 0) { Write-Output 'Aucun ordre "fort" ou "guerre" a traiter.' }
