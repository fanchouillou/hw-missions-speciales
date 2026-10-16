# hw-missions-speciales.ps1
# Filet des MISSIONS SPECIALES Hero Wars pour #missions-secretes-codes des Patriotes (FM, 09/10/2026).
# Ce salon recopie le salon suivi Hero Wars Alliance #special-tasksmissions (dailies + speciales), qui
# saute parfois une speciale (09/10/2026 : mission 3-9 annoncee sur Telegram a 11:59 UTC, jamais relayee).
#  1. lit le canal Telegram officiel Nexters (https://t.me/s/herowarsalliance) : une speciale s'ecrit
#     "Otpravlyaysya v missiyu 3-9 (...) ... do 05:00 (MSK) 11 oktyabrya" (accusatif "missiyu") ; la DAILY
#     s'ecrit "Ezhednevnyy PODAROK - Missiya 2-4" (nominatif).
#     REGLE FM du 16/10/2026 : daily ET speciale, et AUCUNE notion d'echeance (ni lue, ni supposee) : la
#     PREMIERE fois qu'une mission apparait sur Telegram, elle arrive dans le salon, UNE fois et une seule.
#     "Apparait" = annonce Telegram publiee depuis moins de $NewHours (le script passe toutes les heures ;
#     sans cette borne, une annonce de juillet jamais relayee serait postee aujourd'hui).
#  2. lit le salon par le bot "Lecteur Patriotes" (lecture seule de ce salon) : messages du salon suivi
#     (webhook_id 1529613023197663242) qui contiennent le numero de mission.
#  3. mission nouvelle, absente du relais officiel, annoncee depuis plus de $GraceMinutes :
#     notre webhook la poste. Le relais officiel arrive ensuite : notre message est SUPPRIME (pas de doublon).
# Lance toutes les heures. Pas de Claude, pas de token.
# Depuis le 11/10/2026 : tourne aussi sur GitHub Actions (PC eteint) ; secrets par variables d'environnement
# LECTEUR_BOT_TOKEN et MISSIONS_WEBHOOK_URL, sinon fichiers locaux :
# discord-lecteur-patriotes.json { bot_token } ; discord-patriotes-missions.json { webhook_url }
# SANS ETAT depuis le 11/10/2026 : "deja postee par nous" se lit dans le salon (messages de NOTRE webhook),
# plus dans un fichier (necessaire pour GitHub, ou rien ne persiste entre deux passages).
# Trace : %USERPROFILE%\.claude\logs\hw-codes.log (sur GitHub : sortie console seulement)
# ASCII only (PowerShell 5.1) : cyrillique construit par points de code. Heure affichee = UTC (heure du jeu).

param(
    [switch]$DryRun,
    [int]$GraceMinutes = 60,
    [int]$MaxPages = 2,
    [int]$NewHours = 48
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$utf8 = New-Object System.Text.UTF8Encoding($false)
$homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
$secretDir = Join-Path $homeDir '.claude\secrets'
$botFile = Join-Path $secretDir 'discord-lecteur-patriotes.json'
$hookFile = Join-Path $secretDir 'discord-patriotes-missions.json'
$logFile = $null
if (-not $env:GITHUB_ACTIONS) {
    $logDir = Join-Path $homeDir '.claude\logs'
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force $logDir | Out-Null }
    $logFile = Join-Path $logDir 'hw-codes.log'
}
$channelId = '1522203956300742736'
$officialWebhookId = '1529613023197663242'
$ourWebhookId = '1558232679521189898'   # robot "Les Patriotes Francais" de ce salon
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126 Safari/537.36'
$botUa = 'DiscordBot (https://hwa.nexters.com, 1.0)'   # sans cet en-tete Discord repond 40333
function Write-Trace([string]$msg) {
    if ($logFile) { [IO.File]::AppendAllText($logFile, (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' MISSIONS ' + $msg + "`r`n", $utf8) }
    Write-Output $msg
}

function ConvertFrom-CodePoints([int[]]$cp) { return -join ($cp | ForEach-Object { [char]$_ }) }
$missionWord = ConvertFrom-CodePoints @(1084, 1080, 1089, 1089, 1080, 1102)   # missiyu (accusatif, speciale)
$dailyWord = ConvertFrom-CodePoints @(1084, 1080, 1089, 1089, 1080, 1103)     # missiya (nominatif, daily)
$now = [DateTimeOffset]::UtcNow

# ---------- 1. Telegram : missions annoncees depuis moins de $NewHours ----------
$specials = @{}   # 'S3-9' / 'D3-12' -> @{ Mission; Daily; PostDate; Post }
$url = 'https://t.me/s/herowarsalliance'
for ($pg = 0; $pg -lt $MaxPages; $pg++) {
    $r = Invoke-WebRequest -Uri $url -UseBasicParsing -UserAgent $ua -TimeoutSec 30
    $html = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
    $minId = [int]::MaxValue
    foreach ($b in ($html -split 'tgme_widget_message_wrap')) {
        $mId = [regex]::Match($b, 'data-post="herowarsalliance/(\d+)"')
        if (-not $mId.Success) { continue }
        $postId = [int]$mId.Groups[1].Value
        if ($postId -lt $minId) { $minId = $postId }
        $mDate = [regex]::Match($b, 'datetime="([^"]+)"')
        $mText = [regex]::Match($b, '(?s)tgme_widget_message_text[^>]*>(.*?)</div>')
        if (-not ($mDate.Success -and $mText.Success)) { continue }
        $postDate = [DateTimeOffset]::Parse($mDate.Groups[1].Value)
        $text = [Net.WebUtility]::HtmlDecode(($mText.Groups[1].Value -replace '<br\s*/?>', "`n" -replace '<[^>]+>', ''))
        # Regle FM du 16/10/2026 : aucune echeance. Toute annonce de mission (speciale ou daily) publiee
        # depuis moins de $NewHours est nouvelle et part UNE fois dans le salon.
        if ($postDate -lt $now.AddHours(-$NewHours)) { continue }
        foreach ($p in [regex]::Matches($text, '(?i)(' + $missionWord + '|' + $dailyWord + ')\s+(\d{1,2}-\d{1,2})')) {
            $isDaily = $p.Groups[1].Value.ToLower() -eq $dailyWord.ToLower()
            $k = $p.Groups[2].Value
            $key = $(if ($isDaily) { 'D' } else { 'S' }) + $k
            if (-not $specials.ContainsKey($key) -or $specials[$key].Post -lt $postId) {
                $specials[$key] = @{ Mission = $k; Daily = $isDaily; PostDate = $postDate; Post = $postId }
            }
        }
    }
    if ($minId -eq [int]::MaxValue) {
        # page sans aucun message : Telegram bloque ou a change sa page ; on echoue au lieu de dire "rien"
        if ($pg -eq 0) { throw 'Telegram : aucun message lu sur t.me/s/herowarsalliance' }
        break
    }
    $url = 'https://t.me/s/herowarsalliance?before=' + $minId
}

# ---------- 2. Salon des Patriotes, lu par le bot ----------
$bot = if ($env:LECTEUR_BOT_TOKEN) { $env:LECTEUR_BOT_TOKEN } else { (Get-Content $botFile -Raw | ConvertFrom-Json).bot_token }
# on remonte le salon jusqu'a 12 h avant la plus ancienne annonce encore valable (une speciale court
# parfois 3 semaines : 50 messages ne suffisent pas pour savoir si le relais officiel l'a deja postee)
$oldest = $now.AddDays(-1)
foreach ($sp in $specials.Values) { if ($sp.PostDate.AddHours(-12) -lt $oldest) { $oldest = $sp.PostDate.AddHours(-12) } }
$msgs = @(); $before = ''
for ($i = 0; $i -lt 20; $i++) {
    $raw = Invoke-RestMethod -Uri ("https://discord.com/api/v10/channels/$channelId/messages?limit=100" + $before) -Headers @{ Authorization = "Bot $bot" } -UserAgent $botUa -TimeoutSec 30
    $page = @($raw | ForEach-Object { $_ })   # PS 5.1 rend le tableau JSON comme UN seul objet : on le deplie
    if ($page.Count -eq 0) { break }
    $msgs += $page
    $last = $page[$page.Count - 1]
    if ([DateTimeOffset]::Parse([string]$last.timestamp) -lt $oldest -or $page.Count -lt 100) { break }
    $before = '&before=' + $last.id
}
# Speciales relayees par le serveur officiel SANS passer par Telegram : message nu "2-8" (une daily
# porte "2-8 daily"). Elles entrent aussi dans la liste pour etre reecrites avec le prefixe.
foreach ($m in $msgs) {
    if ([string]$m.webhook_id -ne $officialWebhookId) { continue }
    $ts = [DateTimeOffset]::Parse([string]$m.timestamp)
    if ($ts -lt $now.AddHours(-$NewHours)) { continue }
    $mm = [regex]::Match(([string]$m.content).Trim(), '^(\d{1,2}-\d{1,2})$')
    if ($mm.Success -and -not $specials.ContainsKey('S' + $mm.Groups[1].Value)) {
        $specials['S' + $mm.Groups[1].Value] = @{ Mission = $mm.Groups[1].Value; Daily = $false; PostDate = $ts; Post = 0 }
    }
}
function Find-Messages($sp, [string]$webhookId) {
    # messages de ce webhook qui citent la mission, depuis 12 h avant l'annonce ; une speciale et une
    # daily peuvent porter le meme numero : le relais officiel ecrit "daily" sur les dailies, nous
    # ecrivons "speciale" / "quotidienne"
    $rx = '(?<![\d-])' + [regex]::Escape($sp.Mission) + '(?!\d)'
    $found = @()
    foreach ($m in $msgs) {
        if ([string]$m.webhook_id -ne $webhookId) { continue }
        if ([DateTimeOffset]::Parse([string]$m.timestamp) -lt $sp.PostDate.AddHours(-12)) { continue }
        $c = [string]$m.content
        if ($c -notmatch $rx) { continue }
        if ($webhookId -eq $officialWebhookId) { $isD = $c -match '(?i)daily' } else { $isD = $c -match '(?i)quotidienne' }
        if ($isD -eq [bool]$sp.Daily) { $found += $m }
    }
    return ,$found
}

# ---------- 3. Publication, suppression (sans etat : on lit le salon) ----------
# Regle FM du 16/10/2026 : une mission apparait UNE fois. Speciale : toujours NOTRE message, prefixe
# "Mission speciale", et la copie nue du relais officiel est supprimee (par le bot lecteur, droit
# "Gerer les messages" sur ce salon). Daily : le relais officiel suffit ; s'il manque, notre message,
# supprime quand le relais arrive.
$hook = $null
if ($env:MISSIONS_WEBHOOK_URL) { $hook = $env:MISSIONS_WEBHOOK_URL }
elseif (Test-Path $hookFile) { $hook = (Get-Content $hookFile -Raw | ConvertFrom-Json).webhook_url }
function Send-Hook([string]$method, [string]$uri, [string]$text) {
    $body = @{ content = $text; flags = 4; allowed_mentions = @{ parse = @() } } | ConvertTo-Json -Depth 4
    return Invoke-RestMethod -Method $method -Uri $uri -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 30
}
function Remove-Official($list) {
    # rend $true si toutes les copies du relais officiel ont ete supprimees
    foreach ($m in $list) {
        try { Invoke-RestMethod -Method Delete -Uri ("https://discord.com/api/v10/channels/$channelId/messages/" + $m.id) -Headers @{ Authorization = "Bot $bot" } -UserAgent $botUa -TimeoutSec 30 | Out-Null }
        catch { return $false }
    }
    return $true
}
$gift = [char]::ConvertFromUtf32(0x1F381); $eA = [char]0xE9
$report = @()
foreach ($sp in ($specials.Values | Sort-Object { $_.PostDate })) {
    $off = Find-Messages $sp $officialWebhookId
    $mine = Find-Messages $sp $ourWebhookId
    $kind = if ($sp.Daily) { 'Mission quotidienne ' } else { 'Mission sp' + $eA + 'ciale ' }
    $text = "$gift **" + $kind + $sp.Mission + '** : joue-la puis ouvre ta messagerie du jeu'
    $label = $(if ($sp.Daily) { 'daily ' } else { 'speciale ' }) + $sp.Mission
    if ($sp.Daily) {
        if ($off.Count -gt 0) {
            if ($mine.Count -gt 0 -and $hook -and -not $DryRun) { foreach ($m in $mine) { Invoke-RestMethod -Method Delete -Uri ($hook + '/messages/' + $m.id) -TimeoutSec 30 | Out-Null } }
            $report += ($label + ' relayee par le serveur officiel' + $(if ($mine.Count -gt 0) { ' : notre message supprime' } else { '' }))
            continue
        }
        if ($mine.Count -gt 0) { $report += ($label + ' deja postee par nous'); continue }
        if ($now -lt $sp.PostDate.AddMinutes($GraceMinutes)) { $report += ($label + ' : on attend le relais'); continue }
        if ($DryRun -or -not $hook) { $report += ($label + ' A POSTER : ' + $text); continue }
        $r = Send-Hook 'POST' ($hook + '?wait=true') $text
        $report += ($label + ' postee (message ' + $r.id + ')')
        continue
    }
    # speciale
    if ($mine.Count -eq 0 -and $off.Count -eq 0 -and $now -lt $sp.PostDate.AddMinutes($GraceMinutes)) {
        $report += ($label + ' : on attend le relais'); continue
    }
    if ($DryRun -or -not $hook) {
        $report += ($label + $(if ($mine.Count -eq 0) { ' A POSTER : ' + $text } else { ' deja postee par nous' }) + $(if ($off.Count -gt 0) { ' ; copie officielle A SUPPRIMER' } else { '' }))
        continue
    }
    $posted = $null
    if ($mine.Count -eq 0) { $posted = Send-Hook 'POST' ($hook + '?wait=true') $text }
    if ($off.Count -gt 0) {
        if (Remove-Official $off) { $report += ($label + $(if ($posted) { ' postee' } else { '' }) + ' ; copie officielle supprimee') }
        else {
            # pas le droit de supprimer : on retire la NOTRE pour ne pas doubler
            if ($posted) { Invoke-RestMethod -Method Delete -Uri ($hook + '/messages/' + $posted.id) -TimeoutSec 30 | Out-Null }
            $report += ($label + ' : SUPPRESSION REFUSEE (droit Gerer les messages du bot lecteur ?), copie officielle laissee')
        }
    } elseif ($posted) { $report += ($label + ' postee (message ' + $posted.id + ')') }
    else { $report += ($label + ' deja postee par nous') }
}
if ($report.Count -eq 0) { $report = @('aucune mission nouvelle') }
if (-not $hook -and -not $DryRun) { $report += 'SANS WEBHOOK (secret absent) : rien publie' }
Write-Trace (($report -join ' ; ') + ' (telegram+salon=' + $specials.Count + ' salon=' + $msgs.Count + ')')
