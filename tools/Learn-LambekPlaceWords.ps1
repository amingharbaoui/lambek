#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns the words a language says for "remote", "local" and "other" from the examples of tldr-pages that say
    the same command in English and in the language: engine/Lambek/Data/Forms/<language>.places. Nothing is written by hand.
.DESCRIPTION
    The dictionaries say most of them, but the Dutch wordnet has no adjectives ("extern", "lokaal", "ander"). A word is
    kept when the forms learned read it as an adjective or a determiner, when at least three pages say it where the
    English example says the English word, and when these are at least half of all the pages that say it. Whole counts
    only. The commands of bench/phrasings.json, and any example with the words of a case of it, are never read.
.EXAMPLE
    ./tools/Learn-LambekPlaceWords.ps1 -Language nl -Tldr ../lambek-corpus/tldr-all
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # tldr-pages with the pages of every platform, at the commit of tools/phrasings.json (outside the repository)
    [Parameter(Mandatory)]
    [string] $Tldr,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.places")
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
$fold = { param([string] $Word) & (Get-Module Lambek) { param($w) ConvertTo-LambekNormalizedText -Text $w } $Word }

$manifest = Get-Content -LiteralPath (Join-Path $root 'tools/phrasings.json') -Raw | ConvertFrom-Json
$commit = @($manifest.Sources | Where-Object Kind -EQ 'tldr')[0].Commit
$head = (git -C $Tldr rev-parse HEAD).Trim()
if ($head -ne $commit) { throw "tldr-pages is at $head, not at the commit of tools/phrasings.json ($commit)." }
$skipped = @($manifest.Commands.PSObject.Properties.Name)
$cases = [Collections.Generic.HashSet[string]]::new()
foreach ($case in (Get-Content -LiteralPath (Join-Path $root 'bench/phrasings.json') -Raw | ConvertFrom-Json).Cases) { [void] $cases.Add((& $fold "$($case.Text)")) }

# The examples of a page: the command, its places left out, and what is said of it
$examples = {
    param([string] $File)
    $found = @{}
    $said = $null
    foreach ($line in [IO.File]::ReadLines($File)) {
        if ($line -match '^- (.+)$') { $said = ($Matches[1].TrimEnd(':') -replace '[`\[\]]', '').Trim() }
        elseif ($said -and $line -match '^`(.+)`$') { $found[[regex]::Replace($Matches[1], '\{\{.*?\}\}', '{{}}')] = $said; $said = $null }
    }
    return $found
}
# The words of a sentence that describe, as the forms of the language read them
$describing = {
    param([string] $Text, [string] $Tongue)
    & (Get-Module Lambek) {
        param($Text, $Tongue)
        @((Get-LambekFormModel -Language $Tongue).ReadText($Text) | Where-Object { $_.Upos -in 'ADJ', 'DET' -and "$($_.Form)" -match '^\p{L}{3,}$' } | ForEach-Object { [LambekDictionary]::Normalize("$($_.Form)") } | Select-Object -Unique)
    } $Text $Tongue
}

# What is said in English, and the kind it is kept as
$kinds = [ordered]@{ remote = 'remote'; local = 'local'; other = 'other'; another = 'other' }
$note = {
    param([hashtable] $Table, [string] $Key, [string] $Page)
    if (-not $Table.ContainsKey($Key)) { $Table[$Key] = [Collections.Generic.HashSet[string]]::new() }
    [void] $Table[$Key].Add($Page)
}
$all = @{}
$both = @{}
foreach ($folder in @($manifest.Languages.$Language.Tldr)) {
    foreach ($page in Get-ChildItem -Path (Join-Path $Tldr "$folder/*/*.md") | Sort-Object FullName) {
        $place = "$($page.Directory.Name)/$($page.Name)"
        $original = Join-Path $Tldr "pages/$place"
        if ($page.BaseName -in $skipped -or -not (Test-Path -LiteralPath $original)) { continue }
        $theirPage = & $examples $page.FullName
        $ourPage = & $examples $original
        foreach ($code in $theirPage.Keys) {
            if (-not $ourPage.ContainsKey($code) -or $cases.Contains((& $fold $theirPage[$code])) -or $cases.Contains((& $fold $ourPage[$code]))) { continue }
            $english = @([regex]::Matches($ourPage[$code].ToLowerInvariant(), '\p{L}+') | ForEach-Object Value)
            $meant = @($kinds.Keys | Where-Object { $_ -in $english } | ForEach-Object { $kinds[$_] } | Select-Object -Unique)
            foreach ($word in & $describing $theirPage[$code] $Language) {
                & $note $all $word $place
                foreach ($kind in $meant) { & $note $both "$kind|$word" $place }
            }
        }
    }
}

$kept = foreach ($pair in $both.Keys) {
    $kind, $word = $pair.Split('|')
    $pages = $both[$pair].Count
    if ($pages -lt 3 -or 2 * $pages -lt $all[$word].Count) { continue }
    [pscustomobject]@{ Kind = $kind; Word = $word; Pages = $pages; All = $all[$word].Count }
}
# (a word that says two of them is kept for the one it says most)
$kept = @($kept | Group-Object Word | ForEach-Object { @($_.Group | Sort-Object @{ Expression = 'Pages'; Descending = $true }, Kind)[0] })

$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
$writer = [IO.StreamWriter]::new($out, $false, [Text.UTF8Encoding]::new($false))
$writer.NewLine = "`n"
try {
    $writer.WriteLine("# lambek-places 1`ttldr-pages $head (CC BY 4.0): the word, the pages where English says it, all its pages")
    foreach ($item in $kept | Sort-Object Kind, @{ Expression = 'Pages'; Descending = $true }, Word) { $writer.WriteLine("$($item.Kind)`t$($item.Word)`t$($item.Pages)`t$($item.All)") }
}
finally { $writer.Dispose() }
