<#
.SYNOPSIS
    Writes the figures of the README again: the tables, the graphs and the count of the parameters.
.DESCRIPTION
    Reads the last results of the benchmarks (bench/results.json) and counts the parameters
    (tools/Measure-LambekParameters.ps1), writes the tables between their marks in README.md and draws the graphs in
    docs/images, for a light and a dark page. Run it after a benchmark or after a model was learned again.
.EXAMPLE
    ./tools/Update-LambekReadme.ps1
#>
[CmdletBinding(SupportsShouldProcess)]
param()

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$results = Get-Content -LiteralPath "$root/bench/results.json" -Raw | ConvertFrom-Json
$counted = @(& "$PSScriptRoot/Measure-LambekParameters.ps1")
$plain = [cultureinfo]::InvariantCulture
$themes = @{
    light = @{ Ink = '#1f2328'; Soft = '#59636e'; Page = '#ffffff'; Right = '#257de0'; None = '#d1d9e0'; Wrong = '#dc3c3d'; NoneInk = '#1f2328' }
    dark  = @{ Ink = '#f0f6fc'; Soft = '#9198a1'; Page = '#0d1117'; Right = '#338ced'; None = '#3d444d'; Wrong = '#eb6263'; NoneInk = '#f0f6fc' }
}
$languages = @{ de = 'German'; en = 'English'; es = 'Spanish'; fr = 'French'; it = 'Italian'; nl = 'Dutch'; pt = 'Portuguese' }

# A line of text of a graph
function Format-Text([double] $X, [double] $Y, [string] $Text, [string] $Color, [int] $Size = 13, [string] $Anchor = 'start', [string] $Weight = '400') {
    $safe = [System.Security.SecurityElement]::Escape($Text)
    [string]::Format($plain, '<text x="{0:0.#}" y="{1:0.#}" fill="{2}" font-size="{3}" text-anchor="{4}" font-weight="{5}">{6}</text>', $X, $Y, $Color, $Size, $Anchor, $Weight, $safe)
}
function Format-Bar([double] $X, [double] $Y, [double] $Width, [string] $Color) {
    [string]::Format($plain, '<rect x="{0:0.#}" y="{1:0.#}" width="{2:0.#}" height="22" rx="2" fill="{3}"/>', $X, $Y, $Width, $Color)
}
function Format-Picture([string[]] $Lines, [int] $Height, [string] $Title) {
    $safe = [System.Security.SecurityElement]::Escape($Title)
    @("<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"760`" height=`"$Height`" viewBox=`"0 0 760 $Height`" role=`"img`" aria-label=`"$safe`" font-family=`"-apple-system, 'Segoe UI', Helvetica, Arial, sans-serif`">") + $Lines + '</svg>' -join "`n"
}

# Each set as one bar: right, no answer, wrong, as a share of its sentences
function Format-ShareGraph([object[]] $Rows, [string] $Title, [hashtable] $Theme) {
    $left = 190; $wide = 500
    $lines = @(Format-Text 0 18 $Title $Theme.Ink 15 'start' '600')
    $at = 0
    foreach ($part in @('Right', 'Right'), @('None', 'No answer'), @('Wrong', 'Wrong')) {
        $lines += "<rect x=`"$at`" y=`"33`" width=`"12`" height=`"12`" rx=`"2`" fill=`"$($Theme[$part[0]])`"/>"
        $lines += Format-Text ($at + 18) 44 $part[1] $Theme.Soft
        $at += 30 + 8 * $part[1].Length
    }
    $y = 62
    foreach ($row in $Rows) {
        $lines += Format-Text ($left - 12) ($y + 16) $row.Name $Theme.Ink 13 'end'
        $x = $left
        foreach ($part in 'Right', 'None', 'Wrong') {
            $count = [int] $row.$part
            if ($count -eq 0) { continue }
            $width = [math]::Max(3, $wide * $count / $row.Cases - 2)
            $lines += Format-Bar $x $y $width $Theme[$part]
            # (a number is written where it fits; a thin end says its own beside it)
            if ($width -gt 34) { $lines += Format-Text ($x + $width / 2) ($y + 16) "$count" $(if ($part -eq 'None') { $Theme.NoneInk } else { '#ffffff' }) 13 'middle' '600' }
            elseif ($part -eq 'Wrong') { $lines += Format-Text ($x + $width + 6) ($y + 16) "$count wrong" $Theme.Ink }
            $x += $width + 2
        }
        $y += 36
    }
    Format-Picture $lines $y $Title
}

# Each language as one bar, the longest first
function Format-SizeGraph([object[]] $Rows, [string] $Title, [hashtable] $Theme) {
    $left = 110; $most = ($Rows | Measure-Object -Property Parameters -Maximum).Maximum
    $lines = @(Format-Text 0 18 $Title $Theme.Ink 15 'start' '600')
    $y = 36
    foreach ($row in $Rows) {
        $width = 540 * $row.Parameters / $most
        $lines += Format-Text ($left - 12) ($y + 16) $languages[$row.Language] $Theme.Ink 13 'end'
        $lines += Format-Bar $left $y $width $Theme.Right
        $lines += Format-Text ($left + $width + 8) ($y + 16) ([string]::Format($plain, '{0:0.00} M', $row.Parameters / 1e6)) $Theme.Ink
        $y += 32
    }
    Format-Picture $lines $y $Title
}

# At most how many could be wrong, 95 % sure, from what was counted (Clopper-Pearson, one side)
function Get-Bound([int] $Wrong, [int] $Cases) {
    $low = 0.0; $high = 1.0
    foreach ($pass in 1..60) {
        $rate = ($low + $high) / 2; $term = [math]::Pow(1 - $rate, $Cases); $sum = $term
        for ($i = 1; $i -le $Wrong; $i++) { $term *= ($Cases - $i + 1) / $i * $rate / (1 - $rate); $sum += $term }
        if ($sum -gt 0.05) { $low = $rate } else { $high = $rate }
    }
    [string]::Format($plain, '{0:0.0} %', 100 * $high)
}
function Format-Number([long] $Number) { $Number.ToString('N0', $plain) }
function Format-Share([int] $Count, [int] $Cases) { [string]::Format($plain, '{0} ({1:0} %)', $Count, 100 * $Count / $Cases) }

$words = @($counted | Where-Object Part -EQ 'Words' | Sort-Object Parameters -Descending)
$sum = { param($Name) ($counted | Where-Object Part -EQ $Name | Measure-Object -Property Parameters -Sum).Sum }
$total = ($counted | Measure-Object -Property Parameters -Sum).Sum

$blocks = @{
    results    = @(
        '| Set | Sentences | Right | No answer | Wrong | Wrong actions | Wrong at most (95 %) |'
        '|---|---:|---:|---:|---:|---:|---:|'
        foreach ($row in $results.Test) { "| Frozen test, $($row.Name) | $($row.Cases) | $(Format-Share $row.Right $row.Cases) | $($row.None) | $($row.Wrong) | $($row.WrongActions) | $(Get-Bound $row.Wrong $row.Cases) |" }
        foreach ($row in $results.Calibration) { "| $($row.Name): $($row.What) | $($row.Cases) | $(Format-Share $row.Right $row.Cases) | $($row.None) | $($row.Wrong) | $($row.WrongActions) | $(Get-Bound $row.Wrong $row.Cases) |" }
    )
    parameters = @(
        "Lambek has **$(Format-Number $total) parameters** today."
        ''
        '| Part | Parameters | What they do | Learned from |'
        '|---|---:|---|---|'
        "| Words, $($words.Count) languages | $(Format-Number (& $sum 'Words')) | Say what each word is in its sentence (noun, verb, plural, past) and its dictionary form | Universal Dependencies |"
        "| Fluency, French and English | $(Format-Number (& $sum 'Fluency')) | Say how natural a sentence sounds, to choose between two ways of saying the same answer | Mozilla Common Voice, Europarl |"
        "| Proposer | $(Format-Number (& $sum 'Proposer')) | Suggest an action when the grammar cannot read a sentence; it never decides | Examples of the packs, varied |"
    )
}

$readme = "$root/README.md"
$text = [IO.File]::ReadAllText($readme)
foreach ($name in $blocks.Keys) {
    $pattern = "(?s)(<!-- $name -->\r?\n).*?(<!-- /$name -->)"
    if ($text -notmatch $pattern) { throw "README.md has no place for: $name" }
    $body = $blocks[$name] -join "`n"
    $text = [regex]::Replace($text, $pattern, { param($found) $found.Groups[1].Value + $body + "`n" + $found.Groups[2].Value })
}
if ($PSCmdlet.ShouldProcess('README.md and docs/images', 'Write the figures')) {
    [IO.File]::WriteAllText($readme, $text)
    New-Item -ItemType Directory -Path "$root/docs/images" -Force | Out-Null
    foreach ($theme in $themes.Keys) {
        [IO.File]::WriteAllText("$root/docs/images/test-$theme.svg", (Format-ShareGraph $results.Test 'The same 120 real sentences, two months apart' $themes[$theme]) + "`n")
        [IO.File]::WriteAllText("$root/docs/images/benchmarks-$theme.svg", (Format-ShareGraph $results.Calibration 'Benchmarks of 30 December 2026, share of the sentences' $themes[$theme]) + "`n")
        [IO.File]::WriteAllText("$root/docs/images/parameters-$theme.svg", (Format-SizeGraph $words 'Parameters that read words, by language' $themes[$theme]) + "`n")
    }
}
