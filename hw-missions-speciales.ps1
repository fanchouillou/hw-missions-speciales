# hw-missions-speciales.ps1
# Filet des MISSIONS SPECIALES Hero Wars pour #missions-secretes-codes des Patriotes (FM, 09/10/2026).
# Ce salon recopie le salon suivi Hero Wars Alliance #special-tasksmissions (dailies + speciales), qui
# saute parfois une speciale (09/10/2026 : mission 3-9 annoncee sur Telegram a 11:59 UTC, jamais relayee).
#  1. lit le canal Telegram officiel Nexters (https://t.me/s/herowarsalliance) : une speciale s'ecrit
#     "Otpravlyaysya v missiyu 3-9 (...) ... do 05:00 (MSK) 11 oktyabrya" (accusatif "missiyu") ; la DAILY
#     s'ecrit "Ezhednevnyy PODAROK - Missiya 2-4" (nominatif) et n'est jamais reprise ici.
#  2. lit le salon par le bot "Lecteur Patriotes" (lecture seule de ce salon) : messages du salon suivi
#     (webhook_id 1529613023197663242) qui contiennent le numero de mission.
#  3. speciale encore valable, absente du relais officiel, annoncee depuis plus de $GraceMinutes :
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
    [int]$MaxPages = 3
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
$monthStems = @(
    @(1103, 1085, 1074), @(1092, 1077, 1074), @(1084, 1072, 1088), @(1072, 1087, 1088),
    @(1084, 1072, 1103), @(1080, 1102, 1085), @(1080, 1102, 1083), @(1072, 1074, 1075),
    @(1089, 1077, 1085), @(1086, 1082, 1090), @(1085, 1086, 1103), @(1076, 1077, 1082)) | ForEach-Object { ConvertFrom-CodePoints $_ }
$missionWord = ConvertFrom-CodePoints @(1084, 1080, 1089, 1089, 1080, 1102)   # missiyu (accusatif)
$untilWord = ConvertFrom-CodePoints @(1076, 1086)                            # do (= jusqu'au)
$msk = [TimeSpan]::FromHours(3)
$now = [DateTimeOffset]::UtcNow

function Get-Month([string]$w) {
    for ($i = 0; $i -lt 12; $i++) { if ($w.ToLower().StartsWith($monthStems[$i])) { return $i + 1 } }
    return 0
}

# ---------- 1. Telegram : speciales encore valables ----------
$specials = @{}   # '3-9' -> @{ Mission; Expiry; PostDate; Post }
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
        foreach ($p in [regex]::Matches($text, $missionWord + '\s+(\d{1,2}-\d{1,2})')) {
            $seg = $text.Substring($p.Index, [Math]::Min(260, $text.Length - $p.Index))
            $d = 0; $mon = 0; $hh = 23; $mm = 59
            # "do 05:00 (MSK) 11 oktyabrya" (forme vue le 09/10/2026) ou "do 11 oktyabrya, 05:00"
            $mA = [regex]::Match($seg, '(?i)' + $untilWord + '\s+(\d{1,2}):(\d{2})\s*\([^)]*\)\s*(\d{1,2})\s+(\p{L}+)')
            $mB = [regex]::Match($seg, '(?i)' + $untilWord + '\s+(\d{1,2})\s+(\p{L}+)(?:[,\s]+(\d{1,2}):(\d{2}))?')
            if ($mA.Success) { $hh = [int]$mA.Groups[1].Value; $mm = [int]$mA.Groups[2].Value; $d = [int]$mA.Groups[3].Value; $mon = Get-Month $mA.Groups[4].Value }
            elseif ($mB.Success) { $d = [int]$mB.Groups[1].Value; $mon = Get-Month $mB.Groups[2].Value; if ($mB.Groups[3].Success) { $hh = [int]$mB.Groups[3].Value; $mm = [int]$mB.Groups[4].Value } }
            if ($mon -eq 0 -or $d -eq 0) { continue }   # pas d'echeance lisible : on ne publie pas
            $year = $postDate.Year
            if ($mon -lt $postDate.Month) { $year++ }
            $expiry = New-Object DateTimeOffset($year, $mon, $d, $hh, $mm, 0, $msk)
            if ($expiry -le $now -or $expiry -gt $postDate.AddDays(21)) { continue }   # finie, ou echeance d'un autre paragraphe (21 j : le cadeau Luther du 16/10 courait 10 jours, rejete a 7)
            $k = $p.Groups[1].Value
            if (-not $specials.ContainsKey($k) -or $specials[$k].Post -lt $postId) {
                $specials[$k] = @{ Mission = $k; Expiry = $expiry; PostDate = $postDate; Post = $postId }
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
$raw = Invoke-RestMethod -Uri ("https://discord.com/api/v10/channels/$channelId/messages?limit=50") -Headers @{ Authorization = "Bot $bot" } -UserAgent $botUa -TimeoutSec 30
$msgs = @($raw | ForEach-Object { $_ })   # PS 5.1 rend le tableau JSON comme UN seul objet : on le deplie
function Find-Messages($sp, [string]$webhookId) {
    # messages de ce webhook qui citent la mission, depuis 12 h avant l'annonce Telegram
    $rx = '(?<![\d-])' + [regex]::Escape($sp.Mission) + '(?!\d)'
    $found = @()
    foreach ($m in $msgs) {
        if ([string]$m.webhook_id -ne $webhookId) { continue }
        if ([DateTimeOffset]::Parse([string]$m.timestamp) -lt $sp.PostDate.AddHours(-12)) { continue }
        if ($m.content -match $rx) { $found += $m }
    }
    return ,$found
}

# ---------- 3. Publication, suppression (sans etat : on lit le salon) ----------
$hook = $null
if ($env:MISSIONS_WEBHOOK_URL) { $hook = $env:MISSIONS_WEBHOOK_URL }
elseif (Test-Path $hookFile) { $hook = (Get-Content $hookFile -Raw | ConvertFrom-Json).webhook_url }
function Send-Hook([string]$method, [string]$uri, [string]$text) {
    $body = @{ content = $text; flags = 4; allowed_mentions = @{ parse = @() } } | ConvertTo-Json -Depth 4
    return Invoke-RestMethod -Method $method -Uri $uri -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 30
}
$gift = [char]::ConvertFromUtf32(0x1F381); $eA = [char]0xE9
$report = @()
foreach ($sp in ($specials.Values | Sort-Object { $_.Post })) {
    $relayed = (Find-Messages $sp $officialWebhookId).Count -gt 0
    $mine = Find-Messages $sp $ourWebhookId
    if ($relayed) {
        if ($mine.Count -gt 0 -and $hook) {
            if (-not $DryRun) {
                foreach ($m in $mine) { Invoke-RestMethod -Method Delete -Uri ($hook + '/messages/' + $m.id) -TimeoutSec 30 | Out-Null }
            }
            $report += ($sp.Mission + ' relayee par le serveur officiel : notre message supprime')
        } else { $report += ($sp.Mission + ' relayee par le serveur officiel') }
        continue
    }
    if ($mine.Count -gt 0) { $report += ($sp.Mission + ' deja postee par nous'); continue }
    if ($now -lt $sp.PostDate.AddMinutes($GraceMinutes)) { $report += ($sp.Mission + ' annoncee il y a moins de ' + $GraceMinutes + ' min : on attend le relais'); continue }
    $end = [TimeZoneInfo]::ConvertTime($sp.Expiry, [TimeZoneInfo]::Utc).ToString('dd/MM HH:mm')
    # sans niveau ni echeance (FM, 09/10/2026)
    $text = "$gift **Mission sp" + $eA + 'ciale ' + $sp.Mission + '** : joue-la puis ouvre ta messagerie du jeu'
    if ($DryRun -or -not $hook) { $report += ($sp.Mission + ' A POSTER : ' + $text); continue }
    $r = Send-Hook 'POST' ($hook + '?wait=true') $text
    $report += ($sp.Mission + ' postee (message ' + $r.id + ')')
}
if ($report.Count -eq 0) { $report = @('aucune speciale en cours') }
if (-not $hook -and -not $DryRun) { $report += 'SANS WEBHOOK (secret absent) : rien publie' }
Write-Trace (($report -join ' ; ') + ' (telegram=' + $specials.Count + ' salon=' + $msgs.Count + ')')
