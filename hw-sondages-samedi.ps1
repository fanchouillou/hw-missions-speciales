# hw-sondages-samedi.ps1
# Sondages de presence des Patriotes, DECLENCHES PAR UN GENERAL OU UN ADMIN (FM, 05/12/2026).
# Un general (ou admin) ecrit simplement "fort" ou "guerre" dans le salon prive #reglages-sondages ;
# au passage suivant, le bot "Lecteur Patriotes" publie dans #jour-6-forts-et-guerre un SONDAGE NATIF
# Discord qui mentionne @Membre : 8 horaires cochables (choix multiples) + bouclier. On attaque au
# creneau ou il y a le plus de monde (demande du maitre de guilde Clesch).
# SANS ETAT : un message deja traite porte la reaction OK du bot ; un ordre de plus de $MaxAgeHours
# heures est ignore (panne longue : on ne publie pas un vieux sondage).
# Lance par GitHub Actions toutes les 5 min (workflow sondages.yml, depot public) ; -DryRun pour essayer.
# Secret : LECTEUR_BOT_TOKEN (variable d'environnement), sinon discord-lecteur-patriotes.json { bot_token }.
# ASCII (hors marque BOM) : accents et emojis en echappements JSON \uXXXX.

param(
    [switch]$DryRun,
    [int]$MaxAgeHours = 6,
    [int]$DurationHours = 48
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$PollChannel = '1578386661027483708'   # #jour-6-forts-et-guerre
$OrderChannel = '1578553402080886925'  # #reglages-sondages (prive generaux + admins)
$MembreRole = '1520183560634372196'    # @Membre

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

$hours = '3h','9h','10h','11h','14h','15h','16h','17h'
$ans = ($hours | ForEach-Object { '{"poll_media":{"text":"' + $_ + '"}}' }) -join ','
$ans += ',{"poll_media":{"text":"Je ne participe pas, je mets un bouclier","emoji":{"name":"\ud83d\udee1\ufe0f"}}}'
$questions = @{
    fort   = '\ud83c\udff0 Forts : \u00e0 quelle(s) heure(s) es-tu dispo ?'
    guerre = '\u2694\ufe0f Guerre de guilde : \u00e0 quelle(s) heure(s) es-tu dispo ?'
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
    $txt = ([string]$m.content).Trim().ToLowerInvariant() -replace '[^a-z ]', ''
    $type = $null
    if ($txt -match '^\s*forts?\s*$') { $type = 'fort' }
    elseif ($txt -match '^\s*guerres?( de guilde)?\s*$') { $type = 'guerre' }
    if (-not $type) { continue }
    if ($m.timestamp -is [datetime]) { $ts = $m.timestamp.ToUniversalTime() }
    else { $ts = [DateTimeOffset]::Parse([string]$m.timestamp).UtcDateTime }
    if ($ts -lt $limit) { continue }
    $deja = @($m.reactions | Where-Object { $_.me -and $_.emoji.name -eq [string][char]0x2705 }).Count -gt 0
    if ($deja) { continue }
    $body = '{"content":"<@&' + $MembreRole + '>","allowed_mentions":{"roles":["' + $MembreRole + '"]},' +
        '"poll":{"question":{"text":"' + $questions[$type] + '"},"answers":[' + $ans + '],' +
        '"duration":' + $DurationHours + ',"allow_multiselect":true,"layout_type":1}}'
    if ($DryRun) { $done++; Write-Output "[DryRun] ordre '$type' de $($m.author.username) -> $body"; continue }
    $r = Invoke-RestMethod "$base/$PollChannel/messages" -Method Post -Headers $h -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body))
    Invoke-RestMethod "$base/$OrderChannel/messages/$($m.id)/reactions/$ok/@me" -Method Put -Headers $h | Out-Null
    Write-Output "Sondage '$type' publie (message $($r.id)), ordre de $($m.author.username)"
    $done++
}
if ($done -eq 0) { Write-Output 'Aucun ordre "fort" ou "guerre" a traiter.' }
