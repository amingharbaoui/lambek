#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns which nouns of a language name things kept as files or folders ("file", "directorio") and which name
    other things ("package", "contenedor"), never from a list written by hand:
    engine/Lambek/Data/Forms/<language>.things.gz.
.DESCRIPTION
    Each example of tldr-pages (CC BY 4.0) says what a command does, then gives the command: "Remove a file" with
    `rm {{path/to/file}}`, "Remove a container" with `docker rm {{container}}`. The command tells what the noun the
    verb acts on is: a thing with a path, or not. The example is read in the language, its command on the English page
    (a translation writes its places in its own words).

    The noun is found with the forms model of the language (Data/Forms): the opening verb, then the first nouns said
    after it, the last one of them ("output directory": "directory"), as its lemma. Each page counts once for a noun,
    by the share of its examples that take a path, so a long page weighs no more than a short one. A noun is kept when
    at least two pages say it. The file also says the actions of Lambek whose own command says the noun
    (tools/phrasings.json, Commands): Get-ChildItem lists "items", though most items are no files.

    The examples of the test split of bench/phrasings.json, and any example with the same words, are never read.
    Lambek reads the table only to choose what to ask, never to act.
.EXAMPLE
    ./tools/Learn-LambekThings.ps1 -Tldr ../lambek-corpus/tldr-all
#>
param(
    # tldr-pages with the pages of every platform, at the commit of tools/phrasings.json (outside the repository)
    [Parameter(Mandatory)]
    [string] $Tldr,

    [string[]] $Language = @('en', 'fr', 'de', 'es', 'it', 'nl', 'pt'),

    [string] $OutFolder = (Join-Path $PSScriptRoot '../engine/Lambek/Data/Forms')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$manifest = Get-Content -LiteralPath (Join-Path $root 'tools/phrasings.json') -Raw | ConvertFrom-Json
$source = @($manifest.Sources | Where-Object Kind -EQ 'tldr')[0]
$head = (git -C $Tldr rev-parse HEAD).Trim()
if ($head -ne $source.Commit) { throw "tldr-pages is at $head, not at the commit of tools/phrasings.json ($($source.Commit))." }
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
$module = Get-Module Lambek

# What the test split holds: never read
$testKeys = [Collections.Generic.HashSet[string]]::new()
$testTexts = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($case in (Get-Content -LiteralPath (Join-Path $root 'bench/phrasings.json') -Raw | ConvertFrom-Json).Cases) {
    if ($case.Split -ne 'test') { continue }
    [void] $testTexts.Add("$($case.Text)")
    if ($case.Source.PSObject.Properties['Key']) { [void] $testKeys.Add("$([IO.Path]::GetFileNameWithoutExtension($case.Source.Page))|$($case.Source.Key)") }
}

# The examples of a page: what is said, its command line, and a key every translation of the example shares
function Get-PageExample {
    param([string] $File)
    $lines = [IO.File]::ReadAllLines($File)
    $count = @{}
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -notmatch '^- (.+)$') { continue }
        $said = $Matches[1]
        $code = $null
        for ($j = $i + 1; $j -lt $lines.Count -and $lines[$j] -notmatch '^- '; $j++) {
            if ($lines[$j] -match '^`(.+)`$') { $code = $Matches[1]; break }
        }
        if (-not $code) { continue }
        $shape = [regex]::Replace($code, '\{\{.*?\}\}', '{{}}')
        $count[$shape] = 1 + [int] $count[$shape]
        [pscustomobject]@{ Key = "$shape#$($count[$shape])"; Text = $said.TrimEnd(':').Replace('`', '').Trim(); Code = $code }
    }
}

# On the English pages: which examples take a path, and which pages are of a command that does an action of Lambek
$commands = @{}
foreach ($property in $manifest.Commands.PSObject.Properties) { $commands[$property.Name.ToLowerInvariant()] = $property.Value }
$takesPath = @{}
$pageAction = @{}
foreach ($file in Get-ChildItem -Path (Join-Path $Tldr 'pages/*/*.md')) {
    $place = "$($file.Directory.Name)/$($file.BaseName)"
    foreach ($example in (Get-PageExample -File $file.FullName)) { $takesPath["$place|$($example.Key)"] = $example.Code -match '\{\{[^{}]*path[/\\]to' }
    if ($file.Directory.Name -ne $source.Platform) { continue }
    if ($commands.ContainsKey($file.BaseName)) { $pageAction[$place] = $commands[$file.BaseName]; continue }
    $named = @([regex]::Matches([IO.File]::ReadAllText($file.FullName), '(?m)^>.*?`([A-Za-z]+-[A-Za-z]+)`|^`tldr ([a-z-]+)`') | ForEach-Object { "$($_.Groups[1].Value)$($_.Groups[2].Value)".ToLowerInvariant() } | Where-Object { $commands.ContainsKey($_) } | Select-Object -Unique)
    if ($named.Count -eq 1) { $pageAction[$place] = $commands[$named[0]] }
}

foreach ($l in $Language) {
    $nouns = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    $read = 0
    foreach ($folder in @($manifest.Languages.$l.Tldr)) {
        foreach ($file in Get-ChildItem -Path (Join-Path $Tldr "$folder/*/*.md") | Sort-Object FullName) {
            $place = "$($file.Directory.Name)/$($file.BaseName)"
            foreach ($example in (Get-PageExample -File $file.FullName)) {
                $key = "$place|$($example.Key)"
                if ($testKeys.Contains("$($file.BaseName)|$($example.Key)") -or $testTexts.Contains($example.Text) -or -not $takesPath.ContainsKey($key)) { continue }
                $noun = & $module { param($t, $l) (Get-LambekOrderNoun -Text $t -Language $l)?.Lemma } ($example.Text -replace '[\[\]]', '') $l
                if (-not $noun) { continue }
                $read++
                if (-not $nouns.ContainsKey($noun)) { $nouns[$noun] = @{ Pages = @{}; Actions = @{} } }
                $row = $nouns[$noun]
                # (a page is counted once, whatever its platform or its folder of the language)
                if (-not $row.Pages.ContainsKey($file.BaseName)) { $row.Pages[$file.BaseName] = @(0, 0) }
                $row.Pages[$file.BaseName][0]++
                if ($takesPath[$key]) { $row.Pages[$file.BaseName][1]++ }
                if ($pageAction.ContainsKey($place)) { $row.Actions[$pageAction[$place]] = $true }
            }
        }
    }

    $kept = 0
    $path = Join-Path $OutFolder "$l.things.gz"
    $file = [IO.File]::Create($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($path))
    $zip = [IO.Compression.GZipStream]::new($file, [IO.Compression.CompressionLevel]::SmallestSize)
    $writer = [IO.StreamWriter]::new($zip, [Text.UTF8Encoding]::new($false))
    $writer.NewLine = "`n"
    try {
        $writer.WriteLine("# lambek-things 1`t$l`ttldr-pages $head`t$read examples`tnoun, pages, thousandths that take a path, actions whose command says it")
        $names = [string[]] @($nouns.Keys)
        [array]::Sort($names, [StringComparer]::Ordinal)
        foreach ($name in $names) {
            $row = $nouns[$name]
            if ($row.Pages.Count -lt 2 -and $row.Actions.Count -eq 0) { continue }
            $share = 0.0
            foreach ($page in @($row.Pages.Keys | Sort-Object)) { $share += $row.Pages[$page][1] / $row.Pages[$page][0] }
            $writer.WriteLine("$name`t$($row.Pages.Count)`t$([int] [math]::Round(1000 * $share / $row.Pages.Count))`t$(@($row.Actions.Keys | Sort-Object) -join ',')")
            $kept++
        }
    }
    finally { $writer.Dispose(); $zip.Dispose(); $file.Dispose() }
    Write-Information "${l}: $read examples, $kept nouns" -InformationAction Continue
}
