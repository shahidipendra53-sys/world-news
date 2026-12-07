# update-news.ps1
# Fetches the latest international headlines from BBC News and Google News (RSS)
# and writes them to data/news.js, which index.html reads.
# Usage:  powershell -ExecutionPolicy Bypass -File update-news.ps1

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root    = Split-Path -Parent $MyInvocation.MyCommand.Path
$dataDir = Join-Path $root 'data'
$archive = Join-Path $dataDir 'archive'
New-Item -ItemType Directory -Force $dataDir, $archive | Out-Null

$gn = 'https://news.google.com/rss/headlines/section/topic/{0}?hl=en-US&gl=US&ceid=US:en'

$feeds = @(
  # --- BBC News ---
  @{ source='BBC News'; category='World';      region='Global';        url='https://feeds.bbci.co.uk/news/world/rss.xml' }
  @{ source='BBC News'; category='World';      region='Africa';        url='https://feeds.bbci.co.uk/news/world/africa/rss.xml' }
  @{ source='BBC News'; category='World';      region='Asia';          url='https://feeds.bbci.co.uk/news/world/asia/rss.xml' }
  @{ source='BBC News'; category='World';      region='Europe';        url='https://feeds.bbci.co.uk/news/world/europe/rss.xml' }
  @{ source='BBC News'; category='World';      region='Latin America'; url='https://feeds.bbci.co.uk/news/world/latin_america/rss.xml' }
  @{ source='BBC News'; category='World';      region='Middle East';   url='https://feeds.bbci.co.uk/news/world/middle_east/rss.xml' }
  @{ source='BBC News'; category='World';      region='US & Canada';   url='https://feeds.bbci.co.uk/news/world/us_and_canada/rss.xml' }
  @{ source='BBC News'; category='Business';   region='Global';        url='https://feeds.bbci.co.uk/news/business/rss.xml' }
  @{ source='BBC News'; category='Technology'; region='Global';        url='https://feeds.bbci.co.uk/news/technology/rss.xml' }
  @{ source='BBC News'; category='Science';    region='Global';        url='https://feeds.bbci.co.uk/news/science_and_environment/rss.xml' }
  @{ source='BBC News'; category='Health';     region='Global';        url='https://feeds.bbci.co.uk/news/health/rss.xml' }
  # --- Google News ---
  @{ source='Google News'; category='World';      region='Global'; url=($gn -f 'WORLD') }
  @{ source='Google News'; category='Business';   region='Global'; url=($gn -f 'BUSINESS') }
  @{ source='Google News'; category='Technology'; region='Global'; url=($gn -f 'TECHNOLOGY') }
  @{ source='Google News'; category='Science';    region='Global'; url=($gn -f 'SCIENCE') }
  @{ source='Google News'; category='Health';     region='Global'; url=($gn -f 'HEALTH') }
)

function Get-PlainText([string]$html) {
  if (-not $html) { return '' }
  $t = [regex]::Replace($html, '<[^>]+>', ' ')
  $t = [System.Net.WebUtility]::HtmlDecode($t)
  return ([regex]::Replace($t, '\s+', ' ')).Trim()
}

function Get-NodeText($node, [string]$xpath, $ns) {
  $n = $node.SelectSingleNode($xpath, $ns)
  if ($n) { return $n.InnerText.Trim() } else { return '' }
}

$wc = New-Object System.Net.WebClient
$wc.Encoding = [System.Text.Encoding]::UTF8
$wc.Headers.Add('User-Agent', 'Mozilla/5.0 (WorldNewsDaily RSS reader)')

$items  = New-Object System.Collections.Generic.List[object]
$seen   = @{}
$errors = @()

foreach ($f in $feeds) {
  try {
    [xml]$xml = $wc.DownloadString($f.url)
    $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
    $ns.AddNamespace('media', 'http://search.yahoo.com/mrss/')

    foreach ($it in $xml.SelectNodes('//channel/item')) {
      $title = Get-PlainText (Get-NodeText $it 'title' $ns)
      $link  = Get-NodeText $it 'link' $ns
      if (-not $title -or -not $link) { continue }

      $publisher = $f.source
      $summary   = ''
      $image     = ''

      if ($f.source -eq 'Google News') {
        $src = Get-NodeText $it 'source' $ns
        if ($src) {
          $publisher = $src
          $suffix = ' - ' + $src
          if ($title.EndsWith($suffix)) { $title = $title.Substring(0, $title.Length - $suffix.Length).Trim() }
        }
      } else {
        $publisher = 'BBC News'
        $summary = Get-PlainText (Get-NodeText $it 'description' $ns)
        $thumb = $it.SelectSingleNode('media:thumbnail', $ns)
        if ($thumb) { $image = $thumb.GetAttribute('url') -replace '/standard/\d+/', '/standard/480/' }
      }

      # De-duplicate by headline (the same BBC story appears in several regional feeds)
      $key = ($title.ToLowerInvariant() -replace '[^a-z0-9]', '')
      if ($seen.ContainsKey($key)) {
        $existing = $seen[$key]
        if ($existing.region -eq 'Global' -and $f.region -ne 'Global') { $existing.region = $f.region }
        continue
      }

      $published = ''
      $pd = Get-NodeText $it 'pubDate' $ns
      if ($pd) {
        try { $published = ([DateTimeOffset]::Parse($pd)).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') } catch { }
      }

      $obj = [ordered]@{
        title     = $title
        summary   = $summary
        link      = $link
        image     = $image
        source    = $f.source
        publisher = $publisher
        category  = $f.category
        region    = $f.region
        published = $published
      }
      $seen[$key] = $obj
      $items.Add($obj)
    }
    Write-Host ("OK   {0,-11} {1,-10} {2}" -f $f.source, $f.category, $f.region)
  } catch {
    $errors += "$($f.source) / $($f.category) / $($f.region): $($_.Exception.Message)"
    Write-Warning "FAIL $($f.source) $($f.category) $($f.region): $($_.Exception.Message)"
  }
}

$sorted = $items | Sort-Object { $_.published } -Descending
$now = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')

$payload = [ordered]@{
  updated = $now
  count   = $sorted.Count
  errors  = $errors
  items   = @($sorted)
}

$json = $payload | ConvertTo-Json -Depth 6
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $dataDir 'news.js'), "window.NEWS_DATA = $json;`n", $utf8)
[IO.File]::WriteAllText((Join-Path $archive ((Get-Date).ToString('yyyy-MM-dd') + '.json')), $json, $utf8)

Write-Host ""
Write-Host "Saved $($sorted.Count) stories to data/news.js ($($errors.Count) feed errors)."
