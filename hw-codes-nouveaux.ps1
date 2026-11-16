# hw-codes-nouveaux.ps1
# Annonce HORAIRE des nouveaux codes Hero Wars dans #codes-actifs des Patriotes (FM, 21/10/2026).
# Origine : WODRYNSEASON poste sur Telegram le 21/10 a 12:04 UTC, absent du salon jusqu'au passage de
# 16h (et ce passage glisse au soir quand le PC dort). Ce script tourne toutes les heures sur GitHub Actions.
#  1. lit le canal Telegram officiel Nexters (https://t.me/s/herowarsalliance) : codes "promokod" avec une
#     echeance lisible, annonces depuis moins de $NewHours et pas encore echus.
#  2. relit le message unique de #codes-actifs par le webhook (GET) : les codes deja listes entre `...`.
#  3. code nouveau absent du message : ligne "en attente" ajoutee au message (PATCH) + alerte @everyone.
# Le test sur la page d'echange reste a la routine Claude du matin (hw-codes-quotidien, Edge de FM) ;
# hw-codes-discord.ps1 reecrit ensuite le message entier et n'alerte pas une 2e fois (il relit le message).
# SANS ETAT : "deja annonce" = deja present dans le message. Pas de Claude, pas de token.
# Secret : variable d'environnement CODES_WEBHOOK_URL, sinon %USERPROFILE%\.claude\secrets\discord-patriotes-codes.json
# Trace : %USERPROFILE%\.claude\logs\hw-codes.log (sur GitHub : sortie console seulement)
# ASCII only (PowerShell 5.1) : cyrillique et accents construits par points de code. Heure affichee = UTC.

param(
    [switch]$DryRun,
    [int]$MaxPages = 2,
    [int]$NewHours = 48,
    [string]$MessageId = '1556732842417979403'   # message unique de #codes-actifs (etat local du 21/10/2026)
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$utf8 = New-Object System.Text.UTF8Encoding($false)
$homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
$secretFile = Join-Path $homeDir '.claude\secrets\discord-patriotes-codes.json'
$logFile = $null
if (-not $env:GITHUB_ACTIONS) {
    $logDir = Join-Path $homeDir '.claude\logs'
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force $logDir | Out-Null }
    $logFile = Join-Path $logDir 'hw-codes.log'
}
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126 Safari/537.36'
function Write-Trace([string]$msg) {
    if ($logFile) { [IO.File]::AppendAllText($logFile, (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' CODES-HORAIRE ' + $msg + "`r`n", $utf8) }
    Write-Output $msg
}

function ConvertFrom-CodePoints([int[]]$cp) { return -join ($cp | ForEach-Object { [char]$_ }) }
$monthCodes = @(
    @(1103, 1085, 1074), @(1092, 1077, 1074), @(1084, 1072, 1088), @(1072, 1087, 1088),
    @(1084, 1072, 1103), @(1080, 1102, 1085), @(1080, 1102, 1083), @(1072, 1074, 1075),
    @(1089, 1077, 1085), @(1086, 1082, 1090), @(1085, 1086, 1103), @(1076, 1077, 1082))
$monthRegex = @()
foreach ($m in $monthCodes) { $monthRegex += (ConvertFrom-CodePoints $m) }
$promoWord = ConvertFrom-CodePoints @(1087, 1088, 1086, 1084, 1086, 1082, 1086, 1076)   # promokod
$untilWord = ConvertFrom-CodePoints @(1076, 1086)                                       # do (= until)
$msk = [TimeSpan]::FromHours(3)
$now = [DateTimeOffset]::UtcNow

# ---------- 1. Telegram : codes annonces depuis moins de $NewHours, echeance future ----------
$fresh = @{}   # code -> post id (le plus ancien qui l'annonce)
$url = 'https://t.me/s/herowarsalliance'
$postsSeen = 0
for ($page = 0; $page -lt $MaxPages; $page++) {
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
        if (-not $mDate.Success -or -not $mText.Success) { continue }
        $postsSeen++
        $postDate = [DateTimeOffset]::Parse($mDate.Groups[1].Value)
        if ($postDate -lt $now.AddHours(-$NewHours)) { continue }
        $text = [Net.WebUtility]::HtmlDecode(($mText.Groups[1].Value -replace '<br\s*/?>', "`n" -replace '<[^>]+>', ''))
        foreach ($p in [regex]::Matches($text, '(?i)' + $promoWord)) {
            $seg = $text.Substring($p.Index, [Math]::Min(160, $text.Length - $p.Index))
            $cut = $seg.IndexOf('http')
            if ($cut -gt 0) { $seg = $seg.Substring(0, $cut) }
            $found = @([regex]::Matches($seg, '\b[A-Z][A-Z0-9]{3,24}\b') | ForEach-Object { $_.Value } | Where-Object { $_ -ne 'MSK' })
            if ($found.Count -eq 0) { continue }
            $mDl = [regex]::Match($seg, '(?i)' + $untilWord + '\s+(\d{1,2})\s+(\p{L}+)(?:[,\s]+(\d{1,2}):(\d{2}))?')
            if (-not $mDl.Success) { continue }   # pas d'echeance lisible : meme regle que hw-codes-discord.ps1
            $mon = 0
            for ($i = 0; $i -lt 12; $i++) { if ($mDl.Groups[2].Value.ToLower().StartsWith($monthRegex[$i])) { $mon = $i + 1; break } }
            if ($mon -eq 0) { continue }
            $year = $postDate.Year
            if ($mon -lt $postDate.Month) { $year++ }
            $hh = 23; $mm = 59
            if ($mDl.Groups[3].Success) { $hh = [int]$mDl.Groups[3].Value; $mm = [int]$mDl.Groups[4].Value }
            $expiry = New-Object DateTimeOffset($year, $mon, [int]$mDl.Groups[1].Value, $hh, $mm, 0, $msk)
            if ($expiry -le $now) { continue }
            foreach ($c in $found) { if (-not $fresh.ContainsKey($c) -or $postId -lt $fresh[$c]) { $fresh[$c] = $postId } }
        }
    }
    if ($minId -eq [int]::MaxValue) { break }
    $url = 'https://t.me/s/herowarsalliance?before=' + $minId
}
if ($postsSeen -eq 0) { Write-Trace 'Telegram ne renvoie aucun message (blocage ?)' }

# ---------- 1b. YouTube : description des videos/lives de la chaine officielle (FM, 22/10/2026) ----------
# WODRYNLIVE n'a ete donne que dans la description du live du 21/10 ("GIFT! New promocode: X /
# Available until October 25, 5 PM (UTC)"), jamais sur Telegram. Flux RSS public, sans cle.
# Fenetre 7 jours sur la date de publication (un live programme est publie avant sa diffusion).
# 13/11/2026 (FM) : ENEMYHUNT n'a ete donne que dans le COMMENTAIRE EPINGLE de la video Guild Versus jour 6
# (description : "get a gift in the pinned comment"). On lit donc aussi les commentaires de la chaine elle-meme
# en tete de liste (page watch + youtubei/v1/next, le meme appel que la page web), ajoutes au texte analyse.
function Get-ChannelComments([string]$videoId) {
    $chan = 'UCR8PHhDezBphWktmiKyMxsA'
    try {
        $page = (Invoke-WebRequest -Uri ('https://www.youtube.com/watch?v=' + $videoId + '&hl=en') -UseBasicParsing -UserAgent $ua -TimeoutSec 30).Content
        $key = [regex]::Match($page, '"INNERTUBE_API_KEY":"([^"]+)"').Groups[1].Value
        $ver = [regex]::Match($page, '"INNERTUBE_CLIENT_VERSION":"([^"]+)"').Groups[1].Value
        foreach ($m in [regex]::Matches($page, '"continuationCommand":\{"token":"([^"]+)"')) {
            $body = @{ context = @{ client = @{ clientName = 'WEB'; clientVersion = $ver; hl = 'en' } }; continuation = $m.Groups[1].Value } | ConvertTo-Json -Depth 6
            $r = Invoke-WebRequest -Uri ('https://www.youtube.com/youtubei/v1/next?key=' + $key) -Method Post -Body $body -ContentType 'application/json' -UseBasicParsing -UserAgent $ua -TimeoutSec 30
            $t = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
            if ($t -notmatch 'commentEntityPayload') { continue }
            $j = $t | ConvertFrom-Json
            $out = @($j.frameworkUpdates.entityBatchUpdate.mutations | Where-Object { $_.payload.commentEntityPayload -and $_.payload.commentEntityPayload.author.channelId -eq $chan } | ForEach-Object { [string]$_.payload.commentEntityPayload.properties.content.content })
            return ($out -join "`n")
        }
    } catch { Write-Trace ('Commentaires YouTube illisibles (' + $videoId + ') : ' + $_.Exception.Message) | Write-Host }
    return ''
}
$ytSeen = 0
try {
    $x = Invoke-WebRequest -Uri 'https://www.youtube.com/feeds/videos.xml?channel_id=UCR8PHhDezBphWktmiKyMxsA' -UseBasicParsing -UserAgent $ua -TimeoutSec 30
    $feed = [xml][Text.Encoding]::UTF8.GetString($x.RawContentStream.ToArray())
    foreach ($e in $feed.feed.entry) {
        $ytSeen++
        $pub = [DateTimeOffset]::Parse($e.published)
        if ($pub -lt $now.AddDays(-7)) { continue }
        $desc = [string]$e.group.description
        $desc += "`n" + (Get-ChannelComments ([string]$e.videoId))
        foreach ($m in [regex]::Matches($desc, '(?i)promo\s*-?\s*code\s*:?\s*([A-Z][A-Z0-9]{3,24})\b')) {
            $c = $m.Groups[1].Value
            if ($c -cne $c.ToUpper()) { continue }
            $seg = $desc.Substring($m.Index, [Math]::Min(200, $desc.Length - $m.Index))
            $mDl = [regex]::Match($seg, '(?i)until\s+([A-Za-z]+)\s+(\d{1,2})(?:[,\s]+(\d{1,2})(?::(\d{2}))?\s*(AM|PM))?')
            if ($mDl.Success) {
                $mon = [Array]::IndexOf(@('jan','feb','mar','apr','may','jun','jul','aug','sep','oct','nov','dec'), $mDl.Groups[1].Value.Substring(0, 3).ToLower()) + 1
                if ($mon -gt 0) {
                    $year = $pub.Year; if ($mon -lt $pub.Month) { $year++ }
                    $hh = 23; $mm = 59
                    if ($mDl.Groups[3].Success) {
                        $hh = [int]$mDl.Groups[3].Value % 12; if ($mDl.Groups[5].Value -ieq 'PM') { $hh += 12 }
                        $mm = 0; if ($mDl.Groups[4].Success) { $mm = [int]$mDl.Groups[4].Value }
                    }
                    $expiry = New-Object DateTimeOffset($year, $mon, [int]$mDl.Groups[2].Value, $hh, $mm, 0, [TimeSpan]::Zero)
                    if ($expiry -le $now) { continue }
                }
            }
            if (-not $fresh.ContainsKey($c)) { $fresh[$c] = 1000000 + $ytSeen }   # apres les codes Telegram
        }
    }
} catch { Write-Trace ('YouTube illisible : ' + $_.Exception.Message) }

# ---------- 1c. Discord officiel : #news-feed suivi dans #news-brut (prive) des Patriotes (FM, 22/10/2026) ----------
# 24/10/2026 : lu dans #news-brut (1562925467994951892), PAS dans #news-officielles : depuis le 22/10 22:35 ce
# dernier ne recoit que les news FILTREES par hw-news-filtre.ps1, qui ecarte les codes.
# Lu par le bot Lecteur Patriotes (LECTEUR_BOT_TOKEN, sinon discord-lecteur-patriotes.json). Messages de
# moins de $NewHours, motif "promo code: X" dans le texte ou les embeds. Pas d'echeance lisible : le test du matin tranche.
$dcSeen = 0
try {
    $btok = $env:LECTEUR_BOT_TOKEN
    if (-not $btok) { $j = Get-Content (Join-Path $homeDir '.claude\secrets\discord-lecteur-patriotes.json') -Raw | ConvertFrom-Json; $btok = if ($j.token) { $j.token } else { $j.bot_token } }
    $bh = @{ Authorization = "Bot $btok"; 'User-Agent' = 'DiscordBot (x, 1)' }
    $dms = @(Invoke-RestMethod -Uri 'https://discord.com/api/v10/channels/1562925467994951892/messages?limit=50' -Headers $bh -TimeoutSec 30 | ForEach-Object { $_ })
    # 29/10/2026 : 2e salon suivi, #special-tasksmissions relaye dans #missions-secretes-codes (1522203956300742736) :
    # SUPPUMPKINGIFT y est sorti le 29/10 01:38 sous la forme "Code: X", jamais dans #news-feed. Seuls les messages
    # du relais officiel (webhook 1529613023197663242) comptent.
    $dms += @(Invoke-RestMethod -Uri 'https://discord.com/api/v10/channels/1522203956300742736/messages?limit=50' -Headers $bh -TimeoutSec 30 | ForEach-Object { $_ } | Where-Object { [string]$_.webhook_id -eq '1529613023197663242' })
    foreach ($dm in $dms) {
        $dcSeen++
        # 16/11/2026 : PS 5.1 rendait le tableau JSON en UN objet (Parse plantait, code du 16/11 rate) ; pwsh 7 convertit deja la date.
        $dts = if ($dm.timestamp -is [datetime]) { [DateTimeOffset]$dm.timestamp } else { [DateTimeOffset]::Parse([string]$dm.timestamp, [Globalization.CultureInfo]::InvariantCulture) }
        if ($dts -lt $now.AddHours(-$NewHours)) { continue }
        $txt = [string]$dm.content
        foreach ($em in @($dm.embeds)) { $txt += "`n" + [string]$em.title + "`n" + [string]$em.description }
        foreach ($m in [regex]::Matches($txt, '(?i)(?:promo\s*-?\s*code\s*:?|\bcode\s*:)\s*\**`?([A-Z][A-Z0-9]{3,24})\b')) {
            $c = $m.Groups[1].Value
            if ($c -cne $c.ToUpper()) { continue }
            if (-not $fresh.ContainsKey($c)) { $fresh[$c] = 2000000 + $dcSeen }
        }
    }
} catch { Write-Trace ('Discord officiel illisible : ' + $_.Exception.Message) }
if ($postsSeen -eq 0 -and $ytSeen -eq 0 -and $dcSeen -eq 0) { throw 'Aucune source ne repond : rien conclu' }

# ---------- 2. Message actuel du salon ----------
$hook = $env:CODES_WEBHOOK_URL
if (-not $hook) { $hook = (Get-Content $secretFile -Raw | ConvertFrom-Json).webhook_url }
$msg = Invoke-RestMethod -Method Get -Uri ($hook + '/messages/' + $MessageId) -TimeoutSec 30
$content = [string]$msg.content
$listed = @([regex]::Matches($content, '`([A-Z0-9]+)`') | ForEach-Object { $_.Groups[1].Value })
$new = @($fresh.Keys | Where-Object { $listed -notcontains $_ } | Sort-Object { $fresh[$_] })
if ($new.Count -eq 0) {
    Write-Trace ('RAS posts=' + $postsSeen + ' yt=' + $ytSeen + ' dc=' + $dcSeen + ' frais=' + ($fresh.Keys -join ',') + ' listes=' + $listed.Count)
    exit 0
}

# ---------- 3. Ajout au message + alerte (memes libelles que hw-codes-discord.ps1) ----------
$eA = [char]0xE9; $aLow = [char]0xE0; $aCap = [char]0xC0
$hourglass = [char]::ConvertFromUtf32(0x23F3)
$fresh2 = [char]::ConvertFromUtf32(0x1F195)   # NEW : FM 21/10/2026, pas de mention " pas encore verifie "
$siren = [char]::ConvertFromUtf32(0x1F6A8)
$stamp = $now.ToString('dd/MM/yyyy HH:mm')
$lines = [System.Collections.ArrayList]@($content -split "`n")
$last = -1
for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '`[A-Z0-9]+`') { $last = $i } }
$add = @($new | ForEach-Object { "$fresh2 " + '`' + $_ + '`' })
if ($last -ge 0) { $lines.InsertRange($last + 1, $add) }
else {
    # message "Aucun code actif" : la ligne est remplacee par les nouveaux codes
    $idx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -like 'Aucun code actif*') { $idx = $i } }
    if ($idx -ge 0) { $lines.RemoveAt($idx); $lines.InsertRange($idx, $add) } else { $lines.InsertRange([Math]::Min(2, $lines.Count), $add) }
}
$newContent = ($lines -join "`n") -replace '\(mis \S+ jour le [0-9/]+ [0-9:]+ UTC\)', ("(mis $aLow jour le " + $stamp + ' UTC)')

$a = @()
$a += "@everyone $siren **Nouveau code Hero Wars !** $siren"
foreach ($k in $new) { $a += ("$fresh2 " + '**`' + $k + '`**') }
$a += "$aCap " + $eA + 'changer ici : <https://hwa.nexters.com/fr/bonus-program>'
$a += '(liste compl' + [char]0xE8 + 'te dans le message ' + $eA + 'pingl' + $eA + ' du salon)'
$alert = $a -join "`n"

if ($DryRun) {
    Write-Output $newContent; Write-Output '-----'; Write-Output $alert
    Write-Output ('DRYRUN nouveaux=' + ($new -join ','))
    exit 0
}
function Send-Hook([string]$method, [string]$uri, [string]$text, [switch]$PingAll) {
    $parse = @(); if ($PingAll) { $parse = @('everyone') }
    $body = @{ content = $text; flags = 4; allowed_mentions = @{ parse = $parse } } | ConvertTo-Json -Depth 4
    return Invoke-RestMethod -Method $method -Uri $uri -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 30
}
Send-Hook 'PATCH' ($hook + '/messages/' + $MessageId) $newContent | Out-Null
Send-Hook 'POST' ($hook + '?wait=true') $alert -PingAll | Out-Null
Write-Trace ('OK annonce ' + ($new -join ','))
