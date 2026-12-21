#Requires -Version 7.6
<#
.SYNOPSIS
    The words of each emoji in the languages Lambek reads, from Unicode CLDR: engine/Lambek/Data/Forms/<language>.emoji.
.DESCRIPTION
    Unicode CLDR names every emoji and gives it keywords in each language ("pouce vers le haut": "oui", "d'accord",
    "super"). Lambek reads a reaction or an emoji as these words, with what it already knows of words: nothing is written
    by hand for an emoji or for a language. The data are taken from emojibase-data (MIT), which publishes the CLDR
    annotations as JSON (npm pack emojibase-data, then tar xzf; data.json of each language); the hash of each file read is written at the top of the
    file made. Skin tones are left out: an emoji is read the same in every tone. Only the emoji of Emoji 15 and before
    are kept: the fonts of the systems do not all draw the newer ones yet (an empty box is no reaction).
.EXAMPLE
    ./tools/Learn-LambekEmoji.ps1 -Data /tmp/emojibase/package
#>
param(
    # The folder of the package emojibase-data (one folder per language, data.json in each)
    [Parameter(Mandatory)]
    [string] $Data,

    [string[]] $Language = @('de', 'en', 'es', 'fr', 'it', 'nl', 'pt'),

    # The newest version of Emoji kept
    [double] $MaxVersion = 15,

    [string] $OutDir = (Join-Path $PSScriptRoot '../engine/Lambek/Data/Forms')
)

$ErrorActionPreference = 'Stop'
$version = (Get-Content -LiteralPath (Join-Path $Data 'package.json') -Raw | ConvertFrom-Json).version
foreach ($code in $Language) {
    $path = Join-Path $Data "$code/data.json"
    $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("# lambek-emoji-1`temojibase-data $version (MIT), Unicode CLDR annotations, Emoji $MaxVersion and before; $code/data.json $hash")
    # The groups, by their number, with their names in the language ("smileys et emotions"): a line "#group" each
    foreach ($group in @((Get-Content -LiteralPath (Join-Path $Data "$code/messages.json") -Raw -Encoding utf8 | ConvertFrom-Json).groups)) {
        $lines.Add("#group`t$($group.order)`t$($group.message)")
    }
    # Each emoji, in the order of Unicode: the emoji, its group, its name, its keywords
    $all = @(Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json | Where-Object {
            $_.label -and $null -ne $_.PSObject.Properties['group'] -and $null -ne $_.PSObject.Properties['order'] -and [double] $_.version -le $MaxVersion
        } | Sort-Object { [int] $_.order })
    foreach ($emoji in $all) {
        # (the flags of the regional letters and the parts of sequences have no words of their own: no group, left out)
        $tags = @($emoji.tags | Where-Object { $_ } | ForEach-Object { "$_".Replace("`t", ' ').Replace(';', ',') })
        $lines.Add("$($emoji.emoji)`t$($emoji.group)`t$("$($emoji.label)".Replace("`t", ' '))`t$($tags -join ';')")
    }
    $out = Join-Path $OutDir "$code.emoji"
    [IO.File]::WriteAllText($out, ($lines -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
    Write-Information "$code : $($all.Count) emoji" -InformationAction Continue
}
